# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# System V AMD64:  m=rdi  n=rsi  A=rdx  s=rcx  q=r8  p=r9  r=8(%rsp)
#
        .text
        .globl  bicg
        .type   bicg, @function
bicg:
        # ---- setup -------------------------------------------------------
        leaq    (,%rdi,8), %r11          # r11 = rowStride = m*8  (bytes / A row)
        movq    %r11, %rdi
        andq    $-32, %rdi               # rdi = vecEnd = (m*8) & ~31 = (m & ~3)*8
        movq    8(%rsp), %r10            # r10 = pointer to r[i]

        # ---- Phase A:  s[0..m-1] = 0.0 ----------------------------------
        vxorpd  %ymm0, %ymm0, %ymm0      # zero vector (and zero scalar in xmm0)
        xorq    %rax, %rax               # byte offset inside current row/s/p
        testq   %rdi, %rdi
        jz      .Lzero_tail              # m < 4  ->  no vector part
.Lzero_vec:
        vmovupd %ymm0, (%rcx,%rax)       # s[j..j+3] = 0.0
        addq    $32, %rax
        cmpq    %rdi, %rax
        jb      .Lzero_vec
.Lzero_tail:
        cmpq    %r11, %rax
        jae     .Lrows                   # m was a multiple of 4
.Lzero_scalar:
        vmovsd  %xmm0, (%rcx,%rax)       # s[j] = 0.0
        addq    $8, %rax
        cmpq    %r11, %rax
        jb      .Lzero_scalar

        # ---- Phase B: row loop ------------------------------------------
.Lrows:
        testq   %rsi, %rsi
        jz      .Ldone
.Lrow:
        vbroadcastsd (%r10), %ymm2       # ymm2 = r[i] in all 4 lanes
        vxorpd  %ymm4, %ymm4, %ymm4      # vector q-accumulator
        vxorpd  %xmm7, %xmm7, %xmm7      # scalar-tail q-accumulator
        xorq    %rax, %rax               # column byte offset (0 = start of row)

        testq   %rdi, %rdi
        jz      .Ltail
.Lvec:
        vmovupd (%rdx,%rax), %ymm0       # A[i][j..j+3]
        vmovupd (%rcx,%rax), %ymm1       # s[j..j+3]
        vmulpd  %ymm2, %ymm0, %ymm5      # r[i] * A
        vaddpd  %ymm5, %ymm1, %ymm1      # s += r[i]*A
        vmovupd %ymm1, (%rcx,%rax)
        vmovupd (%r9,%rax), %ymm3        # p[j..j+3]
        vmulpd  %ymm3, %ymm0, %ymm5      # A * p
        vaddpd  %ymm5, %ymm4, %ymm4      # accumulate q partial sums
        addq    $32, %rax
        cmpq    %rdi, %rax
        jb      .Lvec

.Ltail:
        cmpq    %r11, %rax
        jae     .Lreduce
.Ltail_loop:
        vmovsd  (%rdx,%rax), %xmm0       # A[i][j]
        vmovsd  (%rcx,%rax), %xmm1       # s[j]
        vmulsd  %xmm2, %xmm0, %xmm5      # r[i] * A[i][j]  (low lane of ymm2)
        vaddsd  %xmm5, %xmm1, %xmm1
        vmovsd  %xmm1, (%rcx,%rax)
        vmovsd  (%r9,%rax), %xmm3        # p[j]
        vmulsd  %xmm3, %xmm0, %xmm5      # A[i][j] * p[j]
        vaddsd  %xmm5, %xmm7, %xmm7      # tail q partial
        addq    $8, %rax
        cmpq    %r11, %rax
        jb      .Ltail_loop

.Lreduce:
        vextractf128 $1, %ymm4, %xmm5   # lanes 2,3
        vaddpd  %xmm5, %xmm4, %xmm4      # (e0+e2), (e1+e3)
        vmovhlps %xmm4, %xmm4, %xmm5    # (e1+e3) in low lane
        vaddsd  %xmm5, %xmm4, %xmm4      # full vector sum
        vaddsd  %xmm7, %xmm4, %xmm4      # + scalar-tail partial
        vmovsd  %xmm4, (%r8)             # q[i] = ...

        addq    %r11, %rdx               # next row of A
        addq    $8, %r8                  # next q[i]
        addq    $8, %r10                 # next r[i]
        decq    %rsi
        jnz     .Lrow

        # ---- Phase C: exit ----------------------------------------------
.Ldone:
        vzeroupper
        ret
        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
