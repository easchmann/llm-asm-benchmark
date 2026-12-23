.text
.globl gesummv
.type gesummv, @function
gesummv:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = B
    # rcx = tmp (unused)
    # r8  = x
    # r9  = y

    push %r12                # save callee-saved register for limit
    push %r13                # save callee-saved register for diff (B-A)

    # Compute constant limit = n-4 for vector loop
    mov %rdi, %r12
    sub $4, %r12             # r12 = n-4 (if n<4, this wraps to large unsigned, but we guard with cmp)

    # Compute diff = B - A (byte offset)
    mov %rdx, %r13
    sub %rsi, %r13           # r13 = B - A

    xor %rax, %rax           # i = 0

.outer_loop:
    cmp %rax, %rdi
    jge .end

    # Compute base pointers for row i of A and B
    mov %rax, %r11
    imul %rdi, %r11          # r11 = i * n
    lea (%rsi,%r11,8), %r11  # r11 = baseA = A + i*n*8
    lea (%r11,%r13), %rcx    # rcx = baseB = baseA + (B-A)

    # Vector accumulators for dot products
    vxorpd %ymm2, %ymm2, %ymm2   # sumA
    vxorpd %ymm3, %ymm3, %ymm3   # sumB

    xor %r10, %r10         # j = 0

    # Check if vector loop is possible (n >= 4)
    cmp $4, %rdi
    jl .scalar_loop

.vector_loop:
    # Load 4 doubles from A, B, x
    vmovupd (%r11,%r10,8), %ymm4
    vmovupd (%rcx,%r10,8), %ymm5
    vmovupd (%r8,%r10,8),  %ymm6

    # Multiply and accumulate: sumA += x * A, sumB += x * B
    vmulpd %ymm6, %ymm4, %ymm4
    vmulpd %ymm6, %ymm5, %ymm5
    vaddpd %ymm4, %ymm2, %ymm2
    vaddpd %ymm5, %ymm3, %ymm3

    add $4, %r10
    cmp %r10, %r12
    jge .vector_loop       # unsigned: jump if r10 <= r12 (i.e., j <= n-4)

.scalar_loop:
    cmp %r10, %rdi
    jge .reduce_vector

    # Scalar multiply-add for remaining elements
    vmovsd (%r11,%r10,8), %xmm4
    vmovsd (%rcx,%r10,8), %xmm5
    vmovsd (%r8,%r10,8),  %xmm6

    vmulsd %xmm6, %xmm4, %xmm4
    vmulsd %xmm6, %xmm5, %xmm5

    # Accumulate into lower 64 bits of xmm2/xmm3
    vaddsd %xmm4, %xmm2, %xmm2
    vaddsd %xmm5, %xmm3, %xmm3

    inc %r10
    jmp .scalar_loop

.reduce_vector:
    # Horizontal sum of ymm2 (sumA) -> xmm2
    vextractf128 $1, %ymm2, %xmm4
    vaddpd %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2

    # Horizontal sum of ymm3 (sumB) -> xmm3
    vextractf128 $1, %ymm3, %xmm4
    vaddpd %xmm4, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3

    # Scale by alpha and beta
    vmulsd %xmm0, %xmm2, %xmm2   # alpha * sumA
    vmulsd %xmm1, %xmm3, %xmm3   # beta * sumB

    # y[i] = alpha*sumA + beta*sumB
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%r9,%rax,8)

    inc %rax
    jmp .outer_loop

.end:
    pop %r13
    pop %r12
    ret
