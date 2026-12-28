import {handle430} from './vault430.edge.js'
Deno.serve(request=>handle430(request,(key:string)=>Deno.env.get(key)))
