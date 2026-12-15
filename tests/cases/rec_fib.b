/* TEST: expected_exit=13 */
fib(n){if(n<2) return(n); return(fib(n-1)+fib(n-2));} main(){return(fib(7));}
