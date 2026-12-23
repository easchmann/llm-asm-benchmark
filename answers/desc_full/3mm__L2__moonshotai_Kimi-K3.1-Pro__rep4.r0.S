        .text
        .globl  mm3
        .type   mm3, @function

mm3:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $16, %rsp

        /* Preserve the dimensions in callee-saved registers. */
        movq    %rdi, %r12              /* ni */
        movq    %rsi, %r13              /* nj */
        movq    %rdx, %r14              /* nk */
        movq    %rcx, %r15              /* nl */
        movq    %r8,  %rbx              /* nm */
        movq    %r9,  -48(%rbp)         /* save E */

        /*
         * E = A * B
         *
         * r10 = current E row
         * r11 = current element of A
         * r8  = nj * 8, the row size of B and E
         */
        movq    %r9, %r10
        movq    16(%rbp), %r11          /* A */
        leaq    (,%r13,8), %r8
        movq    %r12, %rdi

.L_e_row:
        /* Clear one E row. */
        movq    %r10, %rax
        movq    %r13, %rcx
        vxorpd  %ymm1, %ymm1, %ymm1
        cmpq    $4, %rcx
        jb      .L_e_zero_tail

.L_e_zero_vec:
        vmovupd %ymm1, (%rax)
        addq    $32, %rax
        subq    $4, %rcx
        cmpq    $4, %rcx
        jae     .L_e_zero_vec

.L_e_zero_tail:
        testq   %rcx, %rcx
        jz      .L_e_zero_done

.L_e_zero_scalar:
        vmovsd  %xmm1, (%rax)
        addq    $8, %rax
        decq    %rcx
        jnz     .L_e_zero_scalar

.L_e_zero_done:
        movq    24(%rbp), %rsi          /* B, reset for each E row */
        movq    %r14, %rdx              /* k = nk */

.L_e_k:
        vbroadcastsd (%r11), %ymm0      /* A[i,k] */
        addq    $8, %r11

        movq    %rsi, %rax              /* current B row */
        movq    %r10, %rcx              /* current E row */
        movq    %r13, %r9               /* elements remaining */
        cmpq    $4, %r9
        jb      .L_e_tail

.L_e_vec:
        vmovupd (%rax), %ymm2
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  (%rcx), %ymm2, %ymm2
        vmovupd %ymm2, (%rcx)
        addq    $32, %rax
        addq    $32, %rcx
        subq    $4, %r9
        cmpq    $4, %r9
        jae     .L_e_vec

.L_e_tail:
        testq   %r9, %r9
        jz      .L_e_k_done

.L_e_scalar:
        vmovsd  (%rax), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vaddsd  (%rcx), %xmm2, %xmm2
        vmovsd  %xmm2, (%rcx)
        addq    $8, %rax
        addq    $8, %rcx
        decq    %r9
        jnz     .L_e_scalar

.L_e_k_done:
        addq    %r8, %rsi               /* next B row */
        decq    %rdx
        jnz     .L_e_k

        addq    %r8, %r10               /* next E row */
        decq    %rdi
        jnz     .L_e_row

        /*
         * F = C * D
         *
         * r10 = current F row
         * r11 = current element of C
         * r8  = nl * 8, the row size of D and F
         */
        movq    32(%rbp), %r10          /* F */
        movq    40(%rbp), %r11          /* C */
        leaq    (,%r15,8), %r8
        movq    %r13, %rdi              /* nj rows */

.L_f_row:
        /* Clear one F row. */
        movq    %r10, %rax
        movq    %r15, %rcx
        vxorpd  %ymm1, %ymm1, %ymm1
        cmpq    $4, %rcx
        jb      .L_f_zero_tail

.L_f_zero_vec:
        vmovupd %ymm1, (%rax)
        addq    $32, %rax
        subq    $4, %rcx
        cmpq    $4, %rcx
        jae     .L_f_zero_vec

.L_f_zero_tail:
        testq   %rcx, %rcx
        jz      .L_f_zero_done

