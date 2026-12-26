# long cholesky(long n, double *A)
#   rdi = n, rsi = A (row-major n x n)
# Row-oriented Cholesky. Only the lower triangle is read and written.
# Returns 0 on success, or k+1 if the leading (k+1)x(k+1) block is not
# positive definite.

    .text
    .globl  cholesky
    .type   cholesky, @function
cholesky:
    leaq    0(,%rdi,8), %rdx        # row stride in bytes
    xorl    %r8d, %r8d              # j = 0
    movq    %rsi, %r9               # r9 = &A[j][0]

.Lj_loop:
    cmpq    %rdi, %r8
    jge     .Ldone

    # s = A[j][j] - sum_{k<j} L[j][k]^2
    movsd   (%r9,%r8,8), %xmm0
    xorl    %ecx, %ecx
.Lk1:
    cmpq    %r8, %rcx
    jge     .Lk1_end
    movsd   (%r9,%rcx,8), %xmm1
    mulsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .Lk1
.Lk1_end:
    xorpd   %xmm2, %xmm2
    ucomisd %xmm2, %xmm0            # compare s with 0
    jbe     .Lfail                  # s <= 0 or NaN -> fail

    sqrtsd  %xmm0, %xmm0            # d = sqrt(s)
    movsd   %xmm0, (%r9,%r8,8)      # L[j][j] = d

    # for i = j+1 .. n-1
    leaq    1(%r8), %r10
    leaq    (%r9,%rdx), %r11        # r11 = &A[i][0]
.Li_loop:
    cmpq    %rdi, %r10
    jge     .Li_end

    movsd   (%r11,%r8,8), %xmm1     # t = A[i][j]
    xorl    %ecx, %ecx
.Lk2:
    cmpq    %r8, %rcx
    jge     .Lk2_end
    movsd   (%r11,%rcx,8), %xmm3
    mulsd   (%r9,%rcx,8), %xmm3
    subsd   %xmm3, %xmm1
    incq    %rcx
    jmp     .Lk2
.Lk2_end:
    divsd   %xmm0, %xmm1            # t / d
    movsd   %xmm1, (%r11,%r8,8)     # L[i][j]

    incq    %r10
    addq    %rdx, %r11
    jmp     .Li_loop

.Li_end:
    incq    %r8
    addq    %rdx, %r9
    jmp     .Lj_loop

.Lfail:
    leaq    1(%r8), %rax
    ret

.Ldone:
    xorl    %eax, %eax
    ret

    .size   cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
