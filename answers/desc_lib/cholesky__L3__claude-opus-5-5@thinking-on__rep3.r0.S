    .text
    .globl  cholesky
    .type   cholesky, @function
# long cholesky(long n, double *A)
#   rdi = n, rsi = A
cholesky:
    xorl    %ecx, %ecx              # j = 0
    vxorpd  %xmm7, %xmm7, %xmm7     # 0.0
    leaq    (,%rdi,8), %rdx         # row stride in bytes
    movq    %rsi, %r10              # r10 = &A[j][0]

.Lj_loop:
    cmpq    %rdi, %rcx
    jge     .Ldone

    # s = A[j][j] - sum_{k<j} L[j][k]^2
    vmovsd  (%r10,%rcx,8), %xmm0
    xorl    %r9d, %r9d
.Lk1:
    cmpq    %rcx, %r9
    jge     .Lk1_end
    vmovsd  (%r10,%r9,8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    incq    %r9
    jmp     .Lk1
.Lk1_end:
    vucomisd %xmm7, %xmm0           # s <= 0 or NaN -> fail
    jbe     .Lfail
    vsqrtsd %xmm0, %xmm0, %xmm0     # d = sqrt(s)
    vmovsd  %xmm0, (%r10,%rcx,8)

    # for i = j+1 .. n-1
    leaq    1(%rcx), %r8
    leaq    (%r10,%rdx), %r11       # r11 = &A[i][0]
.Li_loop:
    cmpq    %rdi, %r8
    jge     .Lnext_j
    vmovsd  (%r11,%rcx,8), %xmm1    # t = A[i][j]
    xorl    %r9d, %r9d
.Lk2:
    cmpq    %rcx, %r9
    jge     .Lk2_end
    vmovsd  (%r11,%r9,8), %xmm2
    vmulsd  (%r10,%r9,8), %xmm2, %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1
    incq    %r9
    jmp     .Lk2
.Lk2_end:
    vdivsd  %xmm0, %xmm1, %xmm1     # t / d
    vmovsd  %xmm1, (%r11,%rcx,8)
    incq    %r8
    addq    %rdx, %r11
    jmp     .Li_loop

.Lnext_j:
    incq    %rcx
    addq    %rdx, %r10
    jmp     .Lj_loop

.Lfail:
    leaq    1(%rcx), %rax
    ret

.Ldone:
    xorl    %eax, %eax
    ret
    .size   cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
