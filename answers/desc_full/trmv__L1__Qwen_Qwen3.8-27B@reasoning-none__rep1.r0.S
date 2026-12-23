	.text
	.globl trmv
	.type trmv, @function

trmv:
    # void trmv(long n, const double *L, const double *x, double *y)
    # rdi = n
    # rsi = L
    # rdx = x
    # rcx = y

    mov     rax, rdi          # rax = n
    test    rax, rax
    jle     .Ldone

    # Loop: for i = 0 to n-1
    #   y[i] = sum_{j=0}^{i} L[i][j] * x[j]

    # We'll use a simple loop.
    # For each row i:
    #   offset into L = i * n * 8
    #   L[i][j] is at L + i*n*8 + j*8
    #   x[j] is at x + j*8
    #   y[i] is at y + i*8

    # Use scalar approach for simplicity and correctness.
    # r8 = current row index i
    # r9 = pointer to L row start

    xor     r8, r8            # i = 0

.Lrow_loop:
    # Compute L_row = L + i * n * 8
    mov     r9, rsi           # r9 = L
    imul    r9, rdi           # r9 = i * n
    shl     r9, 3             # r9 = i * n * 8
    add     r9, rsi           # r9 = L + i*n*8

    # x pointer
    mov     r10, rdx          # r10 = x

    # y pointer for this row
    mov     r11, rcx          # r11 = y
    imul    r12, r8, 8        # r12 = i * 8
    add     r11, r12          # r11 = y + i*8

    # Sum = 0
    xorps   xmm0, xmm0

    # Inner loop: j = 0 to i
    xor     r13, r13          # j = 0

.Linner_loop:
    # Load L[i][j] = [r9 + j*8]
    mov     r14, r13
    shl     r14, 3            # r14 = j * 8
    movsd   xmm1, [r9 + r14]  # xmm1 = L[i][j]

    # Load x[j] = [r10 + j*8]
    movsd   xmm2, [r10 + r14] # xmm2 = x[j]

    # Multiply
    mulsd   xmm1, xmm2        # xmm1 = L[i][j] * x[j]

    # Add to sum
    addsd   xmm0, xmm1        # sum += L[i][j] * x[j]

    inc     r13
    cmp     r13, r8
    jle     .Linner_loop

    # Store sum to y[i]
    movsd   [r11], xmm0

    inc     r8
    cmp     r8, rdi
    jl      .Lrow_loop

.Ldone:
    ret

	.size trmv, .-trmv
