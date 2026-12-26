    .text
    .globl jacobi1d
jacobi1d:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to callee-saved registers
    movq    %rdi, %r12      # r12 = tsteps
    movq    %rsi, %r13      # r13 = n
    movq    %rdx, %r14      # r14 = A
    movq    %rcx, %r15      # r15 = B

    # cnt = n - 2
    movq    %r13, %rax
    subq    $2, %rax
    movq    %rax, %rbx      # rbx = cnt

    # vector_count = cnt / 4, remainder = cnt % 4
    movq    %rbx, %r10
    shrq    $2, %r10        # r10 = cnt / 4
    movq    %rbx, %r11
    andq    $3, %r11        # r11 = cnt % 4

    # Load constants
    .section .rodata
    .align 32
.L_1_3:
    .double 0.33333333333333333333
    .double 0.33333333333333333333
    .double 0.33333333333333333333
    .double 0.33333333333333333333
    .text
    vmovupd .L_1_3(%rip), %ymm4   # ymm4 = {1/3,1/3,1/3,1/3}
    vmovsd  .L_1_3(%rip), %xmm5   # xmm5 = 1/3 (scalar)

    # Outer loop over tsteps
    testq   %r12, %r12
    jz      .L_done
.L_outer_loop:

    # First inner loop: B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    movq    %r14, %r8       # r8 = &A[0] (used for A[i-1])
    leaq    8(%r15), %r9    # r9 = &B[1] (store destination)
    movq    %r10, %rcx      # vector_count
    testq   %rcx, %rcx
    jz      .L_first_tail
.L_first_vec_loop:
    vmovupd (%r8), %ymm0     # A[i-1 .. i+2]
    vmovupd 8(%r8), %ymm1    # A[i   .. i+3]
    vmovupd 16(%r8), %ymm2   # A[i+1 .. i+4]
    vaddpd  %ymm0, %ymm1, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm0
    vmulpd  %ymm0, %ymm4, %ymm0
    vmovupd %ymm0, (%r9)     # B[i .. i+3] = result
    addq    $32, %r8
    addq    $32, %r9
    decq    %rcx
    jnz     .L_first_vec_loop
.L_first_tail:
    movq    %r11, %rcx
    testq   %rcx, %rcx
    jz      .L_first_done
.L_first_tail_loop:
    vmovsd  (%r8), %xmm0     # A[i-1]
    vmovsd  8(%r8), %xmm1    # A[i]
    vmovsd  16(%r8), %xmm2   # A[i+1]
    vaddsd  %xmm0, %xmm1, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9)     # B[i] = result
    addq    $8, %r8
    addq    $8, %r9
    decq    %rcx
    jnz     .L_first_tail_loop
.L_first_done:

    # Second inner loop: A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    movq    %r15, %r8       # r8 = &B[0] (used for B[i-1])
    leaq    8(%r14), %r9    # r9 = &A[1] (store destination)
    movq    %r10, %rcx      # vector_count
    testq   %rcx, %rcx
    jz      .L_second_tail
.L_second_vec_loop:
    vmovupd (%r8), %ymm0     # B[i-1 .. i+2]
    vmovupd 8(%r8), %ymm1    # B[i   .. i+3]
    vmovupd 16(%r8), %ymm2   # B[i+1 .. i+4]
    vaddpd  %ymm0, %ymm1, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm0
    vmulpd  %ymm0, %ymm4, %ymm0
    vmovupd %ymm0, (%r9)     # A[i .. i+3] = result
    addq    $32, %r8
    addq    $32, %r9
    decq    %rcx
    jnz     .L_second_vec_loop
.L_second_tail:
    movq    %r11, %rcx
    testq   %rcx, %rcx
    jz      .L_second_done
.L_second_tail_loop:
    vmovsd  (%r8), %xmm0     # B[i-1]
    vmovsd  8(%r8), %xmm1    # B[i]
    vmovsd  16(%r8), %xmm2   # B[i+1]
    vaddsd  %xmm0, %xmm1, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9)     # A[i] = result
    addq    $8, %r8
    addq    $8, %r9
    decq    %rcx
    jnz     .L_second_tail_loop
.L_second_done:

    # Decrement tsteps and loop
    decq    %r12
    jnz     .L_outer_loop

.L_done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .section .rodata
    .align 32
.L_1_3:
    .double 0.33333333333333333333
    .double 0.33333333333333333333
    .double 0.33333333333333333333
    .double 0.33333333333333333333
