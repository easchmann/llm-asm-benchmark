.section .rodata
.align 32
.LC_one_third:
    .quad 0x3FD5555555555555, 0x3FD5555555555555, 0x3FD5555555555555, 0x3FD5555555555555

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # Save callee-saved registers used for base pointers
    pushq   %r12
    pushq   %r13

    # r12 = A base, r13 = B base
    movq    %rdx, %r12
    movq    %rcx, %r13
    # r10 = tsteps counter
    movq    %rdi, %r10
    # r11 = interior count = n - 2
    movq    %rsi, %r11
    subq    $2, %r11

    # Load constant 1/3 into ymm0 (broadcast to all 4 lanes)
    vmovapd .LC_one_third(%rip), %ymm0

.L_tsteps_loop:
    # ---------------------------------------------------------
    # Step 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3   for i=1..n-2
    # ---------------------------------------------------------
    movq    %r11, %r8
    shrq    $2, %r8          # vector iterations = interior_count / 4
    movq    %r11, %r9
    andq    $3, %r9          # remainder = interior_count % 4

    # Source pointer (A) starts at A[1], destination (B) at B[1]
    leaq    8(%r12), %rax    # %rax = &A[1]
    leaq    8(%r13), %rcx    # %rcx = &B[1]

    testq   %r8, %r8
    jz      .L_B_scalar

.L_B_vector_loop:
    # Load three overlapping vectors: A[i-1..i+2], A[i..i+3], A[i+1..i+4]
    vmovupd -8(%rax), %ymm1
    vmovupd (%rax), %ymm2
    vmovupd 8(%rax), %ymm3
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1      # multiply by 1/3
    vmovupd %ymm1, (%rcx)            # store B[i..i+3]
    addq    $32, %rax                # advance by 4 doubles (32 bytes)
    addq    $32, %rcx
    decq    %r8
    jnz     .L_B_vector_loop

.L_B_scalar:
    testq   %r9, %r9
    jz      .L_step1_done

.L_B_scalar_loop:
    vmovsd  -8(%rax), %xmm1
    vmovsd  (%rax), %xmm2
    vmovsd  8(%rax), %xmm3
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1      # xmm0 low 64 bits hold 1/3
    vmovsd  %xmm1, (%rcx)
    addq    $8, %rax
    addq    $8, %rcx
    decq    %r9
    jnz     .L_B_scalar_loop

.L_step1_done:
    # ---------------------------------------------------------
    # Step 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3   for i=1..n-2
    # ---------------------------------------------------------
    movq    %r11, %r8
    shrq    $2, %r8
    movq    %r11, %r9
    andq    $3, %r9

    leaq    8(%r13), %rax    # %rax = &B[1] (source)
    leaq    8(%r12), %rcx    # %rcx = &A[1] (destination)

    testq   %r8, %r8
    jz      .L_A_scalar

.L_A_vector_loop:
    vmovupd -8(%rax), %ymm1
    vmovupd (%rax), %ymm2
    vmovupd 8(%rax), %ymm3
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rcx)
    addq    $32, %rax
    addq    $32, %rcx
    decq    %r8
    jnz     .L_A_vector_loop

.L_A_scalar:
    testq   %r9, %r9
    jz      .L_step2_done

.L_A_scalar_loop:
    vmovsd  -8(%rax), %xmm1
    vmovsd  (%rax), %xmm2
    vmovsd  8(%rax), %xmm3
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rcx)
    addq    $8, %rax
    addq    $8, %rcx
    decq    %r9
    jnz     .L_A_scalar_loop

.L_step2_done:
    decq    %r10
    jnz     .L_tsteps_loop

    # Restore callee-saved registers
    popq    %r13
    popq    %r12
    ret

.size jacobi1d, .-jacobi1d
