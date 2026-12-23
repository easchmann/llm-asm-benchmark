/* spark_flattening: SPARK/PPM-style flattening coefficient
 *
 * void spark_flattening(long n, const double *q, double *flat)
 *   rdi = n, rsi = q, rdx = flat
 *
 * Cell stride is 7 doubles = 56 bytes; Q(i,v) lives at q + 56*(i+3) + 8*v.
 * With %r8 = &Q(ii,0), the needed offsets are:
 *   PRES(ii+1)=88  PRES(ii-1)=-24  PRES(ii+2)=144  PRES(ii-2)=-80
 *   PRES(ii)=32    GAMC(ii)=40     VELX(ii+1)=64   VELX(ii-1)=-48
 */

    .text
    .globl  spark_flattening
    .type   spark_flattening, @function

/* Compute f(ii) into %xmm0 for the cell pointed to by \base.
 * Clobbers %xmm0-%xmm6. Constants live in %xmm8-%xmm13. */
    .macro  COMPF base
    movsd   88(\base), %xmm1
    subsd   -24(\base), %xmm1          /* dp  = P(ii+1) - P(ii-1) */
    movsd   144(\base), %xmm2
    subsd   -80(\base), %xmm2          /* dp2 = P(ii+2) - P(ii-2) */
    andpd   %xmm8, %xmm1               /* ad  = |dp|  */
    andpd   %xmm8, %xmm2               /* ad2 = |dp2| */
    maxsd   %xmm9, %xmm2               /* ad2 > 1e-99 ? ad2 : 1e-99 */
    movapd  %xmm1, %xmm3
    divsd   %xmm2, %xmm3               /* beta = ad / ad2 */
    movsd   40(\base), %xmm4
    mulsd   32(\base), %xmm4           /* gamc * pres */
    divsd   %xmm4, %xmm1               /* z = ad / (gamc*pres) */

    movapd  %xmm11, %xmm0              /* 0.85 */
    subsd   %xmm3, %xmm0               /* 0.85 - beta */
    divsd   %xmm12, %xmm0              /* / (0.85 - 0.75)  [exact dbl] */
    minsd   %xmm10, %xmm0              /* f = f < 1.0 ? f : 1.0 */
    xorpd   %xmm5, %xmm5
    maxsd   %xmm5, %xmm0               /* f = f > 0.0 ? f : 0.0 */

    movsd   64(\base), %xmm6
    ucomisd -48(\base), %xmm6          /* VELX(ii+1) vs VELX(ii-1) */
    jp      .Lelse\@                   /* unordered -> C compare is false */
    jb      .Lthen\@
.Lelse\@:
    movapd  %xmm10, %xmm0              /* f = 1.0 */
    jmp     .Lfend\@
.Lthen\@:
    movapd  %xmm13, %xmm6              /* 0.75 */
    subsd   %xmm1, %xmm6               /* 0.75 - z */
    addsd   %xmm6, %xmm6               /* / (0.75-0.25) == *2, exact */
    minsd   %xmm10, %xmm6              /* fz = fz < 1.0 ? fz : 1.0 */
    maxsd   %xmm6, %xmm0               /* f  = f > fz ? f : fz */
.Lfend\@:
    .endm

spark_flattening:
    test    %rdi, %rdi
    jle     .Lret

    /* load constants */
    movsd   .LCabs(%rip), %xmm8        /* |x| mask            */
    movsd   .LCeps(%rip), %xmm9        /* 1e-99               */
    movsd   .LCone(%rip), %xmm10       /* 1.0                 */
    movsd   .LC085(%rip), %xmm11       /* 0.85                */
    movsd   .LCden(%rip), %xmm12       /* fl(0.85) - 0.75     */
    movsd   .LC075(%rip), %xmm13       /* 0.75                */

    lea     168(%rsi), %rsi            /* &Q(0,0) */

    /* prime the rolling window: f(-1) -> xmm14, f(0) -> xmm15 */
    lea     -56(%rsi), %r8             /* &Q(-1,0) */
    COMPF   %r8
    movapd  %xmm0, %xmm14
    add     $56, %r8                   /* &Q(0,0)  */
    COMPF   %r8
    movapd  %xmm0, %xmm15

    xor     %ecx, %ecx                 /* i = 0 */

    .p2align 4
.Lloop:
    add     $56, %r8                   /* &Q(i+1,0) */
    COMPF   %r8                        /* f(i+1) in xmm0 */

    movapd  %xmm10, %xmm7              /* m = 1.0 */
    minsd   %xmm14, %xmm7              /* m = m < f(i-1) ? m : f(i-1) */
    minsd   %xmm15, %xmm7              /* m = m < f(i)   ? m : f(i)   */
    minsd   %xmm0, %xmm7               /* m = m < f(i+1) ? m : f(i+1) */
    movsd   %xmm7, (%rdx,%rcx,8)

    movapd  %xmm15, %xmm14             /* shift window */
    movapd  %xmm0, %xmm15

    inc     %rcx
    cmp     %rcx, %rdi
    jne     .Lloop

.Lret:
    ret
    .size   spark_flattening, .-spark_flattening

    .section .rodata
    .align  8
.LCabs: .quad   0x7fffffffffffffff
.LCeps: .double 1e-99
.LCone: .double 1.0
.LC085: .quad   0x3feb333333333333     /* 0.85                            */
.LCden: .quad   0x3fb9999999999998     /* fl(0.85)-0.75, exactly repr.    */
.LC075: .double 0.75
    .section .note.GNU-stack,"",@progbits
