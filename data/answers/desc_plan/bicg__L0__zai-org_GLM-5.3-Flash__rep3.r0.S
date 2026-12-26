# void bicg(long m, long n, const double *A, double *s, double *q,
#            const double *p, const double *r)
#
# s[i] = 0 for i in [0,m)
# for i in [0,n):
#   q[i] = sum_j A[i*m+j] * p[j]
#   s[j] += r[i] * A[i*m+j]   (for all j in [0,m))
#
# GNU assembler, AT&T syntax, x86-64 System V. AVX1 only (no FMA3, no AVX-512).

    .text
    .globl bicg
    .type  bicg, @function
bicg:
    # Args: rdi=m rsi=n rdx=A rcx=s r8=q r9=p  ; 7th arg r at 8(%rsp)
    movq    8(%rsp), %r10           # r10 = r pointer (7th argument)

# ----------------------------------------------------------------
# Zero s[0..m-1]
# ----------------------------------------------------------------
    xorl    %r11d, %r11d            # j = 0
    movq    %rdi, %rax
    andq    $-4, %rax               # jv_limit = m & ~3
.Lzero_vec:
    cmpq    %rax, %r11
    jae     .Lzero_rem
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%r11,8)    # s[j..j+3] = 0.0
    addq    $4, %r11
    jmp     .Lzero_vec
.Lzero_rem:
    movq    %rdi, %rax              # bound = m
.Lzero_scalar:
    cmpq    %rax, %r11
    jae     .Lzero_done
    movq    $0, (%rcx,%r11,8)       # s[j] = 0.0 (bit pattern of +0.0)
    incq    %r11
    jmp     .Lzero_scalar
.Lzero_done:

# ----------------------------------------------------------------
# Outer loop over rows: rsi = n down-counter
# ----------------------------------------------------------------
.Lrow:
    # Per-row prologue
    vbroadcastsd (%r10), %ymm2      # ymm2 = r[i] in all lanes (low lane too)
    vxorpd  %xmm3, %xmm3, %xmm3     # ymm3 = dot accumulator (all 256 bits zeroed)
    vxorpd  %xmm5, %xmm5, %xmm5     # xmm5 = scalar-tail dot accumulator

    # Vectorized inner loop over j in [0, m & ~3), step 4
    movq    %rdi, %rax
    andq    $-4, %rax               # jv_limit
    xorl    %r11d, %r11d            # j = 0
.Lvec:
    cmpq    %rax, %r11
    jae     .Lscal
    vmovupd (%rdx,%r11,8), %ymm0    # A[i][j..j+3]
    vmovupd (%r9,%r11,8), %ymm1     # p[j..j+3]
    vmulpd  %ymm0, %ymm1, %ymm6     # A * p
    vaddpd  %ymm6, %ymm3, %ymm3     # dot accumulation
    vmulpd  %ymm0, %ymm2, %ymm6     # r[i] * A
    vmovupd (%rcx,%r11,8), %ymm4    # s[j..j+3]
    vaddpd  %ymm6, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%r11,8)    # s[j..j+3] updated
    addq    $4, %r11
    jmp     .Lvec

    # Scalar tail: j in [m & ~3, m), at most 3 iterations
.Lscal:
    movq    %rdi, %rax
.Lscal_loop:
    cmpq    %rax, %r11
    jae     .Lreduce
    vmovsd  (%rdx,%r11,8), %xmm0    # a = A[i][j]
    vmulsd  %xmm0, %xmm2, %xmm1     # r[i] * a   (xmm2 lane0 == r[i])
    vmovsd  (%rcx,%r11,8), %xmm7    # s[j]
    vaddsd  %xmm1, %xmm7, %xmm7
    vmovsd  %xmm7, (%rcx,%r11,8)    # s[j] += r[i]*A[i][j]
    vmulsd  (%r9,%r11,8), %xmm0, %xmm1   # a * p[j]
    vaddsd  %xmm1, %xmm5, %xmm5     # accumulate into scalar-tail accumulator
    incq    %r11
    jmp     .Lscal_loop

    # Horizontal reduction of ymm3 (four lane partials) + scalar tail,
    # then store q[i].
    # NOTE: the tail accumulator is kept in its own register (xmm5); adding
    # it directly into ymm3 lanes with a 128-bit VEX op would zero ymm3's
    # upper 128 bits, so the ymm3 reduction is completed first.
.Lreduce:
    vextractf128 $1, %ymm3, %xmm4   # upper two partial sums
    vaddpd  %xmm4, %xmm3, %xmm3     # pairwise: lane0 = p0+p2, lane1 = p1+p3
    vhaddpd %xmm3, %xmm3, %xmm3     # lane0 = total of the four lane partials
    vaddsd  %xmm5, %xmm3, %xmm3     # add scalar-tail terms
    vmovsd  %xmm3, (%r8)            # q[i] = result

    # Advance to next row
    leaq    (%rdx,%rdi,8), %rdx     # A += m doubles (row stride)
    addq    $8, %r10                # next r[i]
    addq    $8, %r8                 # next q[i]
    decq    %rsi
    jnz     .Lrow

    vzeroupper
    ret
    .size bicg, .-bicg
