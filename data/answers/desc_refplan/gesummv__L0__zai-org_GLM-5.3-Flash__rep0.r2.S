        .text
        .globl  gesummv
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
# System V: n=%rdi, alpha=%xmm0, beta=%xmm1, A=%rsi, B=%rdx,
#           tmp=%rcx, x=%r8, y=%r9
gesummv:
        movq    %rdi, %rax
        andq    $-4, %rax              # %rax = n & ~3 (vector column count)
        xorl    %r10d, %r10d           # %r10 = i = 0
.Lrow:
        cmpq    %rdi, %r10
        jge     .Ldone
        vxorps  %ymm2, %ymm2, %ymm2    # A-sum accumulator
        vxorps  %ymm3, %ymm3, %ymm3    # B-sum accumulator
        xorl    %r11d, %r11d           # %r11 = j = 0
.Lvec:
        cmpq    %rax, %r11
        jge     .Lreduce
        vmovupd (%r8,%r11,8), %ymm4    # x[j..j+3]
        vmovupd (%rsi,%r11,8), %ymm5   # A[i][j..j+3]
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2
        vmovupd (%rdx,%r11,8), %ymm5   # B[i][j..j+3]
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm3, %ymm3
        addq    $4, %r11
        jmp     .Lvec
.Lreduce:
        # horizontal sum of the four accumulator lanes
        vextractf128 $1, %ymm2, %xmm4
        vaddpd  %xmm4, %xmm2, %xmm2
        vunpckhpd %xmm2, %xmm2, %xmm5  # xmm5 = high lane of xmm2
        vaddsd  %xmm5, %xmm2, %xmm2
        vextractf128 $1, %ymm3, %xmm4
        vaddpd  %xmm4, %xmm3, %xmm3
        vunpckhpd %xmm3, %xmm3, %xmm5  # xmm5 = high lane of xmm3
        vaddsd  %xmm5, %xmm3, %xmm3
        # scalar tail: columns rax .. n-1
.Lsca:
        cmpq    %rdi, %r11
        jge     .Lstore
        vmovsd  (%r8,%r11,8), %xmm4    # x[j]
        vmovsd  (%rsi,%r11,8), %xmm5   # A[i][j]
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm2, %xmm2
        vmovsd  (%rdx,%r11,8), %xmm5   # B[i][j]
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm3, %xmm3
        addq    $1, %r11
        jmp     .Lsca
.Lstore:
        vmovsd  %xmm2, (%rcx,%r10,8)   # tmp[i] = A-sum
        vmulsd  %xmm2, %xmm0, %xmm5   # alpha * A-sum
        vmulsd  %xmm3, %xmm1, %xmm6   # beta  * B-sum
        vaddsd  %xmm6, %xmm5, %xmm5
        vmovsd  %xmm5, (%r9,%r10,8)    # y[i]
        leaq    (%rsi,%rdi,8), %rsi    # advance A row pointer by 8*n bytes
        leaq    (%rdx,%rdi,8), %rdx    # advance B row pointer by 8*n bytes
        addq    $1, %r10               # i++
        jmp     .Lrow
.Ldone:
        vzeroupper
        ret
