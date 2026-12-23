    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    # Arguments (System V AMD64):
    # %rdi = n
    # %rsi = alpha (XMM0)
    # %rdx = beta  (XMM1)
    # %rcx = A
    # %r8  = B
    # %r9  = tmp
    # [rsp+40] = x
    # [rsp+48] = y

    push %rbp
    mov  %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Load scalar arguments
    mov  %rdi, %r14          # n
    movsd (%rsi), %xmm5      # alpha
    movsd (%rdx), %xmm6      # beta
    mov  %rcx, %r12          # A
    mov  %r8,  %r13          # B
    mov  %r9,  %r15          # tmp

    # Load x and y pointers from stack
    mov  0x28(%rbp), %rbx    # x
    mov  0x30(%rbp), %r10    # y (use r10, need to declare)

    # n is at least 1.
    # We will iterate i from 0 to n-1.
    # For each row i:
    #   tmp[i] = sum_{j=0}^{n-1} A[i*n + j] * x[j]
    #   y[i]   = alpha * tmp[i] + beta * sum_{j=0}^{n-1} B[i*n + j] * x[j]
    # Actually, the problem says: multiply A by x, scale by alpha; multiply B by x, scale by beta; sum.
    # So y[i] = alpha * (A*x)[i] + beta * (B*x)[i]

    # We can compute both dot products for each row in the same inner loop, or do two separate passes.
    # To use tmp as scratch, we can store A*x results in tmp, then combine.
    # But actually we can just compute both accumulators in the inner loop.

    # Let's use a simple approach:
    # For each i:
    #   acc_a = 0, acc_b = 0
    #   for j in 0..n-1:
    #     acc_a += A[i*n+j] * x[j]
    #     acc_b += B[i*n+j] * x[j]
    #   y[i] = alpha * acc_a + beta * acc_b

    # But the problem mentions tmp may be used. Let's use it to store partial results if helpful, but it's optional.
    # Let's just use registers for accumulation.

    # Set up outer loop counter
    mov  $0, %rcx             # i = 0

    # Pre-compute A[i] and B[i] row pointers
    # We'll update them each iteration

.outer_loop:
    # Check if i < n
    cmp  %r14, %rcx
    jge  .done

    # Initialize accumulators
    xorpd %xmm0, %xmm0       # acc_a = 0
    xorpd %xmm1, %xmm1       # acc_b = 0

    # Set up inner loop
    mov  $0, %rdi             # j = 0
    # Row offset for A: i * n
    mov  %r14, %rax
    mul  %rcx                  # rax = i * n
    mov  %rax, %r8            # offset in elements
    # But we need to multiply by 8 for bytes. Let's keep in elements and shift.
    # Actually, let's compute base pointers:
    # A_row = A + i*n
    # B_row = B + i*n

    # Compute byte offset
    shl  $3, %r8              # offset * 8 for bytes

    lea  (%r12, %r8), %r8     # A_row pointer
    lea  (%r13, %r8), %r9     # B_row pointer

    # Inner loop: j from 0 to n-1
    # We'll use %rdi as j counter
    # A[i*n + j] = A_row[j]
    # B[i*n + j] = B_row[j]
    # x[j]

.inner_loop:
    cmp  %r14, %rdi
    jge  .inner_done

    # Load A[i*n+j], B[i*n+j], x[j]
    # Address: A_row + j*8
    mov  %rdi, %rax
    shl  $3, %rax
    lea  (%r8, %rax), %rax    # &A[i*n+j]
    lea  (%r9, %rax), %r10    # &B[i*n+j]
    lea  (%rbx, %rax), %r11   # &x[j]

    movsd (%rax), %xmm2       # A[i*n+j]
    movsd (%r10), %xmm3       # B[i*n+j]
    movsd (%r11), %xmm4       # x[j]

    mulsd %xmm4, %xmm2        # A[i*n+j] * x[j]
    mulsd %xmm4, %xmm3        # B[i*n+j] * x[j]

    addsd %xmm2, %xmm0        # acc_a += ...
    addsd %xmm3, %xmm1        # acc_b += ...

    inc  %rdi
    jmp  .inner_loop

.inner_done:
    # y[i] = alpha * acc_a + beta * acc_b
    mulsd %xmm5, %xmm0        # alpha * acc_a
    mulsd %xmm6, %xmm1        # beta * acc_b
    addsd %xmm1, %xmm0        # sum

    # Store to y[i]
    mov  %rcx, %rax
    shl  $3, %rax
    lea  (%r10, %rax), %r10   # &y[i]
    movsd %xmm0, (%r10)

    inc  %rcx
    jmp  .outer_loop

.done:
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret
    .size gesummv, .-gesummv
