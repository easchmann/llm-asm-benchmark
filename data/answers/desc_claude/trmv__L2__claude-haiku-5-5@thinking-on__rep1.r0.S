# trmv: y = L * x for an n x n lower-triangular row-major matrix L.
# void trmv(long n, const double *L, const double *x, double *y)
#   rdi = n, rsi = L, rdx = x, rcx = y
# Uses only caller-saved registers, so no stack frame is needed.

    .text
    .globl trmv
    .type trmv, @function

trmv:
    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rdi, %r10
    shlq    $3, %r10                # r10 = row stride in bytes (n*8)
    xorl    %r8d, %r8d              # r8  = i = 0
    # rsi is advanced by the stride at the end of each row, so it
    # always points to row i of L.

.Lrow:
    leaq    1(%r8), %r9             # r9 = i+1 (number of terms in row i)
    andq    $-2, %r9                # r9 = end index of the paired part (even)
    xorl    %r11d, %r11d            # r11 = k = 0
    xorpd   %xmm0, %xmm0            # xmm0 = accumulator (lanes: 2 partial sums)

.Lpair:
    cmpq    %r9, %r11
    jae     .Lpairdone
    movupd  (%rsi,%r11,8), %xmm2    # L[i][k], L[i][k+1]
    movupd  (%rdx,%r11,8), %xmm3    # x[k],    x[k+1]
    mulpd   %xmm3, %xmm2
    addpd   %xmm2, %xmm0
    addq    $2, %r11
    jmp     .Lpair

.Lpairdone:
    # If i is even, the row has an odd number of terms (i+1); the last
    # term, index i, is not covered by the pairs and is handled here.
    testq   $1, %r8
    jnz     .Lreduce
    movsd   (%rsi,%r8,8), %xmm2     # L[i][i]
    mulsd   (%rdx,%r8,8), %xmm2     # * x[i]
    addsd   %xmm2, %xmm0

.Lreduce:
    movapd  %xmm0, %xmm1
    unpckhpd %xmm1, %xmm1           # high lane -> low lane of xmm1
    addsd   %xmm1, %xmm0            # xmm0[0] = sum of both lanes
    movsd   %xmm0, (%rcx,%r8,8)     # y[i] = result

    addq    %r10, %rsi              # advance L to row i+1
    incq    %r8
    cmpq    %rdi, %r8
    jb      .Lrow

.Ldone:
    ret

    .size trmv, .-trmv

    .section .note.GNU-stack,"",@progbits
