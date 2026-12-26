    .text
    .globl trmv
    .type trmv, @function

trmv:
    # Arguments:
    #   rdi = n
    #   rsi = L (row-major, lower triangular)
    #   rdx = x
    #   rcx = y

    # We'll iterate over rows i = 0..n-1
    # For each row i, compute sum_{j=0..i} L[i*n + j] * x[j]
    # and store result to y[i].

    # Save callee-saved registers
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # r8 = n
    mov %rdi, %r8

    # Check for small n to possibly vectorize differently
    cmp $4, %r8
    jl .Lsmall_n

    # Large n path: vectorized using SSE2/AVX2 if available
    # We'll do scalar for simplicity but could be optimized.
    # For clarity and correctness, we'll implement scalar double loop.

.Llarge_n:
    # r9 = row index i
    xor %r9d, %r9d           # i = 0

.Lrow_loop:
    # Compute y[i] = sum_{j=0..i} L[i*n + j] * x[j]
    # Addressing: L + (i*n + j)*8
    # We'll use a running sum in xmm0
    xorps %xmm0, %xmm0       # sum = 0.0

    # r10 = column index j
    xor %r10d, %r10d         # j = 0

    # Load base pointers for current row
    mov %rsi, %rax           # rax = L
    mov %rdx, %rbx           # rbx = x

.Lcol_loop:
    # L[i*n + j] at (%rsi + (i*n + j)*8)
    # i*n = r9 * r8
    mov %r9, %r11
    imul %r8, %r11           # r11 = i*n
    add %r10, %r11           # r11 = i*n + j
    lea (%rsi,%r11,8), %r12  # r12 = &L[i*n + j]

    # x[j] at (%rdx + j*8)
    lea (%rdx,%r10,8), %r13  # r13 = &x[j]

    movsd (%r12), %xmm1      # load L[i,j]
    movsd (%r13), %xmm2      # load x[j]
    mulsd %xmm2, %xmm1       # L[i,j] * x[j]
    addsd %xmm1, %xmm0       # sum += product

    inc %r10                 # j++
    cmp %r9, %r10            # j <= i?
    jle .Lcol_loop

    # Store result to y[i]
    movsd %xmm0, (%rcx,%r9,8)

    inc %r9                  # i++
    cmp %r8, %r9             # i < n?
    jl .Lrow_loop

    jmp .Ldone

.Lsmall_n:
    # For n < 4, scalar loop is fine
    # Same logic as above but without loop bounds checks
    xor %r9d, %r9d           # i = 0

.Lsmall_row_loop:
    xorps %xmm0, %xmm0
    xor %r10d, %r10d         # j = 0

.Lsmall_col_loop:
    mov %r9, %r11
    imul %r8, %r11
    add %r10, %r11
    lea (%rsi,%r11,8), %r12
    lea (%rdx,%r10,8), %r13

    movsd (%r12), %xmm1
    movsd (%r13), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    inc %r10
    cmp %r9, %r10
    jle .Lsmall_col_loop

    movsd %xmm0, (%rcx,%r9,8)

    inc %r9
    cmp %r8, %r9
    jl .Lsmall_row_loop

.Ldone:
    # Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size trmv, .-trmv
