.section .text
.globl gesummv
gesummv:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Copy alpha and beta to caller-saved XMM registers
    vmovsd  %xmm0, %xmm6          # xmm6 = alpha
    vmovsd  %xmm1, %xmm7          # xmm7 = beta

    # Copy n to R10 and compute vector_count and remainder
    movq    %rdi, %r10            # r10 = n
    movq    %r10, %rax
    shrq    $2, %rax              # rax = n / 4
    movq    %rax, %r12            # r12 = vector_count
    movq    %r10, %rax
    andq    $3, %rax              # rax = n % 4
    movq    %rax, %r13            # r13 = remainder

    xorl    %r11d, %r11d          # r11 = i = 0

.Louter_loop:
    cmpq    %r10, %r11
    jge     .Ldone_outer

    # Set x pointer to base
    movq    %r8, %rax             # rax = x_ptr

    # Initialize sumA (ymm0) and sumB (ymm1) to zero
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1

    # ----- Vector loop: process 4 elements at a time -----
    movq    %r12, %r14            # r14 = vector_count
    testq   %r14, %r14
    jz      .Lskip_vector

.Lvector_loop:
    # Load A[i][j..j+3], B[i][j..j+3], x[j..j+3]
    vmovupd (%rsi), %ymm2         # ymm2 = A[i][j..j+3]
    vmovupd (%rdx), %ymm3         # ymm3 = B[i][j..j+3]
    vmovupd (%rax), %ymm4         # ymm4 = x[j..j+3]

    # sumA += A * x
    vmulpd  %ymm2, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0

    # sumB += B * x
    vmulpd  %ymm3, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1

    # Advance pointers by 32 bytes (4 doubles)
    addq    $32, %rsi
    addq    $32, %rdx
    addq    $32, %rax

    decq    %r14
    jnz     .Lvector_loop

.Lskip_vector:

    # ----- Scalar tail: process remaining elements -----
    movq    %r13, %r14            # r14 = remainder
    testq   %r14, %r14
    jz      .Lskip_scalar

.Lscalar_loop:
    vmovsd  (%rsi), %xmm2         # xmm2 = A[i][j]
    vmovsd  (%rdx), %xmm3         # xmm3 = B[i][j]
    vmovsd  (%rax), %xmm4         # xmm4 = x[j]

    # sumA += A * x
    vmulsd  %xmm2, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0

    # sumB += B * x
    vmulsd  %xmm3, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1

    addq    $8, %rsi
    addq    $8, %rdx
    addq    $8, %rax

    decq    %r14
    jnz     .Lscalar_loop

.Lskip_scalar:

    # ----- Horizontal sum of ymm0 -> xmm0 (sumA) -----
    vperm2f128 $0x01, %ymm0, %ymm0, %ymm2
    vaddpd  %ymm0, %ymm2, %ymm0
    vextractf128 $0, %ymm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    # ----- Horizontal sum of ymm1 -> xmm1 (sumB) -----
    vperm2f128 $0x01, %ymm1, %ymm1, %ymm2
    vaddpd  %ymm1, %ymm2, %ymm1
    vextractf128 $0, %ymm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1

    # Store tmp[i] = sumA
    vmovsd  %xmm0, (%rcx)

    # Compute y[i] = alpha * sumA + beta * sumB
    vmovsd  %xmm6, %xmm2          # xmm2 = alpha
    vmulsd  %xmm0, %xmm2, %xmm2   # xmm2 = alpha * sumA
    vmovsd  %xmm7, %xmm3          # xmm3 = beta
    vmulsd  %xmm1, %xmm3, %xmm3   # xmm3 = beta * sumB
    vaddsd  %xmm2, %xmm3, %xmm2   # xmm2 = y[i]
    vmovsd  %xmm2, (%r9)          # store to y[i]

    # Advance tmp and y pointers
    addq    $8, %rcx
    addq    $8, %r9

    # Increment i and loop
    incq    %r11
    jmp     .Louter_loop

.Ldone_outer:
    # Clear upper parts of YMM registers (avoid transition penalty)
    vzeroupper

    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
