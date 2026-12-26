/* spark_cfldt.S
 *
 * double spark_cfldt(long n, const double *q, double dx, double cfl)
 *
 * q: n cells, 7 doubles each:
 *   [0]=dens [1]=velx [2]=vely [3]=velz [4]=pres [5]=gamc [6]=rhoe
 *
 * maxrate = max over cells of (|velx| + sqrt(gamc*pres/dens)) / dx;
 * the C code compares (rate*cfl > maxrate*cfl), which is replicated
 * exactly by tracking maxrate and its product with cfl side by side.
 * Returns cfl/maxrate, or DBL_MAX if maxrate == 0.
 */

    .section .rodata
    .balign 16
.Labs_mask:
    .quad 0x7fffffffffffffff        /* fabs mask for low double   */
    .quad 0x0000000000000000        /* unused high double         */
.Lone:
    .quad 0x3ff0000000000000        /* 1.0                        */
    .quad 0x0000000000000000
.Ldbl_max:
    .quad 0x7fefffffffffffff        /* DBL_MAX                    */
    .quad 0x0000000000000000

    .text
    .globl spark_cfldt
    .type  spark_cfldt, @function
    .balign 16
spark_cfldt:
    /* rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl */

    movsd   .Lone(%rip), %xmm3      /* xmm3 = 1.0                 */
    divsd   %xmm0, %xmm3            /* xmm3 = inv = 1.0 / dx      */
    movapd  %xmm1, %xmm0            /* xmm0 = cfl                 */
    pxor    %xmm1, %xmm1            /* xmm1 = maxrate = 0.0       */
    pxor    %xmm2, %xmm2            /* xmm2 = maxrate*cfl = 0.0   */

.Lloop:
    movsd   (%rsi),   %xmm4         /* c[DENS]                    */
    movsd   8(%rsi),  %xmm5         /* c[VELX]                    */
    movsd   32(%rsi), %xmm6         /* c[PRES]                    */
    movsd   40(%rsi), %xmm7         /* c[GAMC]                    */

    andpd   .Labs_mask(%rip), %xmm5 /* u = |velx|                 */

    mulsd   %xmm6, %xmm7            /* gamc * pres                */
    divsd   %xmm4, %xmm7            /* gamc * pres / dens         */
    sqrtsd  %xmm7, %xmm7            /* sound speed                */
    addsd   %xmm5, %xmm7            /* u + cs                     */
    mulsd   %xmm3, %xmm7            /* rate = (u + cs) * inv      */

    movapd  %xmm7, %xmm5            /* save rate                  */
    mulsd   %xmm0, %xmm7            /* prod = rate * cfl          */

    comisd  %xmm2, %xmm7            /* prod > maxrate*cfl ?       */
    jbe     .Lskip                  /* (unordered or <= : no update) */
    movapd  %xmm7, %xmm2            /* maxrate*cfl = prod         */
    movapd  %xmm5, %xmm1            /* maxrate = rate             */
.Lskip:
    add     $56, %rsi               /* advance to next cell       */
    dec     %rdi
    jnz     .Lloop

    /* maxrate != 0.0 ? cfl / maxrate : DBL_MAX */
    pxor    %xmm4, %xmm4
    comisd  %xmm4, %xmm1            /* compare maxrate with 0.0   */
    jp      .Ldiv                   /* unordered counts as != 0   */
    je      .Liszero
.Ldiv:
    divsd   %xmm1, %xmm0            /* return cfl / maxrate       */
    ret
.Liszero:
    movsd   .Ldbl_max(%rip), %xmm0  /* return DBL_MAX             */
    ret

    .size spark_cfldt, .-spark_cfldt
