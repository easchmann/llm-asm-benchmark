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
    # %rdi = n (long)
    # %xmm0 = alpha (double)
    # %xmm1 = beta (double)
    # %rsi = A (const double*)
    # %rdx = B (const double*)
    # %rcx = tmp (double*)
    # %r8  = x (const double*)
    # %r9  = y (double*)

    movq %rdi, %rbx          # rbx = n
    movq %rsi, %r13          # r13 = rowA (current row of A)
    movq %rdx, %r14          # r14 = rowB (current row of B)
    xorq %r12, %r12          # r12 = i = 0
    leaq (%rbx,%rbx,8), %r11 # r11 = n * 8 (bytes per row)  [n + n*8 = n*9? Wait: n*8 is correct for bytes per row]
    # Actually: n * sizeof(double) = n * 8. So leaq (%rbx,%rbx,8) gives rbx + rbx*8 = 9*rbx. Wrong.
    # Correct: leaq (,%rbx,8), %r11  -> r11 = n * 8
    leaq (,%rbx,8), %r11     # r11 = n * 8 (bytes per row)

.outer_loop:
    cmpq %rbx, %r12
    jge .end_outer

    # Initialize vector accumulators to zero
    vxorpd %ymm2, %ymm2, %ymm2   # sumA (ymm2)
    vxorpd %ymm3, %ymm3, %ymm3   # sumB (ymm3)

    xorq %r15, %r15              # r15 = j = 0

.inner_loop:
    cmpq %rbx, %r15
    jge .end_inner

    # Check if we can process 4 elements (AVX 256-bit = 4 doubles)
    leaq 4(%r15), %rax
    cmpq %rbx, %rax
    jg .remainder_loop

    # Load 4 elements from x, A, B
    vmovupd (%r8,%r15,8), %ymm4          # x[j:j+4]
    vmovupd (%r13,%r15,8), %ymm5         # A[i*n + j]
    vmovupd (%r14,%r15,8), %ymm6         # B[i*n + j]

    # Multiply and accumulate: sumA += x * A, sumB += x * B
    vmulpd %ymm4, %ymm5, %ymm5           # ymm5 = x * A
    vmulpd %ymm4, %ymm6, %ymm6           # ymm6 = x * B
    vaddpd %ymm5, %ymm2, %ymm2           # sumA += x*A
    vaddpd %ymm6, %ymm3, %ymm3           # sumB += x*B

    addq $4, %r15
    jmp .inner_loop

.remainder_loop:
    cmpq %rbx, %r15
    jge .end_inner

    # Process one element (scalar)
    vmovsd (%r8,%r15,8), %xmm4           # x[j]
    vmovsd (%r13,%r15,8), %xmm5          # A[i*n + j]
    vmovsd (%r14,%r15,8), %xmm6          # B[i*n + j]

    vmulsd %xmm4, %xmm5, %xmm5           # x * A
    vmulsd %xmm4, %xmm6, %xmm6           # x * B
    vaddsd %xmm5, %xmm2, %xmm2           # sumA (low 64 bits of ymm2)
    vaddsd %xmm6, %xmm3, %xmm3           # sumB (low 64 bits of ymm3)

    incq %r15
    jmp .remainder_loop

.end_inner:
    # Horizontal sum of ymm2 (sumA) and ymm3 (sumB)
    # Sum high 128 bits into low 128 bits
    vextractf128 $1, %ymm2, %xmm4
    vaddpd %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2          # xmm2[0] = sumA

    vextractf128 $1, %ymm3, %xmm4
    vaddpd %xmm4, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3          # xmm3[0] = sumB

    # Store A*x into tmp[i] (optional, but allowed)
    vmovsd %xmm2, (%rcx,%r12,8)

    # Compute y[i] = alpha * sumA + beta * sumB
    vmulsd %xmm0, %xmm2, %xmm2           # alpha * sumA
    vmulsd %xmm1, %xmm3, %xmm3           # beta * sumB
    vaddsd %xmm3, %xmm2, %xmm2           # y_i

    # Store y[i]
    vmovsd %xmm2, (%r9,%r12,8)

    # Advance row pointers
    addq %r11, %r13
    addq %r11, %r14

    incq %r12
    jmp .outer_loop

.end_outer:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size gesummv, .-gesummv
