    .text
    .globl cholesky
    .type cholesky, @function
# long cholesky(long n, double *A)
#   rdi = n, rsi = A (row-major n x n)
cholesky:
    movq    %rdi, %r11
    shlq    $3, %r11                # r11 = row stride in bytes (n*8)
    xorq    %r8, %r8                # j = 0
    movq    %rsi, %r9               # r9 = &A[j][0]

.Lj_loop:
    cmpq    %rdi, %r8
    jge     .Ldone

    # s = A[j][j] - sum_{k<j} A[j][k]^2
    movsd   (%r9,%r8,8), %xmm0
    xorq    %rcx, %rcx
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
    jbe     .Lfail                  # s <= 0 or NaN -> not positive definite

    sqrtsd  %xmm0, %xmm0            # d = sqrt(s)
    movsd   %xmm0, (%r9,%r8,8)      # L[j][j] = d

    leaq    1(%r8), %rdx            # i = j+1
    leaq    (%r9,%r11), %r10        # r10 = &A[i][0]
.Li_loop:
    cmpq    %rdi, %rdx
    jge     .Li_end

    # t = A[i][j] - sum_{k<j} A[i][k]*A[j][k]
    movsd   (%r10,%r8,8), %xmm1
    xorq    %rcx, %rcx
.Lk2:
    cmpq    %r8, %rcx
    jge     .Lk2_end
    movsd   (%r10,%rcx,8), %xmm2
    mulsd   (%r9,%rcx,8), %xmm2
    subsd   %xmm2, %xmm1
    incq    %rcx
    jmp     .Lk2
.Lk2_end:
    divsd   %xmm0, %xmm1            # t / d
    movsd   %xmm1, (%r10,%r8,8)     # L[i][j]

    addq    %r11, %r10
    incq    %rdx
    jmp     .Li_loop

.Li_end:
    incq    %r8
    addq    %r11, %r9
    jmp     .Lj_loop

.Lfail:
    leaq    1(%r8), %rax            # return j+1
    ret

.Ldone:
    xorl    %eax, %eax              # return 0
    ret
    .size cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
