        .text
        .globl  trmv
        .type   trmv, @function

// void trmv(long n, const double *L, const double *x, double *y)
// rdi = n, rsi = L, rdx = x, rcx = y

trmv:
        testq   %rdi, %rdi
        jle     .Ldone                  // if n <= 0, return

        xorl    %r8d, %r8d              // i = 0
.Lrow_loop:
        leaq    (%r8,%r8,8), %r9        // r9 = i * 8   (double size)
        leaq    (%rsi,%r9,8), %r10      // row_ptr = L + i*n (since later we multiply by n properly)
        // NOTE: we still need to fix the row offset: L + i*n*8
        // recompute properly:
        movq    %rdi, %rax
        imulq   %r8, %rax               // rax = i * n
        salq    $3, %rax                // rax = i * n * 8
        addq    %rsi, %rax              // L_row = L + (i*n)*8

        xorl    %r9d, %r9d              // j = 0
        xorpd   %xmm0, %xmm0            // sum = 0.0
        
.Linner_loop:
        cmpq    %r8, %r9                // if j > i, break
        jg      .Lstore

        // sum += L[j] * x[j]
        movsd   (%rax,%r9,8), %xmm1     // load L[i][j]
        mulsd   (%rdx,%r9,8), %xmm1     // * x[j]
        addsd   %xmm1, %xmm0

        incq    %r9
        jmp     .Linner_loop

.Lstore:
        movsd   %xmm0, (%rcx,%r8,8)     // y[i] = sum
        incq    %r8
        cmpq    %rdi, %r8
        jl      .Lrow_loop

.Ldone:
        ret
        .size   trmv, .-trmv
