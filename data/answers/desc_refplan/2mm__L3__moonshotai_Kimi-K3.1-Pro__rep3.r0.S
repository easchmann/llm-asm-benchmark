        .text
        .globl  mm2
        .type   mm2, @function
mm2:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* Stack arguments after the six pushes. */
        movq    56(%rsp), %r10          /* B */
        movq    64(%rsp), %r11          /* C */
        movq    72(%rsp), %r12          /* D */

        /*
         * Phase 1: tmp = alpha * A * B.
         *
         * rbx = i, rbp = k, rax = j
         * r13 = current tmp row, r14 = current A row
         * r15 = current B row, r9 = nj rounded down to a multiple of 4
         */
        movq    %r9, %r14               /* A */
        movq    %r8, %r13               /* tmp */
        movq    %rsi, %r9
        andq    $-4, %r9
        xorl    %ebx, %ebx

.Lphase1_row:
        /* Clear the current tmp row. */
        vxorpd  %ymm4, %ymm4, %ymm4
        xorl    %eax, %eax
        testq   %r9, %r9
        je      .Lphase1_zero_tail

.Lphase1_zero_vector:
        vmovupd %ymm4, (%r13,%rax,8)
        addq    $4, %rax
        cmpq    %r9, %rax
        jb      .Lphase1_zero_vector

.Lphase1_zero_tail:
        cmpq    %rsi, %rax
        jae     .Lphase1_zero_done

.Lphase1_zero_scalar:
        vmovsd  %xmm4, (%r13,%rax,8)
        incq    %rax
        cmpq    %rsi, %rax
        jb      .Lphase1_zero_scalar

.Lphase1_zero_done:
        xorl    %ebp, %ebp
        movq    %r10, %r15              /* Restart at row 0 of B. */

.Lphase1_k:
        /* xmm2 = alpha * A[i][k]; ymm2 = four copies of that value. */
        vmulsd  (%r14,%rbp,8), %xmm0, %xmm2
        vmovddup %xmm2, %xmm2
        vinsertf128 $1, %xmm2, %ymm2, %ymm2

        xorl    %eax, %eax
        testq   %r9, %r9
        je      .Lphase1_update_tail

.Lphase1_update_vector:
        vmovupd (%r15,%rax,8), %ymm4    /* B[k][j..j+3] */
        vmovupd (%r13,%rax,8), %ymm5    /* tmp[i][j..j+3] */
        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm5, %ymm4, %ymm4
        vmovupd %ymm4, (%r13,%rax,8)
        addq    $4, %rax
        cmpq    %r9, %rax
        jb      .Lphase1_update_vector

.Lphase1_update_tail:
        cmpq    %rsi, %rax
        jae     .Lphase1_k_done

.Lphase1_update_scalar:
        vmovsd  (%r15,%rax,8), %xmm4
        vmulsd  %xmm2, %xmm4, %xmm4
        vaddsd  (%r13,%rax,8), %xmm4, %xmm4
        vmovsd  %xmm4, (%r13,%rax,8)
        incq    %rax
        cmpq    %rsi, %rax
        jb      .Lphase1_update_scalar

.Lphase1_k_done:
        incq    %rbp
        leaq    (%r15,%rsi,8), %r15     /* Next row of B. */
        cmpq    %rdx, %rbp
        jb      .Lphase1_k

        incq    %rbx
        leaq    (%r13,%rsi,8), %r13     /* Next row of tmp. */
        leaq    (%r14,%rdx,8), %r14     /* Next row of A. */
        cmpq    %rdi, %rbx
        jb      .Lphase1_row

        /*
         * Phase 2: D = beta * D + tmp * C.
         *
         * rbx = i, rbp = j, rax = l
         * r13 = current tmp row, r14 = current D row
         * r15 = current C row, r9 = nl rounded down to a multiple of 4
         */
        xorl    %ebx, %ebx
        movq    %r8, %r13
        movq    %r12, %r14
        movq    %rcx, %r9
        andq    $-4, %r9

        /* ymm3 = four copies of beta, without changing xmm1. */
        vmovddup %xmm1, %xmm3
        vinsertf128 $1, %xmm3, %ymm3, %ymm3

.Lphase2_row:
        /* Scale the current D row by beta. */
        xorl    %eax, %eax
        testq   %r9, %r9
        je      .Lphase2_scale_tail

.Lphase2_scale_vector:
        vmovupd (%r14,%rax,8), %ymm4
        vmulpd  %ymm3, %ymm4, %ymm4
        vmovupd %ymm4, (%r14,%rax,8)
        addq    $4, %rax
        cmpq    %r9, %rax
        jb      .Lphase2_scale_vector

.Lphase2_scale_tail:
        cmpq    %rcx, %rax
        jae     .Lphase2_scale_done

.Lphase2_scale_scalar:
        vmulsd  (%r14,%rax,8), %xmm1, %xmm4
        vmovsd  %xmm4, (%r14,%rax,8)
        incq    %rax
        cmpq    %rcx, %rax
        jb      .Lphase2_scale_scalar

.Lphase2_scale_done:
        xorl    %ebp, %ebp
        movq    %r11, %r15              /* Restart at row 0 of C. */

.Lphase2_j:
        /* Broadcast tmp[i][j], retaining its scalar value in xmm2. */
        vmovsd  (%r13,%rbp,8), %xmm2
        vmovddup %xmm2, %xmm2
        vinsertf128 $1, %xmm2, %ymm2, %ymm2

        xorl    %eax, %eax
        testq   %r9, %r9
        je      .Lphase2_update_tail

.Lphase2_update_vector:
        vmovupd (%r15,%rax,8), %ymm4    /* C[j][l..l+3] */
        vmovupd (%r14,%rax,8), %ymm5    /* D[i][l..l+3] */
        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm5, %ymm4, %ymm4
        vmovupd %ymm4, (%r14,%rax,8)
        addq    $4, %rax
        cmpq    %r9, %rax
        jb      .Lphase2_update_vector

.Lphase2_update_tail:
        cmpq    %rcx, %rax
        jae     .Lphase2_j_done

.Lphase2_update_scalar:
        vmovsd  (%r15,%rax,8), %xmm4
        vmulsd  %xmm2, %xmm4, %xmm4
        vaddsd  (%r14,%rax,8), %xmm4, %xmm4
        vmovsd  %xmm4, (%r14,%rax,8)
        incq    %rax
        cmpq    %rcx, %rax
        jb      .Lphase2_update_scalar

.Lphase2_j_done:
        incq    %rbp
        leaq    (%r15,%rcx,8), %r15     /* Next row of C. */
        cmpq    %rsi, %rbp
        jb      .Lphase2_j

        incq    %rbx
        leaq    (%r13,%rsi,8), %r13     /* Next row of tmp. */
        leaq    (%r14,%rcx,8), %r14     /* Next row of D. */
        cmpq    %rdi, %rbx
        jb      .Lphase2_row

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        vzeroupper
        ret

        .size   mm2, .-mm2
        .section .note.GNU-stack,"",@progbits
