    .text
    .globl bicg
    .type bicg, @function
# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, r at 8(%rsp)
bicg:
    movq    8(%rsp), %r10          # r
    # zero s
    xorl    %eax, %eax
    pxor    %xmm0, %xmm0
.Lzero:
    movsd   %xmm0, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lzero

    xorl    %r11d, %r11d           # i = 0
.Lrow:
    movsd   (%r10,%r11,8), %xmm2   # r[i]
    pxor    %xmm1, %xmm1           # acc = 0
    xorl    %eax, %eax             # j = 0
.Lcol:
    movsd   (%rdx,%rax,8), %xmm3   # a = A[i*m+j]
    movapd  %xmm3, %xmm4
    mulsd   (%r9,%rax,8), %xmm3    # a * p[j]
    addsd   %xmm3, %xmm1
    mulsd   %xmm2, %xmm4           # a * r[i]
    addsd   (%rcx,%rax,8), %xmm4
    movsd   %xmm4, (%rcx,%rax,8)   # s[j] += a * r[i]
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lcol
    movsd   %xmm1, (%r8,%r11,8)    # q[i] = acc
    leaq    (%rdx,%rdi,8), %rdx    # next row of A
    incq    %r11
    cmpq    %rsi, %r11
    jb      .Lrow
    ret
    .size bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
