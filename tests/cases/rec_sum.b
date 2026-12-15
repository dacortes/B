/* TEST: expected_exit=55 */
sum(n){if(n==0) return(0); return(n+sum(n-1));} main(){return(sum(10));}
