/* spark_shockdetect.S
 *
 * void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *
 *   n      -> %rdi
 *   q      -> %rsi          (cells -1 .. n, 7 doubles per cell)
 *   tiny   -> %xmm0
 *   shock  -> %rdx
 *
 * Cell record offsets (bytes):  0 density, 8 x-vel, 16 y-vel, 24 z-vel,
 *                              32 pressure, 40 gamma, 48 int. energy.
 * Cell j lives at q + 56*(j+1).
 */
        .text
        .p2align 4
        .globl  spark_shockdetect
        .type   spark_shockdetect, @function

/* Sound speed  c = sqrt(gamma*p / max(rho, tiny))  for the cell record at
 * \off(%reg).  Result in \dst; \t1, \t2 are scratch.  Expects tiny in %xmm8. */
.macro SOUND off, reg, dst, t1, t2
        movsd   \off(\reg), \t1         /* density                  */
        maxsd   %xmm8, \t1              /* rho_eff = max(rho, tiny) */
        movsd   \off+32(\reg), \t2      /* pressure                 */
        mulsd   \off+40(\reg), \t2      /* gamma * p                */
        divsd   \t1, \t2                /* gamma*p / rho_eff        */
        sqrtsd  \t2, \dst
.endm

spark_shockdetect:
        /* constants */
        movsd   .LC_half(%rip), %xmm9   /* 0.5                      */
        movsd   .LC_m01(%rip),  %xmm14  /* -0.1                     */
        movapd  .LC_abs(%rip),  %xmm13  /* 0x7fffffffffffffff mask  */
        movapd  %xmm0, %xmm8            /* tiny                     */

        /* sliding window of sound speeds: c(i-1) in %xmm10, c(i) in %xmm11 */
        SOUND   0,  %rsi, %xmm10, %xmm0, %xmm1    /* c of cell -1   */
        SOUND   56, %rsi, %xmm11, %xmm0, %xmm1    /* c of cell  0   */

        xorl    %ecx, %ecx              /* i = 0                    */
        movq    %rsi, %r8               /* &cell(i-1) = q + 56*i    */
.Lsd_loop:
        SOUND   112, %r8, %xmm12, %xmm0, %xmm1    /* c of cell i+1  */

        movsd   32(%r8),  %xmm0         /* p(i-1)                   */
        movsd   88(%r8),  %xmm1         /* p(i)                     */
        movsd   144(%r8), %xmm2         /* p(i+1)                   */
        movsd   8(%r8),   %xmm3         /* u(i-1)                   */
        movsd   120(%r8), %xmm4         /* u(i+1)                   */

        /* rhs1 = 0.5 * min(p(i-1), p(i), p(i+1)) */
        movapd  %xmm0, %xmm5
        minsd   %xmm1, %xmm5
        minsd   %xmm2, %xmm5
        mulsd   %xmm9, %xmm5

        /* rhs2 = -0.1 * min(c(i-1), c(i), c(i+1)) */
        movapd  %xmm10, %xmm6
        minsd   %xmm11, %xmm6
        minsd   %xmm12, %xmm6
        mulsd   %xmm14, %xmm6

        /* cond1: 0.5*|p(i+1)-p(i-1)| >= rhs1   <=>   rhs1 <= lhs1 */
        subsd   %xmm0, %xmm2
        andpd   %xmm13, %xmm2           /* fabs                     */
        mulsd   %xmm9, %xmm2            /* *0.5                     */
        cmplesd %xmm2, %xmm5

        /* cond2: 0.5*(u(i+1)-u(i-1)) <= rhs2 */
        subsd   %xmm3, %xmm4
        mulsd   %xmm9, %xmm4            /* *0.5                     */
        cmplesd %xmm6, %xmm4

        /* shock[i] = (cond1 && cond2) ? 1 : 0 */
        andpd   %xmm4, %xmm5
        movq    %xmm5, %rax             /* all-ones iff both hold   */
        andq    $1, %rax
        movq    %rax, (%rdx,%rcx,8)

        /* slide sound-speed window and advance */
        movapd  %xmm11, %xmm10
        movapd  %xmm12, %xmm11
        addq    $56, %r8
        incq    %rcx
        cmpq    %rdi, %rcx
        jl      .Lsd_loop
        ret
        .size   spark_shockdetect, .-spark_shockdetect

        .section .rodata
        .p2align 4
.LC_abs:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
.LC_half:
        .double 0.5
.LC_m01:
        .double -0.1

        .section .note.GNU-stack,"",@progbits
