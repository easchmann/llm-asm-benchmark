        .text
        .globl  gemm
        .type   gemm, @function

gemm:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12          /* ni */
        movq    %rsi, %r13          /* nj */
        movq    %rdx, %r14          /* nk */
        movq    %rcx, %rbx          /* C */
        movq    %r8,  %rbp          /* A */
        movq    %r9,  %r15          /* B */

        movapd  %xmm0, %xmm12       /* alpha */
        movapd  %xmm1, %xmm13       /* beta */
        unpcklpd %xmm13, %xmm13     /* broadcast beta to both lanes */

        xorq    %r11, %r11          /* i = 0 */

.L_loop_i:
        cmpq    %r12, %r11
        jge     .L_end_all

        /* rdi = &C[i][0] */
        movq    %r11, %rax
        imulq   %r13, %rax
        leaq    (%rbx,%rax,8), %rdi

        /* rsi = &A[i][0] */
        movq    %r11, %rax
        imulq   %r14, %rax
        leaq    (%rbp,%rax,8), %rsi

        /* Scale C row by beta */
        movq    %r13, %rax
        shrq    $1, %rax
        shlq    $1, %rax
        xorq    %r8, %r8
        testq   %rax, %rax
        jz      .L_scale_tail

.L_scale_vec:
        movupd  (%rdi,%r8,8), %xmm0
        mulpd   %xmm13, %xmm0
        movupd  %xmm0, (%rdi,%r8,8)
        addq    $2, %r8
        cmpq    %rax, %r8
        jl      .L_scale_vec

.L_scale_tail:
        cmpq    %r13, %r8
        jge     .L_scale_done
        movsd   (%rdi,%r8,8), %xmm0
        mulsd   %xmm13, %xmm0
        movsd   %xmm0, (%rdi,%r8,8)
        incq    %r8
        jmp     .L_scale_tail

.L_scale_done:

        xorq    %r9, %r9            /* k = 0 */

.L_loop_k:
        cmpq    %r14, %r9
        jge     .L_end_k

        /* xmm0 = alpha * A[i][k], broadcast */
        movsd   (%rsi,%r9,8), %xmm0
        mulsd   %xmm12, %xmm0
        unpcklpd %xmm0, %xmm0

        /* rdx = &B[k][0] */
        movq    %r9, %rax
        imulq   %r13, %rax
        leaq    (%r15,%rax,8), %rdx

        /* C[j..j+1] += alpha * A[i][k] * B[k][j..j+1] */
        movq    %r13, %rax
        shrq    $1, %rax
        shlq    $1, %rax
        xorq    %r8, %r8
        testq   %rax, %rax
        jz      .L_mul_tail

.L_mul_vec:
        movupd  (%rdx,%r8,8), %xmm1
        mulpd   %xmm0, %xmm1
        movupd  (%rdi,%r8,8), %xmm2
        addpd   %xmm1, %xmm2
        movupd  %xmm2, (%rdi,%r8,8)
        addq    $2, %r8
        cmpq    %rax, %r8
        jl      .L_mul_vec

.L_mul_tail:
        cmpq    %r13, %r8
        jge     .L_mul_done
        movsd   (%rdx,%r8,8), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   (%rdi,%r8,8), %xmm2
        addsd   %xmm1, %xmm2
        movsd   %xmm2, (%rdi,%r8,8)
        incq    %r8
        jmp     .L_mul_tail

.L_mul_done:
        incq    %r9
        jmp     .L_loop_k

.L_end_k:
        incq    %r11
        jmp     .L_loop_i

.L_end_all:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .section .note.GNU-stack,"",@progbits
