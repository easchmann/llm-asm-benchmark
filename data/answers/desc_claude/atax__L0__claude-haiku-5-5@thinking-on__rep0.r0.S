# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# Register use (System V AMD64):
#   rdi = m, rsi = n, rdx = A (advanced to the current row), rcx = x,
#   r8  = y, r9  = tmp, r10 = i, rax = j, r11 = row stride in bytes (scratch),
#   xmm1 = tmp[i] accumulator, xmm2/xmm3 = scratch.
#
# The dot product is accumulated in the same order as the reference (scalar,
# sequential), so tmp matches bit-for-bit. The axpy update y[j] += A[i][j]*t is
# elementwise, so it is vectorized with SSE2 packed operations (no FMA is used,
# so rounding is identical to the reference).

    .text
    .globl atax
    .type atax, @function

atax:
    # ---- y[j] = 0.0 for j in [0, n) ----
    xorl    %eax, %eax
    xorpd   %xmm0, %xmm0
.Lzero:
    cmpq    %rsi, %rax
    jge     .Lzero_end
    movsd   %xmm0, (%r8,%rax,8)
    incq    %rax
    jmp     .Lzero
.Lzero_end:

    leaq    (,%rsi,8), %r11         # row stride = n*8 bytes
    xorl    %r10d, %r10d            # i = 0

.Louter:
    cmpq    %rdi, %r10
    jge     .Ldone

    # ---- tmp[i] = sum_j A[i*n+j] * x[j]  (sequential, scalar) ----
    xorpd   %xmm1, %xmm1            # acc = 0.0
    xorl    %eax, %eax              # j = 0
.Ldot:
    cmpq    %rsi, %rax
    jge     .Ldot_end
    movsd   (%rdx,%rax,8), %xmm2    # A[i*n+j]
    mulsd   (%rcx,%rax,8), %xmm2    # * x[j]
    addsd   %xmm2, %xmm1            # acc += product
    incq    %rax
    jmp     .Ldot
.Ldot_end:
    movsd   %xmm1, (%r9,%r10,8)     # tmp[i] = acc

    # ---- y[j] += A[i*n+j] * tmp[i]  (SSE2, 2 doubles per step) ----
    unpcklpd %xmm1, %xmm1           # xmm1 = (t, t)
    xorl    %eax, %eax              # j = 0
.Lvec:
    leaq    2(%rax), %r11
    cmpq    %rsi, %r11
    jg      .Ltail                  # fewer than 2 elements remain
    movupd  (%rdx,%rax,8), %xmm2    # A[i*n+j], A[i*n+j+1]
    mulpd   %xmm1, %xmm2            # * t
    movupd  (%r8,%rax,8), %xmm3     # y[j], y[j+1]
    addpd   %xmm2, %xmm3            # += product
    movupd  %xmm3, (%r8,%rax,8)
    addq    $2, %rax
    jmp     .Lvec

.Ltail:
    cmpq    %rsi, %rax
    jge     .Lnext
    movsd   (%rdx,%rax,8), %xmm2    # A[i*n+j]
    mulsd   %xmm1, %xmm2            # * t
    addsd   (%r8,%rax,8), %xmm2     # + y[j]
    movsd   %xmm2, (%r8,%rax,8)
    incq    %rax
    jmp     .Ltail

.Lnext:
    leaq    (,%rsi,8), %r11         # restore row stride
    addq    %r11, %rdx              # A += n (next row)
    incq    %r10                    # i++
    jmp     .Louter

.Ldone:
    ret

    .size atax, .-atax

    .section .note.GNU-stack,"",@progbits
