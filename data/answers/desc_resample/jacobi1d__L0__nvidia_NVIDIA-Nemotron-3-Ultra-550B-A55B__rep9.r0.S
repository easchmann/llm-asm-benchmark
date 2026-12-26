.section .rodata
.align 32
.LC_1_3:
    .double 0.33333333333333331   # 1.0/3.0

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load arguments (System V AMD64 ABI)
    movq    %rdi, %rbx        # rbx = tsteps
    movq    %rsi, %r12        # r12 = n
    movq    %rdx, %r13        # r13 = A
    movq    %rcx, %r14        # r14 = B

    # Broadcast 1/3.0 to ymm0
    vmovsd  .LC_1_3(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # Compute n-2
    movq    %r12, %r15
    subq    $2, %r15          # r15 = n-2

    # vec_count = (n-2)/4, rem = (n-2)%4
    movq    %r15, %rax
    xorq    %rdx, %rdx
    movq    $4, %rcx
    divq    %rcx              # rax = vec_count, rdx = rem
    movq    %rax, %r8         # r8 = vec_count
    movq    %rdx, %r9         # r9 = rem

.L_outer_loop:
    # ---------------------------------------------------------
    # First inner loop: B[i] = (A[i-1]+A[i]+A[i+1])/3  for i=1..n-2
    # ---------------------------------------------------------
    # Vector loop (4 doubles per iteration)
    movq    %r13, %r10        # src0 = A
    leaq    8(%r13), %r11     # src1 = A+8
    leaq    16(%r13), %rdi    # src2 = A+16
    leaq    8(%r14), %rsi     # dst  = B+8
    movq    %r8, %rcx         # rcx = vec_count

.L_vec_loop_A2B:
    vmovupd (%r10), %ymm1
    vmovupd (%r11), %ymm2
    vmovupd (%rdi), %ymm3
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    addq    $32, %r10
    addq    $32, %r11
    addq    $32, %rdi
    addq    $32, %rsi
    decq    %rcx
    jnz     .L_vec_loop_A2B

    # Scalar remainder loop
    testq   %r9, %r9
    jz      .L_done_A2B_rem
    movq    %r9, %rdx         # rdx = rem
.L_scalar_loop_A2B:
    vmovsd  (%r10), %xmm1
    vaddsd  (%r11), %xmm1, %xmm1
    vaddsd  (%rdi), %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi)
    addq    $8, %r10
    addq    $8, %r11
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rdx
    jnz     .L_scalar_loop_A2B
.L_done_A2B_rem:

    # ---------------------------------------------------------
    # Second inner loop: A[i] = (B[i-1]+B[i]+B[i+1])/3  for i=1..n-2
    # ---------------------------------------------------------
    movq    %r14, %r10        # src0 = B
    leaq    8(%r14), %r11     # src1 = B+8
    leaq    16(%r14), %rdi    # src2 = B+16
    leaq    8(%r13), %rsi     # dst  = A+8
    movq    %r8, %rcx         # rcx = vec_count

.L_vec_loop_B2A:
    vmovupd (%r10), %ymm1
    vmovupd (%r11), %ymm2
    vmovupd (%rdi), %ymm3
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    addq    $32, %r10
    addq    $32, %r11
    addq    $32, %rdi
    addq    $32, %rsi
    decq    %rcx
    jnz     .L_vec_loop_B2A

    testq   %r9, %r9
    jz      .L_done_B2A_rem
    movq    %r9, %rdx
.L_scalar_loop_B2A:
    vmovsd  (%r10), %xmm1
    vaddsd  (%r11), %xmm1, %xmm1
    vaddsd  (%rdi), %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi)
    addq    $8, %r10
    addq    $8, %r11
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rdx
    jnz     .L_scalar_loop_B2A
.L_done_B2A_rem:

    # Next time step
    decq    %rbx
    jnz     .L_outer_loop

    # Restore registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size jacobi1d, .-jacobi1d
