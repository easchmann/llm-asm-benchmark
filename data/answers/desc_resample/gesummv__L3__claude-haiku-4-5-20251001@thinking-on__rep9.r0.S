.globl gesummv
gesummv:
    # Arguments (System V AMD64 ABI):
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8 = x
    # r9 = y

    xor %rax, %rax              # i = 0

.loop_i:
    cmp %rdi, %rax
    jge .done

    # Initialize accumulators for dot products
    pxor %xmm2, %xmm2          # sum_A = 0 (for A[i,:] . x)
    pxor %xmm3, %xmm3          # sum_B = 0 (for B[i,:] . x)
    xor %r10, %r10             # j = 0

.inner_loop:
    cmp %rdi, %r10
    jge .done_inner

    # Compute byte offset: (i*n + j) * 8
    mov %rax, %r11
    imul %rdi, %r11            # r11 = i * n
    add %r10, %r11             # r11 = i*n + j
    shl $3, %r11               # r11 = (i*n + j) * 8

    # Load A[i*n + j] and B[i*n + j]
    movsd (%rsi, %r11), %xmm4  # A[i*n + j]
    movsd (%rdx, %r11), %xmm5  # B[i*n + j]

    # Load x[j]
    mov %r10, %r11
    shl $3, %r11               # r11 = j * 8
    movsd (%r8, %r11), %xmm6   # x[j]

    # Multiply and accumulate
    mulsd %xmm6, %xmm4
    addsd %xmm4, %xmm2         # sum_A += A[i,j] * x[j]

    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm3         # sum_B += B[i,j] * x[j]

    inc %r10
    jmp .inner_loop

.done_inner:
    # Compute i * 8 for array indexing
    mov %rax, %r10
    shl $3, %r10

    # tmp[i] = alpha * sum_A
    movsd %xmm2, %xmm4
    mulsd %xmm0, %xmm4
    movsd %xmm4, (%rcx, %r10)

    # y[i] = beta * sum_B + tmp[i]
    mulsd %xmm1, %xmm3
    addsd %xmm4, %xmm3
    movsd %xmm3, (%r9, %r10)

    inc %rax
    jmp .loop_i

.done:
    ret
