    .text
    .globl cholesky
    .type cholesky, @function
# long cholesky(long n, double *A)
# rdi = n, rsi = A
cholesky:
    xorl    %ecx, %ecx              # j = 0
    leaq    0(,%rdi,8), %rdx        # row stride in bytes
    movq    %rsi, %r10              # r10 = &A[j][0]
.Lj_loop:
    cmpq    %rdi, %rcx
    jge     .Ldone

    # sum = sum_{k<j} A[j][k]^2
    pxor    %xmm1, %xmm1
    xorl    %r9d, %r9d
.Lk1:
    cmpq    %rcx, %r9
    jge     .Lk1_end
    movsd   (%r10,%r9,8), %xmm0
    mulsd   %xmm0, %xmm0
    addsd   %xmm0, %xmm1
    incq    %r9
    jmp     .Lk1
.Lk1_end:
    movsd   (%r10,%rcx,8), %xmm2
    subsd   %xmm1, %xmm2            # d = A[j][j] - sum
    pxor    %xmm3, %xmm3
    ucomisd %xmm3, %xmm2
    jbe     .Lfail                  # not (d > 0), includes NaN
    sqrtsd  %xmm2, %xmm2
    movsd   %xmm2, (%r10,%rcx,8)    # A[j][j] = sqrt(d)

    leaq    1(%rcx), %r8            # i = j+1
    leaq    (%r10,%rdx), %r11       # r11 = &A[i][0]
.Li_loop:
    cmpq    %rdi, %r8
    jge     .Li_end
    pxor    %xmm1, %xmm1
    xorl    %r9d, %r9d
.Lk2:
    cmpq    %rcx, %r9
    jge     .Lk2_end
    movsd   (%r11,%r9,8), %xmm0
    mulsd   (%r10,%r9,8), %xmm0
    addsd   %xmm0, %xmm1
    incq    %r9
    jmp     .Lk2
.Lk2_end:
    movsd   (%r11,%rcx,8), %xmm0
    subsd   %xmm1, %xmm0
    divsd   %xmm2, %xmm0
    movsd   %xmm0, (%r11,%rcx,8)
    addq    %rdx, %r11
    incq    %r8
    jmp     .Li_loop
.Li_end:
    incq    %rcx
    addq    %rdx, %r10
    jmp     .Lj_loop

.Ldone:
    xorl    %eax, %eax
    ret
.Lfail:
    leaq    1(%rcx), %rax
    ret
    .size cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
