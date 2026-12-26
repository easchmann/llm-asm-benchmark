/* x86-64 AT&T syntax implementation of spark_shockdetect
 *
 * void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *
 * q layout: n+2 cells indexed -1..n, 7 doubles per cell:
 *   [0]=rho [1]=u [2]=v [3]=w [4]=p [5]=gamma [6]=ie
 * cell k (k = -1..n) starts at byte offset 56*(k+1) from q.
 *
 * System V AMD64 ABI:
 *   rdi = n
 *   rsi = q
 *   xmm0 = tiny
 *   rdx = shock
 */

    .text
    .globl spark_shockdetect
    .type spark_shockdetect,@function
spark_shockdetect:
    movsd   %xmm0, %xmm8          /* xmm8 = tau, kept for whole loop */

    /* rsi currently points at cell -1+? : at loop start for i=0,
       rsi (=q) points at cell -1, which is cell (i-1) for i=0.   */

.Lloop:
    /* ---- load cell i-1 (offset 0) ---- */
    movsd    0(%rsi), %xmm0       /* rho0 */
    movsd    8(%rsi), %xmm1       /* u0   */
    movsd   32(%rsi), %xmm2       /* p0   */
    movsd   40(%rsi), %xmm3       /* gamma0 */

    /* ---- load cell i (offset 56) ---- */
    movsd   56(%rsi), %xmm4       /* rho1 */
    movsd   88(%rsi), %xmm5       /* p1   */
    movsd   96(%rsi), %xmm6       /* gamma1 */

    /* ---- load cell i+1 (offset 112) ---- */
    movsd  112(%rsi), %xmm7       /* rho2 */
    movsd  120(%rsi), %xmm9       /* u2   */
    movsd  144(%rsi), %xmm10      /* p2   */
    movsd  152(%rsi), %xmm11      /* gamma2 */

    /* ---- c0 = sqrt(gamma0*p0 / max(rho0,tau)) -> xmm12 ---- */
    movsd   %xmm0, %xmm12
    maxsd   %xmm8, %xmm12
    movsd   %xmm3, %xmm13
    mulsd   %xmm2, %xmm13
    divsd   %xmm12, %xmm13
    sqrtsd  %xmm13, %xmm12

    /* ---- c1 = sqrt(gamma1*p1 / max(rho1,tau)) -> xmm13 ---- */
    movsd   %xmm4, %xmm13
    maxsd   %xmm8, %xmm13
    movsd   %xmm6, %xmm14
    mulsd   %xmm5, %xmm14
    divsd   %xmm13, %xmm14
    sqrtsd  %xmm14, %xmm13

    /* ---- c2 = sqrt(gamma2*p2 / max(rho2,tau)) -> xmm14 ---- */
    movsd   %xmm7, %xmm14
    maxsd   %xmm8, %xmm14
    movsd   %xmm11, %xmm15
    mulsd   %xmm10, %xmm15
    divsd   %xmm14, %xmm15
    sqrtsd  %xmm15, %xmm14

    /* ---- c_min = min(c0,c1,c2) -> xmm15 ---- */
    movsd   %xmm12, %xmm15
    minsd   %xmm13, %xmm15
    minsd   %xmm14, %xmm15

    /* ---- p_min = min(p0,p1,p2) -> xmm0 (rho0 no longer needed) ---- */
    movsd   %xmm2, %xmm0
    minsd   %xmm5, %xmm0
    minsd   %xmm10, %xmm0

    /* ---- G = |0.5*(p2-p0)| -> xmm3 (gamma0 no longer needed) ---- */
    movsd   %xmm10, %xmm3
    subsd   %xmm2, %xmm3
    mulsd   .Lhalf(%rip), %xmm3
    andpd   .Labsmask(%rip), %xmm3

    /* ---- D = 0.5*(u2-u0) -> xmm4 (rho1 no longer needed) ---- */
    movsd   %xmm9, %xmm4
    subsd   %xmm1, %xmm4
    mulsd   .Lhalf(%rip), %xmm4

    /* ---- threshold1 = 0.5*p_min -> xmm0 ---- */
    mulsd   .Lhalf(%rip), %xmm0

    /* ---- threshold2 = -(0.1*c_min) -> xmm15 ---- */
    mulsd   .Ltenth(%rip), %xmm15
    xorpd   .Lsignmask(%rip), %xmm15

    xor     %eax, %eax
    comisd  %xmm0, %xmm3           /* flags = G - threshold1 */
    jb      .Lstore                /* if G < threshold1 -> no shock */
    comisd  %xmm4, %xmm15          /* flags = threshold2 - D */
    jb      .Lstore                /* if threshold2 < D -> no shock */
    mov     $1, %eax
.Lstore:
    mov     %rax, (%rdx)

    add     $56, %rsi
    add     $8, %rdx
    dec     %rdi
    jnz     .Lloop

    ret
    .size spark_shockdetect, . - spark_shockdetect

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5
.Ltenth:
    .double 0.1
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.Lsignmask:
    .quad 0x8000000000000000
    .quad 0x8000000000000000
