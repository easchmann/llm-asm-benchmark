    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to callee-saved registers
    movq    %rdi, %rbx          # n
    movq    %rsi, %r12          # A
    movq    %rdx, %r13          # B
    movq    %rcx, %r14          # tmp
    movq    %r8,  %rbp          # x
    movq    %r9,  %r15          # y

    # Keep alpha and beta in xmm8, xmm9 (safe, within AVX range)
    vmovapd %xmm0, %xmm8
    vmovapd %xmm1, %xmm9

    # Compute row byte stride = n * 8 and keep original n for loop bound
    movq    %rbx, %rax          # save original n
    shlq    $3, %rbx            # %rbx = n * 8 (bytes per row)

    # Outer loop counter i = 0
    xorl    %r10d, %r10d

    # If n == 0, skip (not expected, but safe)
    testq   %rax, %rax
    jz      .Ldone

.Louter_loop:
    # Inner loop byte offset j = 0
    xorl    %r11d, %r11d

    # Zero accumulators: sumA in ymm2, sumB in ymm3
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    # Limit for main loop: n*8 - 32 (only if n >= 4)
    movq    %rbx, %rcx
    subq    $32, %rcx
    cmpq    %rcx, %r11
    jg      .Linner_tail

.Linner_main:
    # Load 4 doubles from A, B, x
    vmovupd (%r12,%r11), %ymm4
    vmovupd (%r13,%r11), %ymm5
    vmovupd (%rbp,%r11), %ymm6

    # FMA accumulate
    vfmadd231pd %ymm4, %ymm6, %ymm2   # sumA += A * x
    vfmadd231pd %ymm5, %ymm6, %ymm3   # sumB += B * x

    addq    $32, %r11
    cmpq    %rcx, %r11
    jle     .Linner_main

.Linner_tail:
    # Scalar tail loop: while j < n*8
    # Use xmm10, xmm11 for scalar accumulators
    vxorpd  %xmm10, %xmm10, %xmm10
    vxorpd  %xmm11, %xmm11, %xmm11

.Ltail_loop:
    cmpq    %rbx, %r11
    jge     .Ltail_done

    movsd   (%r12,%r11), %xmm4
    movsd   (%r13,%r11), %xmm5
    movsd   (%rbp,%r11), %xmm6

    vfmaddsd %xmm4, %xmm6, %xmm10, %xmm10
    vfmaddsd %xmm5, %xmm6, %xmm11, %xmm11

    addq    $8, %r11
    jmp     .Ltail_loop

.Ltail_done:
    # Horizontal sum of ymm2 (sumA)
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm2, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm10, %xmm10   # total_A

    # Horizontal sum of ymm3 (sumB)
    vextractf128 $1, %ymm3, %xmm5
    vaddpd  %xmm3, %xmm5, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm11, %xmm11   # total_B

    # tmp[i] = total_A
    vmovsd  %xmm10, (%r14)

    # y[i] = alpha * total_A + beta * total_B
    vmulsd  %xmm8, %xmm10, %xmm2
    vmulsd  %xmm9, %xmm11, %xmm3
    vaddsd  %xmm2, %xmm3, %xmm0
    vmovsd  %xmm0, (%r15)

    # Advance row pointers and tmp/y
    addq    %rbx, %r12
    addq    %rbx, %r13
    addq    $8, %r14
    addq    $8, %r15

    incq    %r10
    cmpq    %rax, %r10
    jl      .Louter_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size gesummv, .-gesummv
