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

    # Keep alpha and beta in xmm8, xmm9 for later use
    vmovsd  %xmm0, %xmm8
    vmovsd  %xmm1, %xmm9

    # Compute row byte stride = n * 8
    shlq    $3, %rbx            # %rbx = n * 8 (bytes per row for matrix)
    # %rbx now holds row stride; we also keep n separately for outer loop counter
    movq    %rbx, %rax          # copy for later use (n*8)

    # Outer loop counter i = 0
    xorl    %r10d, %r10d        # i = 0

    # Check if n == 0 (shouldn't happen per spec, but safe)
    testq   %rbx, %rbx
    jz      .Ldone

.Louter_loop:
    # Set inner loop j = 0
    xorl    %r11d, %r11d        # j = 0 (byte offset within row)

    # Zero accumulators for this row
    vxorpd  %ymm2, %ymm2, %ymm2 # sumA = 0
    vxorpd  %ymm3, %ymm3, %ymm3 # sumB = 0

    # Determine if we have at least 4 elements (for AVX2 main loop)
    # %rbx holds n*8, so n = %rax / 8 (we saved n*8 in %rax)
    # For the main loop, we need j+4 <= n  => j+32 <= n*8
    # We'll use a simple loop: while (j+32 <= n*8) do 4 elements
    # Precompute limit for main loop: n*8 - 32
    movq    %rax, %rcx
    subq    $32, %rcx           # if j <= n*8-32, main loop can run

.Linner_main:
    cmpq    %rcx, %r11          # j <= n*8-32 ?
    jg      .Linner_tail

    # Load A[i][j] (4 doubles) = [%r12 + %r11]
    vmovupd (%r12,%r11), %ymm4
    # Load B[i][j] = [%r13 + %r11]
    vmovupd (%r13,%r11), %ymm5
    # Load x[j] = [%rbp + %r11]
    vmovupd (%rbp,%r11), %ymm6

    # FMA: sumA += A * x
    vfmadd231pd %ymm4, %ymm6, %ymm2
    # FMA: sumB += B * x
    vfmadd231pd %ymm5, %ymm6, %ymm3

    addq    $32, %r11           # j += 4*8 = 32 bytes
    jmp     .Linner_main

.Linner_tail:
    # Scalar tail loop while j < n*8
    # scalar accumulators in xmm10, xmm11
    vxorpd  %xmm10, %xmm10, %xmm10
    vxorpd  %xmm11, %xmm11, %xmm11

.Ltail_loop:
    cmpq    %rax, %r11          # j < n*8 ?
    jge     .Ltail_done

    # Load scalar values
    movsd   (%r12,%r11), %xmm4
    movsd   (%r13,%r11), %xmm5
    movsd   (%rbp,%r11), %xmm6

    # scalar accumulation
    vfmaddsd %xmm4, %xmm6, %xmm10, %xmm10
    vfmaddsd %xmm5, %xmm6, %xmm11, %xmm11

    addq    $8, %r11
    jmp     .Ltail_loop

.Ltail_done:
    # Horizontal sum of ymm2 (sumA)
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm2, %xmm4, %xmm4   # xmm4 = high[0]+low[0], high[1]+low[1]
    vhaddpd %xmm4, %xmm4, %xmm4   # xmm4[0] = sum of all 4
    vaddsd  %xmm4, %xmm10, %xmm10 # total_A = hsumA + scalarA

    # Horizontal sum of ymm3 (sumB)
    vextractf128 $1, %ymm3, %xmm5
    vaddpd  %xmm3, %xmm5, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm11, %xmm11 # total_B = hsumB + scalarB

    # y[i] = alpha * total_A + beta * total_B
    vmovsd  %xmm8, %xmm0         # alpha
    vmovsd  %xmm9, %xmm1         # beta
    vmulsd  %xmm0, %xmm10, %xmm2 # alpha * total_A
    vmulsd  %xmm1, %xmm11, %xmm3 # beta * total_B
    vaddsd  %xmm2, %xmm3, %xmm0  # result

    # tmp[i] = total_A
    vmovsd  %xmm10, (%r14)

    # y[i] = result
    vmovsd  %xmm0, (%r15)

    # Advance pointers: A += row_stride, B += row_stride, tmp++, y++
    addq    %rax, %r12           # A += n*8
    addq    %rax, %r13           # B += n*8
    addq    $8, %r14             # tmp++
    addq    $8, %r15             # y++

    # Increment i counter (we'll compute using original n, not byte stride)
    incq    %r10
    # Compare i with original n (we lost original n; recompute from %rax / 8)
    movq    %rax, %rdi
    shrq    $3, %rdi             # %rdi = n
    cmpq    %rdi, %r10
    jl      .Louter_loop

.Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size gesummv, .-gesummv
