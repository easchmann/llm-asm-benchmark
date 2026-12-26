    .section .rodata
    .p2align 3
.LC_two:
    .double 2.0
.LC_eighth:
    .double 0.125

    .text
    .globl heat3d
    .type heat3d, @function
heat3d:
    testq   %rdi, %rdi
    jle     .Lreturn_early
    cmpq    $3, %rsi
    jl      .Lreturn_early

    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* r15 = time steps, r12 = n, rbx = source, rbp = destination. */
    movq    %rdi, %r15
    movq    %rsi, %r12
    movq    %rdx, %rbx
    movq    %rcx, %rbp

    /* r13 = 8*n (row stride), r14 = 8*n*n (plane stride). */
    leaq    0(, %rsi, 8), %r13
    movq    %r13, %rax
    imulq   %rsi, %rax
    movq    %rax, %r14

    vbroadcastsd .LC_two(%rip), %ymm14
    vbroadcastsd .LC_eighth(%rip), %ymm15

.Ltime_step:
    movl    $2, %r11d

.Lpass_start:
    /* Plane cursors initially designate i == 1. */
    leaq    (%rbx, %r14), %rsi
    leaq    (%rbp, %r14), %rdi
    movq    %r12, %rdx
    subq    $2, %rdx                /* i count = n-2 */

.Li_loop:
    /* Center pointers designate (i, 1, 1). */
    leaq    8(%rsi, %r13), %r8
    leaq    8(%rdi, %r13), %r9
    movq    %r12, %r10
    subq    $2, %r10                /* j count = n-2 */

.Lj_loop:
    movq    %r12, %rcx
    subq    $2, %rcx                /* k count = n-2 */

.Lk_vector_test:
    cmpq    $4, %rcx
    jb      .Lk_scalar_test

    /* ymm0 = C, ymm1 = 2.0*C. */
    vmovupd (%r8), %ymm0
    vmulpd  %ymm14, %ymm0, %ymm1

    /* ymm2 = 0.125 * ((A[i+1] - 2*C) + A[i-1]). */
    vmovupd (%r8, %r14), %ymm5
    vsubpd  %ymm1, %ymm5, %ymm2
    movq    %r8, %rax
    subq    %r14, %rax
    vmovupd (%rax), %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2

    /* ymm3 = the analogous j-direction term. */
    vmovupd (%r8, %r13), %ymm5
    vsubpd  %ymm1, %ymm5, %ymm3
    movq    %r8, %rax
    subq    %r13, %rax
    vmovupd (%rax), %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    vmulpd  %ymm15, %ymm3, %ymm3

    /* ymm4 = the analogous k-direction term. */
    vmovupd 8(%r8), %ymm5
    vsubpd  %ymm1, %ymm5, %ymm4
    vmovupd -8(%r8), %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmulpd  %ymm15, %ymm4, %ymm4

    /* Preserve the expression's left-to-right addition order. */
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%r9)

    addq    $32, %r8
    addq    $32, %r9
    subq    $4, %rcx
    jmp     .Lk_vector_test

.Lk_scalar_test:
    testq   %rcx, %rcx
    jz      .Lrow_done

.Lk_scalar_loop:
    /* Scalar form of exactly the same operation sequence. */
    vmovsd  (%r8), %xmm0
    vmulsd  %xmm14, %xmm0, %xmm1

    vmovsd  (%r8, %r14), %xmm5
    vsubsd  %xmm1, %xmm5, %xmm2
    movq    %r8, %rax
    subq    %r14, %rax
    vmovsd  (%rax), %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2

    vmovsd  (%r8, %r13), %xmm5
    vsubsd  %xmm1, %xmm5, %xmm3
    movq    %r8, %rax
    subq    %r13, %rax
    vmovsd  (%rax), %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3
    vmulsd  %xmm15, %xmm3, %xmm3

    vmovsd  8(%r8), %xmm5
    vsubsd  %xmm1, %xmm5, %xmm4
    vmovsd  -8(%r8), %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmulsd  %xmm15, %xmm4, %xmm4

    vaddsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm4, %xmm2, %xmm2
    vaddsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9)

    addq    $8, %r8
    addq    $8, %r9
    decq    %rcx
    jnz     .Lk_scalar_loop

.Lrow_done:
    /* 8*(n-2) bytes were consumed in k; add 16 to advance by 8*n. */
    addq    $16, %r8
    addq    $16, %r9
    decq    %r10
    jnz     .Lj_loop

    addq    %r14, %rsi
    addq    %r14, %rdi
    decq    %rdx
    jnz     .Li_loop

    /* Swap source and destination between the two passes. */
    movq    %rbx, %rax
    movq    %rbp, %rbx
    movq    %rax, %rbp
    decl    %r11d
    jnz     .Lpass_start

    decq    %r15
    jnz     .Ltime_step

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.Lreturn_early:
    ret

    .size heat3d, .-heat3d
    .section .note.GNU-stack,"",@progbits
