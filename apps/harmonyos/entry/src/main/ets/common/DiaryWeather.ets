import { abilityAccessCtrl, common } from '@kit.AbilityKit'
import { geoLocationManager } from '@kit.LocationKit'
import { weatherService } from '@kit.WeatherServiceKit'
import { DailyWeather, dayKey } from '../model/Diary'
import { DiaryStore } from '../database/DiaryStore'

export function clockText(date: Date): string {
  return String(date.getHours()).padStart(2, '0') + ':' + String(date.getMinutes()).padStart(2, '0')
}

export function backgroundAllowed(context: Context): boolean {
  return abilityAccessCtrl.createAtManager().checkAccessTokenSync(
    context.applicationInfo.accessTokenId, 'ohos.permission.LOCATION_IN_BACKGROUND') === 0
}

async function locate(): Promise<DailyWeather> {
  const position = await geoLocationManager.getCurrentLocation()
  const item = new DailyWeather(new Date(), position.latitude, position.longitude)
  try {
    const places = await geoLocationManager.getAddressesFromLocation({
      latitude: item.latitude, longitude: item.longitude, maxItems: 1
    })
    if (places.length > 0) {
      item.place = (places[0].locality || places[0].administrativeArea || '') + (places[0].subLocality || '')
    }
  } catch (_) {
    // 无地名时显示粗略坐标。
  }
  return item
}

// 前后台竞争时保留首个地点，之后只为该地点补充当日实况。
export async function collectToday(store: DiaryStore, day: string,
  context?: common.UIAbilityContext): Promise<DailyWeather | null> {
  if (day !== dayKey(new Date()) || new Date().getHours() < 1) return null
  let item = await store.observation(day)
  if (!item) {
    if (context) {
      const access = await abilityAccessCtrl.createAtManager().requestPermissionsFromUser(
        context, ['ohos.permission.APPROXIMATELY_LOCATION'])
      if (access.authResults[0] !== 0) return null
    }
    const location = await locate()
    if (location.day !== day) return null
    await store.record(location)
    item = await store.observation(day)
  }
  if (!item || item.summary || day !== dayKey(new Date())) return item
  const request: weatherService.WeatherRequest = {
    location: { latitude: item.latitude, longitude: item.longitude },
    limitedDatasets: [weatherService.Dataset.CURRENT]
  }
  try {
    const weather = context ? await weatherService.getWeatherWithContext(context, request) :
      await weatherService.getWeather(request)
    const now = new Date()
    if (weather.current && dayKey(now) === day) {
      item.summary = weather.current.condition.description
      item.status = 'success'
      item.observed = now.getTime()
      item.temperature = weather.current.temperature
      item.source = '系统实况 ' + item.localClock(item.observed)
    } else {
      item.status = 'failed'
    }
  } catch (_) {
    item.status = 'failed'
  }
  await store.record(item)
  return store.observation(day)
}
