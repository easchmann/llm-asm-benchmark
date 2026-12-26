    .text
    .globl trmv
    .type trmv, @function

// void trmv(long n, const double *L, const double *x, double *y)
// rdi = n, rsi = L, rdx = x, rcx = y

trmv:
    pushq %rbp
    movq %rsp, %rbp

    // n in rdi, L in rsi, x in rdx, y in rcx
    // We'll keep n in r8, L row pointer in r9, and use memory operands

    movq %rdi, %r8          // r8 = n
    xorq %r9, %r9           // row index i = 0

.Lrow_loop:
    cmpq %r8, %r9           // if i >= n, done
    jge .Ldone

    // Compute offset for row i: i * n (in elements)
    movq %r9, %rax
    imulq %r8, %rax         // rax = i * n
    leaq (%rsi,%rax,8), %r10 // r10 = &L[i][0] (8 bytes per double)

    // Initialize y[i] = 0
    xorpd %xmm0, %xmm0

    // Column counter j = 0
    xorq %r11, %r11         // j = 0

.Lcol_loop:
    cmpq %r9, %r11          // while j <= i
    jg .Lstore

    // Load L[i][j] and x[j], multiply and add
    movsd (%r10,%r11,8), %xmm1   // L[i][j]
    movsd (%rdx,%r11,8), %xmm2   // x[j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %r11
    jmp .Lcol_loop

.Lstore:
    // Store result to y[i]
    movsd %xmm0, (%rcx,%r9,8)

    incq %r9
    jmp .Lrow_loop

.Ldone:
    popq %rbp
    ret

    .size trmv, .-trmv
