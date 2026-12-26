        .text
        .globl spark_cfldt
        .type spark_cfldt, @function

/* double spark_cfldt(long n, const double *q, double dx, double cfl)
   n   -> rdi
   q   -> rsi
   dx  -> xmm0
   cfl -> xmm1
   return -> xmm0 */

spark_cfldt:
        /* lambda = 1.0 / dx */
        mov     $0x3FF0000000000000, %rax
        movq    %rax, %xmm2
        divsd   %xmm0, %xmm2          /* xmm2 = 1.0 / dx */
        movapd  %xmm2, %xmm9          /* xmm9 = lambda */

        /* abs mask for doubles (clear sign bit) */
        mov     $0x7FFFFFFFFFFFFFFF, %rax
        movq    %rax, %xmm6

        /* Rstar = 0 */
        xorpd   %xmm10, %xmm10

        mov     %rdi, %rcx            /* loop counter = n */
        mov     %rsi, %r8             /* pointer into q */

.Lloop:
        movsd   (%r8), %xmm2          /* rho */
        movsd   8(%r8), %xmm3         /* u (x-velocity) */
        movsd   32(%r8), %xmm4        /* p (pressure) */
        movsd   40(%r8), %xmm5        /* gamma */

        mulsd   %xmm4, %xmm5          /* gamma * p */
        divsd   %xmm2, %xmm5          /* a2 = gamma*p/rho */
        sqrtsd  %xmm5, %xmm5          /* sqrt(a2) */

        andpd   %xmm6, %xmm3          /* |u| */
        addsd   %xmm5, %xmm3          /* s = |u| + sqrt(a2) */
        mulsd   %xmm9, %xmm3          /* R = s * lambda */

        maxsd   %xmm3, %xmm10         /* Rstar = max(Rstar, R) */

        add     $56, %r8              /* advance by 7 doubles = 56 bytes */
        dec     %rcx
        jnz     .Lloop

        /* if Rstar == 0 -> DBL_MAX, else cfl / Rstar */
        xorpd   %xmm0, %xmm0
        ucomisd %xmm0, %xmm10
        je      .Lzero

        movsd   %xmm1, %xmm0
        divsd   %xmm10, %xmm0
        ret

.Lzero:
        mov     $0x7FEFFFFFFFFFFFFF, %rax   /* DBL_MAX bit pattern */
        movq    %rax, %xmm0
        ret

        .size spark_cfldt, .-spark_cfldt
