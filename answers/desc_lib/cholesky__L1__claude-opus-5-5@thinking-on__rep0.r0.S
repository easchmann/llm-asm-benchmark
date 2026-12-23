    .text
    .globl cholesky
    .type cholesky, @function
# long cholesky(long n, double *A)
# rdi = n, rsi = A
cholesky:
    leaq    (,%rdi,8), %rdx         # rdx = row stride in bytes
    xorq    %r8, %r8                # j = 0
    movq    %rsi, %r9               # r9 = &A[j][0]
.Lj_loop:
    cmpq    %rdi, %r8
    jge     .Ldone

    # s = sum_{k<j} A[j][k]^2
    xorpd   %xmm0, %xmm0
    xorq    %rcx, %rcx
.Lk1:
    cmpq    %r8, %rcx
    jge     .Lk1_end
    movsd   (%r9,%rcx,8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .Lk1
.Lk1_end:
    movsd   (%r9,%r8,8), %xmm2
    subsd   %xmm0, %xmm2            # d = A[j][j] - s
    xorpd   %xmm3, %xmm3
    ucomisd %xmm3, %xmm2
    jbe     .Lfail                  # not (d > 0), includes NaN
    sqrtsd  %xmm2, %xmm2
    movsd   %xmm2, (%r9,%r8,8)      # A[j][j] = sqrt(d)

    # rows i = j+1 .. n-1
    leaq    1(%r8), %r10            # i
    leaq    (%r9,%rdx), %r11        # &A[i][0]
.Li_loop:
    cmpq    %rdi, %r10
    jge     .Li_end
    xorpd   %xmm0, %xmm0
    xorq    %rcx, %rcx
.Lk2:
    cmpq    %r8, %rcx
    jge     .Lk2_end
    movsd   (%r11,%rcx,8), %xmm1
    mulsd   (%r9,%rcx,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .Lk2
.Lk2_end:
    movsd   (%r11,%r8,8), %xmm1
    subsd   %xmm0, %xmm1
    divsd   %xmm2, %xmm1
    movsd   %xmm1, (%r11,%r8,8)     # A[i][j]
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
    .size cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
