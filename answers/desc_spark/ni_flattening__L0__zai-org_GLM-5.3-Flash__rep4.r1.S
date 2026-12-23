/*
 * void ni_flattening(long n, const double *q, double *flat)
 *
 * rdi = n, rsi = q, rdx = flat
 *
 * Flattening coefficient (AMR/PPM-style) for n cells with 2 guard cells
 * on each side.  q[0] corresponds to cell -2, so cell i's field v is at
 * q[7*i + 14 + v] (7 doubles per cell):
 *   [0]=dens [1]=velx [2]=vely [3]=velz [4]=pres [5]=gamc [6]=rhoe
 *
 * Offsets used below, relative to p = q + 7*i:
 *   pres(i+2) = 32   pres(i-2) =  4
 *   pres(i+1) = 25   pres(i-1) = 11
 *   pres(i)   = 18   gamc(i)   = 19
 *   velx(i)   = 15   velx(i+1) = 22
 */

    .text
    .globl ni_flattening
    .type  ni_flattening,@function

ni_flattening:
    testq %rdi, %rdi                  /* guard against n <= 0 */
    jle   .Ldone

.Lloop:
    /* dp2 = |P(i+2) - P(i-2)| */
    movsd  32(%rsi), %xmm1
    subsd   4(%rsi), %xmm1
    andpd  .Labsmask(%rip), %xmm1     /* xmm1 = |dp2| */

    /* dp = |P(i+1) - P(i-1)| */
    movsd  25(%rsi), %xmm3
    subsd  11(%rsi), %xmm3
    andpd  .Labsmask(%rip), %xmm3     /* xmm3 = |dp| */

    /* b = dp / (dp2 > 1e-99 ? dp2 : 1e-99) */
    movsd  .Lc1e99(%rip), %xmm4
    maxsd  %xmm1, %xmm4               /* xmm4 = max(dp2, 1e-99) */
    movaps %xmm3, %xmm0
    divsd  %xmm4, %xmm0               /* xmm0 = b */

    /* a = (0.85 - b) / 0.10, clamped to [0, 1] */
    movsd  .Lc085(%rip), %xmm5
    subsd  %xmm0, %xmm5               /* 0.85 - b */
    divsd  .Lc010(%rip), %xmm5        /* / 0.10 */
    minsd  .Lcone(%rip), %xmm5        /* a = min(a, 1.0) */
    maxsd  .Lczero(%rip), %xmm5       /* a = max(a, 0.0) */

    /* z = dp / (gamc(i) * pres(i)) */
    movsd  19(%rsi), %xmm6
    mulsd  18(%rsi), %xmm6
    movaps %xmm3, %xmm2
    divsd  %xmm6, %xmm2               /* xmm2 = z */

    /* f = 1.0 */
    movsd  .Lcone(%rip), %xmm0

    /* if (VELX(i+1) < VELX(i)) */
    movsd  22(%rsi), %xmm7
    comisd 15(%rsi), %xmm7            /* compare velx(i+1) vs velx(i) */
    jae    .Lnoshear                  /* CF=0  =>  velx(i+1) >= velx(i) */

    /* fz = (0.75 - z) / 0.50, clamped to <= 1 */
    movsd  .Lc075(%rip), %xmm4
    subsd  %xmm2, %xmm4               /* 0.75 - z */
    divsd  .Lc050(%rip), %xmm4        /* / 0.50 */
    minsd  .Lcone(%rip), %xmm4        /* fz = min(fz, 1.0) */

    /* f = max(a, fz) */
    maxsd  %xmm5, %xmm4
    movaps %xmm4, %xmm0

.Lnoshear:
    /* flat[i] = min(f, 1.0) */
    minsd  .Lcone(%rip), %xmm0
    movsd  %xmm0, (%rdx)

    addq   $56, %rsi                  /* advance 7 doubles in q */
    addq   $8, %rdx                   /* advance one output */
    decq   %rdi
    jne    .Lloop

.Ldone:
    ret
    .size ni_flattening, .-ni_flattening

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff          /* abs-mask for doubles */
    .quad 0x0000000000000000
.Lcone:  .double 1.0
.Lc1e99: .double 1e-99
.Lc085:  .double 0.85
.Lc010:  .double 0.10
.Lc075:  .double 0.75
.Lc050:  .double 0.50
.Lczero: .double 0.0
