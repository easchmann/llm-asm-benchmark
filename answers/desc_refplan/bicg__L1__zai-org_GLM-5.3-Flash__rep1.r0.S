# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# System V AMD64: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, stack: r
#
# Computes:
#   s[j] = 0 for all j
#   for i in 0..n-1:
#       q[i]  = sum_j A[i][j] * p[j]
#       s[j] += A[i][j] * r[i]
#
# GNU assembler, AT&T syntax, AVX (no AVX-512, no FMA).

    .text
    .globl  bicg
    .type   bicg, @function
bicg:
    # r10 = r (7th argument, on the stack)
    movq    8(%rsp), %r10

    # r11 = m & -4   (bound of the vectorized part of each row)
    movq    %rdi, %r11
    andq    $-4, %r11

    # ---- 1. Clear s (contents undefined on entry) ----
    vxorpd  %ymm0, %ymm0, %ymm0        # ymm0 = 0.0 x4
    xorq    %rax, %rax                 # j = 0
.Lclear_vec:
    cmpq    %r11, %rax
    jae     .Lclear_tail
    vmovupd %ymm0, (%rcx,%rax,8)       # s[j..j+3] = 0
    addq    $4, %rax
    jmp     .Lclear_vec
.Lclear_tail:
    cmpq    %rdi, %rax
    jae     .Lclear_done
    vmovsd  %xmm0, (%rcx,%rax,8)       # s[j] = 0
    incq    %rax
    jmp     .Lclear_tail
.Lclear_done:

    # ---- 2. Iterate over the n rows of A ----
    # rdx = &A[i][0], r10 = &r[i], r8 = &q[i], rsi = remaining rows
.Lrow_loop:
    vxorpd  %ymm2, %ymm2, %ymm2        # ymm2 = dot-product accumulator
    vbroadcastsd (%r10), %ymm3         # ymm3 = r[i] broadcast

    xorq    %rax, %rax                 # j = 0
.Lvec_cols:
    cmpq    %r11, %rax
    jae     .Lreduce
    vmovupd (%rdx,%rax,8), %ymm0       # A[i][j..j+3]
    vmovupd (%r9,%rax,8),  %ymm1       # p[j..j+3]
    vmulpd  %ymm4, %ymm0, %ymm1
    vaddpd  %ymm2, %ymm2, %ymm4        # dot += A * p

    vmulpd  %ymm4, %ymm0, %ymm3        # A * r[i]
    vmovupd (%rcx,%rax,8), %ymm5       # s[j..j+3]
    vaddpd  %ymm5, %ymm5, %ymm4
    vmovupd %ymm5, (%rcx,%rax,8)       # s[j..j+3] += A * r[i]

    addq    $4, %rax
    jmp     .Lvec_cols

.Lreduce:
    # horizontal reduce of ymm2 into xmm2 (low lane)
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm4, %xmm2        # low half sum + high half sum
    vhaddpd %xmm2, %xmm4, %xmm4        # total sum in low 64 bits

    # scalar tail: j = r11 .. m-1
.Lscal_cols:
    cmpq    %rdi, %rax
    jae     .Lrow_done
    vmovsd  (%rdx,%rax,8), %xmm0       # A[i][j]
    vmulsd  (%r9,%rax,8),  %xmm0, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2        # sum += A[i][j] * p[j]

    vmovsd  (%rcx,%rax,8), %xmm1       # s[j]
    vmulsd  %xmm3, %xmm0, %xmm0        # A[i][j] * r[i]  (low lane of ymm3)
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rcx,%rax,8)       # s[j] += A[i][j] * r[i]

    incq    %rax
    jmp     .Lscal_cols

.Lrow_done:
    vmovsd  %xmm2, (%r8)               # q[i] = sum
    addq    $8, %r10                   # advance r
    addq    $8, %r8                    # advance q
    leaq    (%rdx,%rdi,8), %rdx        # A row pointer += m doubles
    decq    %rsi
    jnz     .Lrow_loop

    vzeroupper
    ret
    .size   bicg, .-bicg