.L_f_zero_scalar:
        vmovsd  %xmm1, (%rax)
        addq    $8, %rax
        decq    %rcx
        jnz     .L_f_zero_scalar

.L_f_zero_done:
        movq    48(%rbp), %rsi          /* D, reset for each F row */
        movq    %rbx, %rdx              /* m = nm */

.L_f_m:
        vbroadcastsd (%r11), %ymm0      /* C[j,m] */
        addq    $8, %r11

        movq    %rsi, %rax              /* current D row */
        movq    %r10, %rcx              /* current F row */
        movq    %r15, %r9
        cmpq    $4, %r9
        jb      .L_f_tail

.L_f_vec:
        vmovupd (%rax), %ymm2
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  (%rcx), %ymm2, %ymm2
        vmovupd %ymm2, (%rcx)
        addq    $32, %rax
        addq    $32, %rcx
        subq    $4, %r9
        cmpq    $4, %r9
        jae     .L_f_vec

.L_f_tail:
        testq   %r9, %r9
        jz      .L_f_m_done

.L_f_scalar:
        vmovsd  (%rax), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vaddsd  (%rcx), %xmm2, %xmm2
        vmovsd  %xmm2, (%rcx)
        addq    $8, %rax
        addq    $8, %rcx
        decq    %r9
        jnz     .L_f_scalar

.L_f_m_done:
        addq    %r8, %rsi               /* next D row */
        decq    %rdx
        jnz     .L_f_m

        addq    %r8, %r10               /* next F row */
        decq    %rdi
        jnz     .L_f_row

        /*
         * G = E * F
         *
         * r10 = current G row
         * r11 = current element of E
         * r8  = nl * 8, the row size of F and G
         */
        movq    56(%rbp), %r10          /* G */
        movq    -48(%rbp), %r11         /* E */
        leaq    (,%r15,8), %r8
        movq    %r12, %rdi              /* ni rows */

.L_g_row:
        /* Clear one G row. */
        movq    %r10, %rax
        movq    %r15, %rcx
        vxorpd  %ymm1, %ymm1, %ymm1
        cmpq    $4, %rcx
        jb      .L_g_zero_tail

.L_g_zero_vec:
        vmovupd %ymm1, (%rax)
        addq    $32, %rax
        subq    $4, %rcx
        cmpq    $4, %rcx
        jae     .L_g_zero_vec

.L_g_zero_tail:
        testq   %rcx, %rcx
        jz      .L_g_zero_done

.L_g_zero_scalar:
        vmovsd  %xmm1, (%rax)
        addq    $8, %rax
        decq    %rcx
        jnz     .L_g_zero_scalar

.L_g_zero_done:
        movq    32(%rbp), %rsi          /* F, reset for each G row */
        movq    %r13, %rdx              /* k = nj */

.L_g_k:
        vbroadcastsd (%r11), %ymm0      /* E[i,k] */
        addq    $8, %r11

        movq    %rsi, %rax              /* current F row */
        movq    %r10, %rcx              /* current G row */
        movq    %r15, %r9
        cmpq    $4, %r9
        jb      .L_g_tail

.L_g_vec:
        vmovupd (%rax), %ymm2
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  (%rcx), %ymm2, %ymm2
        vmovupd %ymm2, (%rcx)
        addq    $32, %rax
        addq    $32, %rcx
        subq    $4, %r9
        cmpq    $4, %r9
        jae     .L_g_vec

.L_g_tail:
        testq   %r9, %r9
        jz      .L_g_k_done

.L_g_scalar:
        vmovsd  (%rax), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vaddsd  (%rcx), %xmm2, %xmm2
        vmovsd  %xmm2, (%rcx)
        addq    $8, %rax
        addq    $8, %rcx
        decq    %r9
        jnz     .L_g_scalar

.L_g_k_done:
        addq    %r8, %rsi               /* next F row */
        decq    %rdx
        jnz     .L_g_k

        addq    %r8, %r10               /* next G row */
        decq    %rdi
        jnz     .L_g_row

        vzeroupper

        addq    $16, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   mm3, .-mm3
        .section .note.GNU-stack,"",@progbits
