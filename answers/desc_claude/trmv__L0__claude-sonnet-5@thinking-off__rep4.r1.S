// void trmv(long n, const double *L, const double *x, double *y)
//
// rdi = n, rsi = L, rdx = x, rcx = y
//
// for i in 0..n-1:
//   y[i] = sum_{j=0..i} L[i*n+j] * x[j]

.globl trmv
.type trmv, @function

trmv:
    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %r8, %r8            // i = 0
    movq    %rsi, %r9           // r9 = pointer to start of row i (L + i*n)

.Lrow_loop:
    xorpd   %xmm0, %xmm0         // accumulator = 0.0
    xorq    %r10, %r10           // j = 0
    leaq    1(%r8), %r11         // count = i+1 elements to sum

.Lscalar_loop:
    cmpq    %r11, %r10
    jge     .Lrow_done
    movsd   (%r9,%r10,8), %xmm1
    mulsd   (%rdx,%r10,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %r10
    jmp     .Lscalar_loop

.Lrow_done:
    movsd   %xmm0, (%rcx,%r8,8)

    addq    %rdi, %r9            // advance row pointer by n elements
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Lrow_loop

.Ldone:
    ret

.size trmv, .-trmv
