/* spark_weno: 5th-order WENO reconstruction, x86-64 SysV AT&T syntax */

        .section .rodata
        .align 16
c_13_12:  .double 1.0833333333333333
c_1_4:    .double 0.25
c_eps:    .double 1e-36
c_one:    .double 1.0
c_two:    .double 2.0
c_three:  .double 3.0
c_four:   .double 4.0
c_five:   .double 5.0
c_seven:  .double 7.0
c_eleven: .double 11.0
c_six:    .double 6.0
c_d1r:    .double 0.1
c_d2:     .double 0.6
c_d3r:    .double 0.3
c_d1l:    .double 0.3
c_d3l:    .double 0.1
c_zero:   .double 0.0

        .section .text
        .globl spark_weno
        .type spark_weno,@function
spark_weno:
        /* rdi=n, rsi=q, rdx=flat, xmm0=smalldens, xmm1=smallpres, rcx=qm, r8=qp */
        testq   %rdi, %rdi
        jle     .Lret_empty

        movsd   %xmm0, %xmm14          /* smalldens, persists whole function */
        movsd   %xmm1, %xmm15          /* smallpres, persists whole function */

        subq    $128, %rsp

.Louter:
        movsd   (%rdx), %xmm13         /* f */
        addq    $8, %rdx
        movsd   c_one(%rip), %xmm12
        subsd   %xmm13, %xmm12         /* omf = 1 - f */

        xorq    %r9, %r9               /* v = 0 */

