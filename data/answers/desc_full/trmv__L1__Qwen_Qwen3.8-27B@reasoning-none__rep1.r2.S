	.text
	.globl trmv
	.type trmv, @function

trmv:
    # void trmv(long n, const double *L, const double *x, double *y)
    # System V: rdi = n, rsi = L, rdx = x, rcx = y

    test    rdi, rdi
    jle     .Ldone

    xor     r8, r8            # i = 0

.Lrow_loop:
    # r8 = i
    # Compute row pointer: L + i * n * 8
    mov     r9, rdi
    imul    r9, r8            # r9 = n * i
    shl     r9, 3             # r9 = n * i * 8
    lea     r9, [rsi + r9]    # r9 = L + i*n*8

    # r10 = x
    mov     r10, rdx

    # r11 = y + i*8
    lea     r11, [rcx + r8*8]

    # sum = 0
    xorps   xmm0, xmm0

    # j = 0
    xor     r12, r12

.Linner_loop:
    # r12 = j
    # L[i][j] = [r9 + j*8]
    # x[j] = [r10 + j*8]
    lea     r13, [r9 + r12*8]
    movsd   xmm1, [r13]       # xmm1 = L[i][j]
    lea     r13, [r10 + r12*8]
    movsd   xmm2, [r13]       # xmm2 = x[j]
    mulsd   xmm1, xmm2        # xmm1 = L[i][j] * x[j]
    addsd   xmm0, xmm1        # sum += product

    inc     r12
    cmp     r12, r8
    jle     .Linner_loop

    movsd   [r11], xmm0       # y[i] = sum

    inc     r8
    cmp     r8, rdi
    jl      .Lrow_loop

.Ldone:
    ret

	.size trmv, .-trmv
