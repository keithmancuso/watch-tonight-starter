/* eslint-disable */
/**
 * Generated `api` utility.
 *
 * THIS CODE IS AUTOMATICALLY GENERATED.
 *
 * To regenerate, run `npx convex dev`.
 * @module
 */

import type * as access from "../access.js";
import type * as artwork from "../artwork.js";
import type * as crons from "../crons.js";
import type * as http from "../http.js";
import type * as movieCharts from "../movieCharts.js";
import type * as movies from "../movies.js";
import type * as news from "../news.js";
import type * as newsFront from "../newsFront.js";
import type * as returnDates from "../returnDates.js";
import type * as shows from "../shows.js";
import type * as thumbnails from "../thumbnails.js";
import type * as watchLog from "../watchLog.js";
import type * as weatherVideos from "../weatherVideos.js";
import type * as youtube from "../youtube.js";

import type {
  ApiFromModules,
  FilterApi,
  FunctionReference,
} from "convex/server";

declare const fullApi: ApiFromModules<{
  access: typeof access;
  artwork: typeof artwork;
  crons: typeof crons;
  http: typeof http;
  movieCharts: typeof movieCharts;
  movies: typeof movies;
  news: typeof news;
  newsFront: typeof newsFront;
  returnDates: typeof returnDates;
  shows: typeof shows;
  thumbnails: typeof thumbnails;
  watchLog: typeof watchLog;
  weatherVideos: typeof weatherVideos;
  youtube: typeof youtube;
}>;

/**
 * A utility for referencing Convex functions in your app's public API.
 *
 * Usage:
 * ```js
 * const myFunctionReference = api.myModule.myFunction;
 * ```
 */
export declare const api: FilterApi<
  typeof fullApi,
  FunctionReference<any, "public">
>;

/**
 * A utility for referencing Convex functions in your app's internal API.
 *
 * Usage:
 * ```js
 * const myFunctionReference = internal.myModule.myFunction;
 * ```
 */
export declare const internal: FilterApi<
  typeof fullApi,
  FunctionReference<any, "internal">
>;

export declare const components: {};