.Linner:
        movsd   (%rsi), %xmm0          /* s0 */
        movsd   56(%rsi), %xmm1        /* s1 */
        movsd   112(%rsi), %xmm2       /* s2 */
        movsd   168(%rsi), %xmm3       /* s3 */
        movsd   224(%rsi), %xmm4       /* s4 */

        /* b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2 */
        movsd   %xmm1, %xmm7
        mulsd   c_two(%rip), %xmm7
        movsd   %xmm0, %xmm5
        subsd   %xmm7, %xmm5
        addsd   %xmm2, %xmm5
        movsd   %xmm1, %xmm7
        mulsd   c_four(%rip), %xmm7
        movsd   %xmm2, %xmm8
        mulsd   c_three(%rip), %xmm8
        movsd   %xmm0, %xmm6
        subsd   %xmm7, %xmm6
        addsd   %xmm8, %xmm6
        mulsd   %xmm5, %xmm5
        mulsd   %xmm6, %xmm6
        mulsd   c_13_12(%rip), %xmm5
        mulsd   c_1_4(%rip), %xmm6
        addsd   %xmm6, %xmm5
        movsd   %xmm5, 0(%rsp)

        /* b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2 */
        movsd   %xmm2, %xmm7
        mulsd   c_two(%rip), %xmm7
        movsd   %xmm1, %xmm5
        subsd   %xmm7, %xmm5
        addsd   %xmm3, %xmm5
        movsd   %xmm1, %xmm6
        subsd   %xmm3, %xmm6
        mulsd   %xmm5, %xmm5
        mulsd   %xmm6, %xmm6
        mulsd   c_13_12(%rip), %xmm5
        mulsd   c_1_4(%rip), %xmm6
        addsd   %xmm6, %xmm5
        movsd   %xmm5, 8(%rsp)

        /* b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2 */
        movsd   %xmm3, %xmm7
        mulsd   c_two(%rip), %xmm7
        movsd   %xmm2, %xmm5
        subsd   %xmm7, %xmm5
        addsd   %xmm4, %xmm5
        movsd   %xmm2, %xmm7
        mulsd   c_three(%rip), %xmm7
        movsd   %xmm3, %xmm8
        mulsd   c_four(%rip), %xmm8
        movsd   %xmm7, %xmm6
        subsd   %xmm8, %xmm6
        addsd   %xmm4, %xmm6
        mulsd   %xmm5, %xmm5
        mulsd   %xmm6, %xmm6
        mulsd   c_13_12(%rip), %xmm5
        mulsd   c_1_4(%rip), %xmm6
        addsd   %xmm6, %xmm5
        movsd   %xmm5, 16(%rsp)

        /* tau = |b1 - b3| */
        movsd   0(%rsp), %xmm5
        subsd   16(%rsp), %xmm5
        movq    %xmm5, %rax
        btr     $63, %rax
        movq    %rax, %xmm5
        movsd   %xmm5, 24(%rsp)

        /* c1, c2, c3 */
        movsd   0(%rsp), %xmm5
        addsd   c_eps(%rip), %xmm5
        movsd   24(%rsp), %xmm6
        divsd   %xmm5, %xmm6
        addsd   c_one(%rip), %xmm6
        movsd   %xmm6, 32(%rsp)

        movsd   8(%rsp), %xmm5
        addsd   c_eps(%rip), %xmm5
        movsd   24(%rsp), %xmm6
        divsd   %xmm5, %xmm6
        addsd   c_one(%rip), %xmm6
        movsd   %xmm6, 40(%rsp)

        movsd   16(%rsp), %xmm5
        addsd   c_eps(%rip), %xmm5
        movsd   24(%rsp), %xmm6
        divsd   %xmm5, %xmm6
        addsd   c_one(%rip), %xmm6
        movsd   %xmm6, 48(%rsp)

        /* right weights */
        movsd   32(%rsp), %xmm5
        mulsd   c_d1r(%rip), %xmm5
        movsd   40(%rsp), %xmm6
        mulsd   c_d2(%rip), %xmm6
        movsd   48(%rsp), %xmm7
        mulsd   c_d3r(%rip), %xmm7
        movsd   %xmm5, %xmm8
        addsd   %xmm6, %xmm8
        addsd   %xmm7, %xmm8
        movsd   %xmm5, %xmm9
        divsd   %xmm8, %xmm9
        movsd   %xmm9, 88(%rsp)
        movsd   %xmm6, %xmm9
        divsd   %xmm8, %xmm9
        movsd   %xmm9, 96(%rsp)
        movsd   %xmm7, %xmm9
        divsd   %xmm8, %xmm9
        movsd   %xmm9, 104(%rsp)

        /* R (before /6) */
        movsd   %xmm0, %xmm5
        mulsd   c_two(%rip), %xmm5
        movsd   %xmm1, %xmm6
        mulsd   c_seven(%rip), %xmm6
        subsd   %xmm6, %xmm5
        movsd   %xmm2, %xmm6
        mulsd   c_eleven(%rip), %xmm6
        addsd   %xmm6, %xmm5
        mulsd   88(%rsp), %xmm5

        movsd   %xmm2, %xmm6
        mulsd   c_five(%rip), %xmm6
        movsd   %xmm1, %xmm7
        subsd   %xmm7, %xmm6
        movsd   %xmm3, %xmm7
        mulsd   c_two(%rip), %xmm7
        addsd   %xmm7, %xmm6
        mulsd   96(%rsp), %xmm6
        addsd   %xmm6, %xmm5

        movsd   %xmm2, %xmm7
        mulsd   c_two(%rip), %xmm7
        movsd   %xmm3, %xmm8
        mulsd   c_five(%rip), %xmm8
        addsd   %xmm8, %xmm7
        subsd   %xmm4, %xmm7
        mulsd   104(%rsp), %xmm7
        addsd   %xmm7, %xmm5
        divsd   c_six(%rip), %xmm5
        movsd   %xmm5, 112(%rsp)        /* r_pre */

        /* left weights */
        movsd   32(%rsp), %xmm5
        mulsd   c_d1l(%rip), %xmm5
        movsd   40(%rsp), %xmm6
        mulsd   c_d2(%rip), %xmm6
        movsd   48(%rsp), %xmm7
        mulsd   c_d3l(%rip), %xmm7
        movsd   %xmm5, %xmm8
        addsd   %xmm6, %xmm8
        addsd   %xmm7, %xmm8
        movsd   %xmm5, %xmm9
        divsd   %xmm8, %xmm9
        movsd   %xmm9, 88(%rsp)
        movsd   %xmm6, %xmm9
        divsd   %xmm8, %xmm9
        movsd   %xmm9, 96(%rsp)
        movsd   %xmm7, %xmm9
        divsd   %xmm8, %xmm9
        movsd   %xmm9, 104(%rsp)

        /* L (before /6) */
        movsd   %xmm1, %xmm5
        mulsd   c_five(%rip), %xmm5
        movsd   %xmm2, %xmm6
        mulsd   c_two(%rip), %xmm6
        addsd   %xmm6, %xmm5
        subsd   %xmm0, %xmm5
        mulsd   88(%rsp), %xmm5

        movsd   %xmm1, %xmm6
        mulsd   c_two(%rip), %xmm6
        movsd   %xmm2, %xmm7
        mulsd   c_five(%rip), %xmm7
        addsd   %xmm7, %xmm6
        subsd   %xmm3, %xmm6
        mulsd   96(%rsp), %xmm6
        addsd   %xmm6, %xmm5

        movsd   %xmm2, %xmm7
        mulsd   c_eleven(%rip), %xmm7
        movsd   %xmm3, %xmm8
        mulsd   c_seven(%rip), %xmm8
        subsd   %xmm8, %xmm7
        movsd   %xmm4, %xmm8
        mulsd   c_two(%rip), %xmm8
        addsd   %xmm8, %xmm7
        mulsd   104(%rsp), %xmm7
        addsd   %xmm7, %xmm5
        divsd   c_six(%rip), %xmm5
        movsd   %xmm5, 120(%rsp)        /* l_pre */

        /* blend with flatness */
        movsd   112(%rsp), %xmm5
        mulsd   %xmm13, %xmm5
        movsd   %xmm2, %xmm6
        mulsd   %xmm12, %xmm6
        addsd   %xmm6, %xmm5            /* r */

        movsd   120(%rsp), %xmm7
        mulsd   %xmm13, %xmm7
        movsd   %xmm2, %xmm8
        mulsd   %xmm12, %xmm8
        addsd   %xmm8, %xmm7            /* l */

        /* monotonicity clamp */
        movsd   %xmm5, %xmm9
        subsd   %xmm2, %xmm9            /* r - s2 */
        movsd   %xmm2, %xmm10
        subsd   %xmm7, %xmm10           /* s2 - l */
        mulsd   %xmm10, %xmm9
        movsd   c_zero(%rip), %xmm11
        ucomisd %xmm11, %xmm9
        jbe     .Lclamp
        jmp     .Lnoclamp
.Lclamp:
        movsd   %xmm2, %xmm5
        movsd   %xmm2, %xmm7
.Lnoclamp:

        cmpq    $0, %r9
        je      .Ldens
        cmpq    $4, %r9
        je      .Lpres
        jmp     .Lstorev
.Ldens:
        maxsd   %xmm14, %xmm5
        maxsd   %xmm14, %xmm7
        jmp     .Lstorev
.Lpres:
        maxsd   %xmm15, %xmm5
        maxsd   %xmm15, %xmm7
.Lstorev:
        movsd   %xmm5, (%r8)
        movsd   %xmm7, (%rcx)

        addq    $8, %rsi
        addq    $8, %r8
        addq    $8, %rcx
        incq    %r9
        cmpq    $7, %r9
        jl      .Linner

        decq    %rdi
        jnz     .Louter

        addq    $128, %rsp
.Lret_empty:
        ret
        .size spark_weno, . - spark_weno
