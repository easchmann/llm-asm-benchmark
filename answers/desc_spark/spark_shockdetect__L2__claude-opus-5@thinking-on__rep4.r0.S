/* void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *   rdi = n, rsi = q, xmm0 = tiny, rdx = shock
 *
 * cell i fields live at q[7*(i+1)+v]; with rax = q + 56*i:
 *   cell i-1 -> 0(%rax), cell i -> 56(%rax), cell i+1 -> 112(%rax)
 *   rho +0, u +8, p +32, gamma +40
 */

        .text
        .globl  spark_shockdetect
        .type   spark_shockdetect, @function

/* dst <- sqrt(gamma*p / max(rho,tiny)) for the cell at \off(%rax) */
.macro  CSOUND off, dst
        movsd   \off+0(%rax), %xmm10        /* rho                */
        maxsd   %xmm0, %xmm10               /* max(rho, tiny)     */
        movsd   \off+40(%rax), \dst         /* gamma              */
        mulsd   \off+32(%rax), \dst         /* gamma*p            */
        divsd   %xmm10, \dst                /* /max(rho,tiny)     */
        sqrtsd  \dst, \dst
.endm

spark_shockdetect:
        testq   %rdi, %rdi
        jle     .Lret                       /* n < 1: nothing to do */

        movsd   .LChalf(%rip), %xmm6        /* 0.5   */
        movsd   .LCmtenth(%rip), %xmm7      /* -0.1  */
        movapd  .LCabs(%rip), %xmm11        /* |.| mask */

        movq    %rsi, %rax                  /* cursor at cell -1 */

        CSOUND  0,  %xmm3                   /* c_{-1} */
        CSOUND  56, %xmm4                   /* c_{0}  */

        xorl    %ecx, %ecx                  /* i = 0 */

        .p2align 4
.Lloop:
        CSOUND  112, %xmm5                  /* c_{i+1} */

        /* c_min = min(c_{i-1}, c_i, c_{i+1}) */
        movapd  %xmm3, %xmm2
        minsd   %xmm4, %xmm2
        minsd   %xmm5, %xmm2

        /* p_min = min(p_{i-1}, p_i, p_{i+1}) */
        movsd   32(%rax), %xmm1
        minsd   88(%rax), %xmm1
        minsd   144(%rax), %xmm1

        /* G_i = | 0.5*(p_{i+1} - p_{i-1}) | */
        movsd   144(%rax), %xmm8
        subsd   32(%rax), %xmm8
        mulsd   %xmm6, %xmm8
        andpd   %xmm11, %xmm8

        /* D_i = 0.5*(u_{i+1} - u_{i-1}) */
        movsd   120(%rax), %xmm9
        subsd   8(%rax), %xmm9
        mulsd   %xmm6, %xmm9

        mulsd   %xmm6, %xmm1                /* 0.5 * p_min  */
        mulsd   %xmm7, %xmm2                /* -0.1 * c_min */

        comisd  %xmm1, %xmm8                /* G_i >= 0.5*p_min ? */
        setae   %r8b
        comisd  %xmm9, %xmm2                /* -0.1*c_min >= D_i ? */
        setae   %r9b
        andl    %r9d, %r8d
        movzbl  %r8b, %r8d
        movq    %r8, (%rdx,%rcx,8)

        /* slide the sound-speed window */
        movapd  %xmm4, %xmm3
        movapd  %xmm5, %xmm4

        addq    $56, %rax
        incq    %rcx
        cmpq    %rdi, %rcx
        jl      .Lloop

.Lret:
        ret
        .size   spark_shockdetect, .-spark_shockdetect

        .section .rodata.cst16,"aM",@progbits,16
        .p2align 4
.LCabs:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff

        .section .rodata.cst8,"aM",@progbits,8
        .p2align 3
.LChalf:
        .double 0.5
.LCmtenth:
        .double -0.1

        .section .note.GNU-stack,"",@progbits
