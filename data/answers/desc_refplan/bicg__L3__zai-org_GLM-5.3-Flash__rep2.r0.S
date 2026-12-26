# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# Computes s = A^T * r  (m elements) and q = A * p  (n elements).
# A is n x m row-major.
#
# System V ABI: m=%rdi, n=%rsi, A=%rdx, s=%rcx, q=%r8, p=%r9, r=8(%rsp)

    .text
    .globl bicg
    .type bicg, @function
bicg:
    movq    8(%rsp), %r10           # r10 = r
    movq    %rdi, %r11
    andq    $-4, %r11               # r11 = m & ~3 (multiple-of-4 part of m)

    # ---- s is output-only: clear it first -------------------------------
    vxorps  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax              # j = 0
.Lclear_vec:
    cmpq    %r11, %rax
    jae     .Lclear_scalar
    vmovups %ymm0, (%rcx,%rax,8)    # s[j..j+3] = 0
    addq    $4, %rax
    jmp     .Lclear_vec
.Lclear_scalar:
    cmpq    %rdi, %rax
    jae     .Lclear_done
    vmovsd  %xmm0, (%rcx,%rax,8)    # s[j] = 0 (tail, scalar)
    incq    %rax
    jmp     .Lclear_scalar
.Lclear_done:

    # ---- main loop over the n rows of A ---------------------------------
.Lrow:
    vxorps  %ymm2, %ymm2, %ymm2     # ymm2 = dot(row, p) accumulator
    vbroadcastsd (%r10), %ymm3      # ymm3 = r[i] broadcast to all lanes

    xorl    %eax, %eax              # j = 0

.Lvec:
    cmpq    %r11, %rax
    jae     .Lreduce
    vmovups (%rdx,%rax,8), %ymm4    # ymm4 = A[i][j..j+3]
    vmulpd  (%r9,%rax,8), %ymm4, %ymm5   # A * p[j..j+3]
    vaddpd  %ymm5, %ymm2, %ymm2          # accumulate q[i] partial sum
    vmulpd  %ymm3, %ymm4, %ymm5          # A * r[i]
    vaddpd  (%rcx,%rax,8), %ymm5, %ymm5  # += s[j..j+3]
    vmovups %ymm5, (%rcx,%rax,8)         # s[j..j+3] = result
    addq    $4, %rax
    jmp     .Lvec

.Lreduce:
    # horizontal sum of the 4 lanes of ymm2 into xmm2 lane 0
    vextractf128 $1, %ymm2, %xmm4
    vaddpd   %xmm4, %xmm2, %xmm2         # [s0+s2, s1+s3]
    vunpckhpd %xmm2, %xmm2, %xmm4        # [s1+s3, s1+s3]
    vaddsd   %xmm4, %xmm2, %xmm2         # total in lane 0

.Lscal:
    cmpq    %rdi, %rax
    jae     .Lstore_q
    vmovsd  (%rdx,%rax,8), %xmm4         # A[i][j]
    vmulsd  (%r9,%rax,8), %xmm4, %xmm4   # A[i][j] * p[j]
    vaddsd  %xmm4, %xmm2, %xmm2          # accumulate q[i] partial sum
    vmovsd  (%rdx,%rax,8), %xmm5         # A[i][j]
    vmulsd  %xmm3, %xmm5, %xmm5          # A[i][j] * r[i]
    vaddsd  (%rcx,%rax,8), %xmm5, %xmm5  # += s[j]
    vmovsd  %xmm5, (%rcx,%rax,8)         # s[j] = result
    incq    %rax
    jmp     .Lscal

.Lstore_q:
    vmovsd  %xmm2, (%r8)                 # q[i] = sum
    movq    %rdi, %rax
    shlq    $3, %rax                     # 8*m bytes per row
    addq    %rax, %rdx                   # advance A to next row
    addq    $8, %r10                     # advance r
    addq    $8, %r8                      # advance q
    decq    %rsi
    jnz     .Lrow

    vzeroupper
    ret
    .size bicg, .-bicg
