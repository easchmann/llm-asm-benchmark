    .text
    .globl  bicg
    .type   bicg, @function
# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r
bicg:
    movq    8(%rsp), %r10           # r
    movq    %rdi, %r11
    andq    $-4, %r11               # m rounded down to multiple of 4

    # ---- zero s ----
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax
.Lz4:
    cmpq    %r11, %rax
    jge     .Lzt
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lz4
.Lzt:
    cmpq    %rdi, %rax
    jge     .Lrow
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lzt

    # ---- rows ----
.Lrow:
    vbroadcastsd (%r10), %ymm1      # r[i] in all lanes
    vxorpd  %ymm0, %ymm0, %ymm0     # accumulator for q[i]
    xorl    %eax, %eax
.Lj4:
    cmpq    %r11, %rax
    jge     .Ljh
    vmovupd (%rdx,%rax,8), %ymm2    # A[i][j..j+3]
    vmulpd  (%r9,%rax,8), %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0     # acc += A*p
    vmulpd  %ymm1, %ymm2, %ymm3     # r[i]*A
    vaddpd  (%rcx,%rax,8), %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)    # s[j] += r[i]*A
    addq    $4, %rax
    jmp     .Lj4
.Ljh:
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0     # horizontal sum in xmm0
.Ljt:
    cmpq    %rdi, %rax
    jge     .Ldone
    vmovsd  (%rdx,%rax,8), %xmm2
    vmulsd  (%r9,%rax,8), %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    vmulsd  %xmm1, %xmm2, %xmm3
    vaddsd  (%rcx,%rax,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    incq    %rax
    jmp     .Ljt
.Ldone:
    vmovsd  %xmm0, (%r8)            # q[i]
    addq    $8, %r8
    addq    $8, %r10
    leaq    (%rdx,%rdi,8), %rdx     # next row of A
    decq    %rsi
    jnz     .Lrow

    vzeroupper
    ret
    .size   bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
