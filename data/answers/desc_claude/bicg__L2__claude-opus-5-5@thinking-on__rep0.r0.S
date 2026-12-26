    .text
    .globl  bicg
    .type   bicg, @function
# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r
bicg:
    movq    8(%rsp), %r10           # r
    pushq   %rbx

    # zero s[0..m-1]
    xorl    %eax, %eax
.Lzero:
    movq    $0, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lzero

    movq    %rdi, %rbx
    andq    $-4, %rbx               # m rounded down to multiple of 4

    xorl    %r11d, %r11d            # i = 0
.Lrow:
    vbroadcastsd (%r10,%r11,8), %ymm1   # r[i]
    vxorpd  %ymm0, %ymm0, %ymm0         # acc for q[i]
    xorl    %eax, %eax                  # j = 0

.Lvec:
    cmpq    %rbx, %rax
    jge     .Lvecdone
    vmovupd (%rdx,%rax,8), %ymm2        # A[i][j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm3
    vaddpd  (%rcx,%rax,8), %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)        # s[j] += A*r[i]
    vmulpd  (%r9,%rax,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0         # acc += A*p[j]
    addq    $4, %rax
    jmp     .Lvec

.Lvecdone:
    # horizontal reduce ymm0 -> xmm0 low
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

.Ltail:
    cmpq    %rdi, %rax
    jge     .Lrowend
    vmovsd  (%rdx,%rax,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm3
    vaddsd  (%rcx,%rax,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    vmulsd  (%r9,%rax,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %rax
    jmp     .Ltail

.Lrowend:
    vmovsd  %xmm0, (%r8,%r11,8)         # q[i]
    leaq    (%rdx,%rdi,8), %rdx         # next row of A
    incq    %r11
    cmpq    %rsi, %r11
    jl      .Lrow

    popq    %rbx
    vzeroupper
    ret
    .size   bicg, .-bicg

    .section .note.GNU-stack,"",@progbits
