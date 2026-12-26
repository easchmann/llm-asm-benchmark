# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r

        .text
        .globl  bicg
        .type   bicg, @function
bicg:
        movq    8(%rsp), %r10           # r pointer
        movq    %rdi, %r11
        andq    $-4, %r11               # m rounded down to multiple of 4

        # ---- s[j] = 0 for all j ----
        vxorpd  %ymm0, %ymm0, %ymm0
        xorl    %eax, %eax
.Lz4:
        cmpq    %r11, %rax
        jae     .Lzt
        vmovupd %ymm0, (%rcx,%rax,8)
        addq    $4, %rax
        jmp     .Lz4
.Lzt:
        cmpq    %rdi, %rax
        jae     .Lrow
        vmovsd  %xmm0, (%rcx,%rax,8)
        incq    %rax
        jmp     .Lzt

        # ---- loop over rows ----
.Lrow:
        vbroadcastsd (%r10), %ymm1      # r[i] broadcast
        vxorpd  %ymm0, %ymm0, %ymm0     # dot-product accumulator
        xorl    %eax, %eax
.Lj4:
        cmpq    %r11, %rax
        jae     .Ljt
        vmovupd (%rdx,%rax,8), %ymm2            # A[i][j..j+3]
        vmulpd  (%r9,%rax,8), %ymm2, %ymm3      # A * p
        vaddpd  %ymm3, %ymm0, %ymm0
        vmulpd  %ymm1, %ymm2, %ymm2             # r[i] * A
        vaddpd  (%rcx,%rax,8), %ymm2, %ymm2     # + s
        vmovupd %ymm2, (%rcx,%rax,8)
        addq    $4, %rax
        jmp     .Lj4
.Ljt:
        # horizontal reduction of ymm0 into low lane of xmm0
        vextractf128 $1, %ymm0, %xmm3
        vaddpd  %xmm3, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm3
        vaddsd  %xmm3, %xmm0, %xmm0
.Ljs:
        cmpq    %rdi, %rax
        jae     .Ljd
        vmovsd  (%rdx,%rax,8), %xmm2
        vmulsd  (%r9,%rax,8), %xmm2, %xmm3
        vaddsd  %xmm3, %xmm0, %xmm0
        vmulsd  %xmm1, %xmm2, %xmm2
        vaddsd  (%rcx,%rax,8), %xmm2, %xmm2
        vmovsd  %xmm2, (%rcx,%rax,8)
        incq    %rax
        jmp     .Ljs
.Ljd:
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
