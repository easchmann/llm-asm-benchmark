    .text
    .globl cholesky
    .type cholesky, @function
# long cholesky(long n, double *A)
# rdi = n, rsi = A
cholesky:
    xorl    %ecx, %ecx              # j = 0
    movq    %rsi, %r8               # r8 = &A[j][0]
    leaq    (,%rdi,8), %r10         # row stride in bytes

.Lj_loop:
    cmpq    %rdi, %rcx
    jge     .Lsuccess

    # sum = sum_{k<j} A[j][k]^2
    xorpd   %xmm0, %xmm0
    xorl    %edx, %edx
.Lk1_loop:
    cmpq    %rcx, %rdx
    jge     .Lk1_end
    movsd   (%r8,%rdx,8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rdx
    jmp     .Lk1_loop
.Lk1_end:
    movsd   (%r8,%rcx,8), %xmm2     # A[j][j]
    subsd   %xmm0, %xmm2            # d
    xorpd   %xmm3, %xmm3
    ucomisd %xmm3, %xmm2            # d ? 0
    jbe     .Lfail                  # not (d > 0), includes NaN
    sqrtsd  %xmm2, %xmm2
    movsd   %xmm2, (%r8,%rcx,8)     # A[j][j] = sqrt(d)

    # rows i = j+1 .. n-1
    leaq    (%r8,%r10), %r9         # r9 = &A[j+1][0]
    leaq    1(%rcx), %r11           # i = j+1
.Li_loop:
    cmpq    %rdi, %r11
    jge     .Li_end
    xorpd   %xmm0, %xmm0
    xorl    %edx, %edx
.Lk2_loop:
    cmpq    %rcx, %rdx
    jge     .Lk2_end
    movsd   (%r9,%rdx,8), %xmm1
    mulsd   (%r8,%rdx,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rdx
    jmp     .Lk2_loop
.Lk2_end:
    movsd   (%r9,%rcx,8), %xmm1     # A[i][j]
    subsd   %xmm0, %xmm1
    divsd   %xmm2, %xmm1
    movsd   %xmm1, (%r9,%rcx,8)
    addq    %r10, %r9
    incq    %r11
    jmp     .Li_loop
.Li_end:
    incq    %rcx
    addq    %r10, %r8
    jmp     .Lj_loop

.Lfail:
    leaq    1(%rcx), %rax
    ret

.Lsuccess:
    xorl    %eax, %eax
    ret
    .size cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
