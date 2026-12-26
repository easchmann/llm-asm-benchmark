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

        /* Phase 1: tmp = alpha * A * B. */
        movq    %r8, %r13               /* current tmp row */
        movq    %r9, %r14               /* current A row */
        movq    %rsi, %r9
        andq    $-4, %r9                /* vector bound for nj */
        xorl    %ebx, %ebx              /* i = 0 */
        testq   %rdi, %rdi
        jle     .Lphase2_setup

.Lp1_row:
        /* Clear the current tmp row. */
        vxorpd  %ymm4, %ymm4, %ymm4
        xorl    %eax, %eax

.Lp1_zero_vector:
        cmpq    %r9, %rax
        jae     .Lp1_zero_scalar
        vmovupd %ymm4, (%r13,%rax,8)
        addq    $4, %rax
        jmp     .Lp1_zero_vector

.Lp1_zero_scalar:
        cmpq    %rsi, %rax
        jae     .Lp1_k_init
        vmovsd  %xmm4, (%r13,%rax,8)
        incq    %rax
        jmp     .Lp1_zero_scalar

.Lp1_k_init:
        xorl    %ebp, %ebp              /* k = 0 */
        movq    %r10, %r15              /* row k of B */
        testq   %rdx, %rdx
        jle     .Lp1_row_done

.Lp1_k_loop:
        /* xmm2 = alpha * A[i][k], then broadcast it. */
        vmulsd  (%r14,%rbp,8), %xmm0, %xmm2
        vbroadcastsd %xmm2, %ymm2
        xorl    %eax, %eax              /* j = 0 */

.Lp1_acc_vector:
        cmpq    %r9, %rax
        jae     .Lp1_acc_scalar
        vmovupd (%r13,%rax,8), %ymm4
        vmovupd (%r15,%rax,8), %ymm5
        vmulpd  %ymm5, %ymm2, %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4
        vmovupd %ymm4, (%r13,%rax,8)
        addq    $4, %rax
        jmp     .Lp1_acc_vector

.Lp1_acc_scalar:
        cmpq    %rsi, %rax
        jae     .Lp1_k_done
        vmovsd  (%r13,%rax,8), %xmm4
        vmulsd  (%r15,%rax,8), %xmm2, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, (%r13,%rax,8)
        incq    %rax
        jmp     .Lp1_acc_scalar

.Lp1_k_done:
        incq    %rbp
        leaq    (%r15,%rsi,8), %r15     /* next row of B */
        cmpq    %rdx, %rbp
        jb      .Lp1_k_loop

.Lp1_row_done:
        incq    %rbx
        leaq    (%r13,%rsi,8), %r13     /* next row of tmp */
        leaq    (%r14,%rdx,8), %r14     /* next row of A */
        cmpq    %rdi, %rbx
        jb      .Lp1_row

        /* Phase 2: D = beta * D + tmp * C. */
.Lphase2_setup:
        movq    %r8, %r13               /* current tmp row */
        movq    %r12, %r14              /* current D row */
        movq    %rcx, %r9
        andq    $-4, %r9                /* vector bound for nl */
        vbroadcastsd %xmm1, %ymm3       /* beta */
        xorl    %ebx, %ebx              /* i = 0 */
        testq   %rdi, %rdi
        jle     .Ldone

.Lp2_row:
        /* Scale the current D row by beta. */
        xorl    %eax, %eax

.Lp2_scale_vector:
        cmpq    %r9, %rax
        jae     .Lp2_scale_scalar
        vmovupd (%r14,%rax,8), %ymm4
        vmulpd  %ymm3, %ymm4, %ymm4
        vmovupd %ymm4, (%r14,%rax,8)
        addq    $4, %rax
        jmp     .Lp2_scale_vector

.Lp2_scale_scalar:
        cmpq    %rcx, %rax
        jae     .Lp2_j_init
        vmovsd  (%r14,%rax,8), %xmm4
        vmulsd  %xmm1, %xmm4, %xmm4
        vmovsd  %xmm4, (%r14,%rax,8)
        incq    %rax
        jmp     .Lp2_scale_scalar

.Lp2_j_init:
        xorl    %ebp, %ebp              /* j = 0 */
        movq    %r11, %r15              /* row j of C */
        testq   %rsi, %rsi
        jle     .Lp2_row_done

.Lp2_j_loop:
        vmovsd  (%r13,%rbp,8), %xmm2    /* tmp[i][j] */
        vbroadcastsd %xmm2, %ymm2
        xorl    %eax, %eax              /* column l = 0 */

.Lp2_acc_vector:
        cmpq    %r9, %rax
        jae     .Lp2_acc_scalar
        vmovupd (%r14,%rax,8), %ymm4
        vmovupd (%r15,%rax,8), %ymm5
        vmulpd  %ymm5, %ymm2, %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4
        vmovupd %ymm4, (%r14,%rax,8)
        addq    $4, %rax
        jmp     .Lp2_acc_vector

.Lp2_acc_scalar:
        cmpq    %rcx, %rax
        jae     .Lp2_j_done
        vmovsd  (%r14,%rax,8), %xmm4
        vmulsd  (%r15,%rax,8), %xmm2, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, (%r14,%rax,8)
        incq    %rax
        jmp     .Lp2_acc_scalar

.Lp2_j_done:
        incq    %rbp
        leaq    (%r15,%rcx,8), %r15     /* next row of C */
        cmpq    %rsi, %rbp
        jb      .Lp2_j_loop

.Lp2_row_done:
        incq    %rbx
        leaq    (%r13,%rsi,8), %r13     /* next row of tmp */
        leaq    (%r14,%rcx,8), %r14     /* next row of D */
        cmpq    %rdi, %rbx
        jb      .Lp2_row

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   mm2, .-mm2

        .section .note.GNU-stack,"",@progbits
