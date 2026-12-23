.globl gesummv
.type gesummv, @function

gesummv:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments:
    # rdi = n, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
    # xmm0 = alpha, xmm1 = beta

    movq %rdi, %r12          # r12 = n
    movq %rcx, %r13          # r13 = tmp pointer (preserve)
    movq %r9, %r14           # r14 = y pointer (preserve)
    movq %rdi, %r15          # r15 = n (for copy loop)

    # Save alpha and beta in xmm8, xmm9 (callee-saved? Actually xmm8-15 are callee-saved)
    vmovapd %xmm0, %xmm8
    vmovapd %xmm1, %xmm9

    # Compute vector bound: rbx = n - (n % 4)
    movq %r12, %rbx
    andq $3, %rbx
    subq %rbx, %r12          # r12 = n - (n % 4) = vector bound
    movq %r12, %rbx          # rbx = vector bound

    # Outer loop over i = 0..n-1
    xorl %r12d, %r12d        # i = 0 (use r12d for 32-bit, but need full for address calc)
    movq $0, %r12

.L_row_loop:
    # Check if i >= n
    cmpq %r15, %r12
    jge .L_done

    # Compute row offset = i * n * 8
    movq %r12, %r10
    imulq %r15, %r10
    shlq $3, %r10            # r10 = i*n*8

    # A_row = A + offset
    movq %rsi, %r9
    addq %r10, %r9           # r9 = A_row
    # B_row = B + offset
    movq %rdx, %r11
    addq %r10, %r11          # r11 = B_row

    # Initialize accumulators
    vxorpd %xmm4, %xmm4, %xmm4   # sum for A
    vxorpd %xmm5, %xmm5, %xmm5   # sum for B

    # Vector loop
    xorl %r10d, %r10d        # j = 0
    cmpq $0, %rbx
    je .L_remainder

.L_vector_loop:
    # Load 4 doubles from A, B, x
    vmovupd (%r9,%r10,8), %ymm6
    vmovupd (%r11,%r10,8), %ymm7
    vmovupd (%r8,%r10,8), %ymm8

    # A part: alpha * A * x
    vmulpd %ymm8, %ymm6, %ymm6
    vbroadcastsd %xmm8, %ymm9
    vmulpd %ymm9, %ymm6, %ymm6
    vaddpd %ymm6, %ymm4, %ymm4

    # B part: beta * B * x
    vmulpd %ymm8, %ymm7, %ymm7
    vbroadcastsd %xmm9, %ymm9
    vmulpd %ymm9, %ymm7, %ymm7
    vaddpd %ymm7, %ymm5, %ymm5

    addq $4, %r10
    cmpq %rbx, %r10
    jl .L_vector_loop

    # Reduce ymm4 and ymm5 to scalar
    vextractf128 $1, %ymm4, %xmm6
    vaddpd %xmm6, %xmm4, %xmm4
    vextractf128 $1, %ymm5, %xmm7
    vaddpd %xmm7, %xmm5, %xmm5

    # Horizontal add for each 128-bit result
    vunpckhpd %xmm4, %xmm4, %xmm6
    vaddpd %xmm6, %xmm4, %xmm4
    vunpckhpd %xmm5, %xmm5, %xmm6
    vaddpd %xmm6, %xmm5, %xmm5

.L_remainder:
    # Scalar remainder: j from rbx to n-1
    movq %rbx, %r10          # j = vector bound
    cmpq %r15, %r10
    jge .L_store_tmp

.L_scalar_loop:
    movsd (%r9,%r10,8), %xmm6
    movsd (%r11,%r10,8), %xmm7
    movsd (%r8,%r10,8), %xmm8

    mulsd %xmm8, %xmm6
    mulsd %xmm8, %xmm6       # multiply by alpha
    addsd %xmm6, %xmm4

    mulsd %xmm8, %xmm7
    mulsd %xmm9, %xmm7       # multiply by beta
    addsd %xmm7, %xmm5

    incq %r10
    cmpq %r15, %r10
    jl .L_scalar_loop

.L_store_tmp:
    # Store tmp[i] = sumA + sumB
    addsd %xmm5, %xmm4
    movq %r13, %r10          # tmp pointer
    movq %r12, %r11
    imulq $8, %r11
    movsd %xmm4, (%r10,%r11)

    # Next row
    incq %r12
    jmp .L_row_loop

.L_done:
    # Copy tmp → y
    xorl %r12d, %r12d        # i = 0
.L_copy_loop:
    cmpq %r15, %r12
    jge .L_finish
    movq %r13, %r10          # tmp ptr
    movq %r12, %r11
    imulq $8, %r11
    movsd (%r10,%r11), %xmm0
    movq %r14, %r10          # y ptr
    movsd %xmm0, (%r10,%r11)
    incq %r12
    jmp .L_copy_loop

.L_finish:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
.size gesummv, .-gesummv
