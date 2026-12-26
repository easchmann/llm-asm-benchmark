.text
.globl mm2
.type mm2, @function
mm2:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    56(%rsp), %r10       /* B */
    movq    64(%rsp), %r11       /* C */
    movq    72(%rsp), %r12       /* D */

    /* Phase 1: tmp = alpha * A * B. */
    xorl    %ebx, %ebx           /* i */
    movq    %r8, %r13            /* current tmp row */
    movq    %r9, %r14            /* current A row */
    movq    %rsi, %r9
    andq    $-4, %r9             /* nj rounded down to a multiple of 4 */

.Lp1_i_loop:
    cmpq    %rdi, %rbx
    jge     .Lphase2_init

    /* Clear the current tmp row. */
    vxorpd  %ymm4, %ymm4, %ymm4
    xorl    %eax, %eax           /* j */

.Lp1_zero_vector:
    cmpq    %r9, %rax
    jge     .Lp1_zero_scalar
    vmovups %ymm4, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lp1_zero_vector

.Lp1_zero_scalar:
    cmpq    %rsi, %rax
    jge     .Lp1_k_init
    vmovsd  %xmm4, (%r13,%rax,8)
    incq    %rax
    jmp     .Lp1_zero_scalar

.Lp1_k_init:
    xorl    %ebp, %ebp           /* k */
    movq    %r10, %r15           /* current B row */

.Lp1_k_loop:
    cmpq    %rdx, %rbp
    jge     .Lp1_next_i

    vmovsd  (%r14,%rbp,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2  /* alpha * A[i][k] */
    vbroadcastsd %xmm2, %ymm2
    xorl    %eax, %eax           /* j */

.Lp1_row_vector:
    cmpq    %r9, %rax
    jge     .Lp1_row_scalar
    vmovupd (%r15,%rax,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vmovupd (%r13,%rax,8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lp1_row_vector

.Lp1_row_scalar:
    cmpq    %rsi, %rax
    jge     .Lp1_next_k
    vmovsd  (%r15,%rax,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vmovsd  (%r13,%rax,8), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%r13,%rax,8)
    incq    %rax
    jmp     .Lp1_row_scalar

.Lp1_next_k:
    incq    %rbp
    leaq    (%r15,%rsi,8), %r15
    jmp     .Lp1_k_loop

.Lp1_next_i:
    incq    %rbx
    leaq    (%r13,%rsi,8), %r13
    leaq    (%r14,%rdx,8), %r14
    jmp     .Lp1_i_loop

    /* Phase 2: D = beta * D + tmp * C. */
.Lphase2_init:
    vbroadcastsd %xmm1, %ymm3
    xorl    %ebx, %ebx           /* i */
    movq    %r8, %r13            /* current tmp row */
    movq    %r12, %r14           /* current D row */
    movq    %rcx, %r9
    andq    $-4, %r9             /* nl rounded down to a multiple of 4 */

.Lp2_i_loop:
    cmpq    %rdi, %rbx
    jge     .Ldone

    /* Scale the current D row by beta. */
    xorl    %eax, %eax           /* l */

.Lp2_scale_vector:
    cmpq    %r9, %rax
    jge     .Lp2_scale_scalar
    vmovupd (%r14,%rax,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq    $4, %rax
    jmp     .Lp2_scale_vector

.Lp2_scale_scalar:
    cmpq    %rcx, %rax
    jge     .Lp2_j_init
    vmovsd  (%r14,%rax,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%rax,8)
    incq    %rax
    jmp     .Lp2_scale_scalar

.Lp2_j_init:
    xorl    %ebp, %ebp           /* j */
    movq    %r11, %r15           /* current C row */

.Lp2_j_loop:
    cmpq    %rsi, %rbp
    jge     .Lp2_next_i

    vbroadcastsd (%r13,%rbp,8), %ymm2
    xorl    %eax, %eax           /* l */

.Lp2_row_vector:
    cmpq    %r9, %rax
    jge     .Lp2_row_scalar
    vmovupd (%r15,%rax,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vmovupd (%r14,%rax,8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r14,%rax,8)
    addq    $4, %rax
    jmp     .Lp2_row_vector

.Lp2_row_scalar:
    cmpq    %rcx, %rax
    jge     .Lp2_next_j
    vmovsd  (%r15,%rax,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vmovsd  (%r14,%rax,8), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%r14,%rax,8)
    incq    %rax
    jmp     .Lp2_row_scalar

.Lp2_next_j:
    incq    %rbp
    leaq    (%r15,%rcx,8), %r15
    jmp     .Lp2_j_loop

.Lp2_next_i:
    incq    %rbx
    leaq    (%r13,%rsi,8), %r13
    leaq    (%r14,%rcx,8), %r14
    jmp     .Lp2_i_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
.size mm2, .-mm2

.section .note.GNU-stack,"",@progbits
