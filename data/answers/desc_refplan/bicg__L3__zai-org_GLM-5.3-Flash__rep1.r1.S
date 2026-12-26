    .text
    .globl bicg
    .type bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# System V args: m = rdi, n = rsx? -> rsi, A = rdx, s = rcx, q = r8, p = r9,
#                r = stack arg at 8(%rsp)
#
# Register roles inside the routine:
#   rdi = m (column count)
#   rsi = remaining rows
#   rdx = pointer to current row of A (advances by 8*m bytes per row)
#   rcx = s (accumulates A^T * r)
#   r8  = q (one scalar written per row)
#   r9  = p
#   r10 = r (advances by 8 bytes per row)
#   r11 = m & ~3 (vector part bound)
#   rax = column index j
#   ymm2 = dot product accumulator (row . p)
#   ymm3 = r[i] broadcast in all lanes
#   ymm0/ymm1/ymm4/ymm5 = temporaries

bicg:
    movq    8(%rsp), %r10          # r (7th argument)
    movq    %rdi, %r11
    andq    $-4, %r11              # r11 = m & -4

    # ---- 1. clear s (initial contents undefined) ----
    vpxor   %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax
.Lzero_vec:
    cmpq    %r11, %rax             # while (j < (m & ~3))
    jae     .Lzero_tail
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lzero_vec
.Lzero_tail:
    cmpq    %rdi, %rax             # while (j < m)
    jae     .Lrow_loop
    movq    $0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lzero_tail

    # ---- 2. main loop over the n rows of A ----
.Lrow_loop:
    vxorpd  %ymm2, %ymm2, %ymm2    # sum = 0
    vbroadcastsd (%r10), %ymm3     # all lanes = r[i]
    xorl    %eax, %eax             # j = 0

.Lvec_loop:
    cmpq    %r11, %rax             # while (j < (m & ~3))
    jae     .Lreduce
    vmovupd (%rdx,%rax,8), %ymm0   # A[i][j..j+3]
    vmulpd  (%r9,%rax,8), %ymm0, %ymm4   # A * p[j..j+3]
    vaddpd  %ymm4, %ymm2, %ymm2    # accumulate row . p
    vmulpd  %ymm3, %ymm0, %ymm4    # A * r[i]
    vaddpd  (%rcx,%rax,8), %ymm4, %ymm5
    vmovupd %ymm5, (%rcx,%rax,8)   # s[j..j+3] += A * r[i]
    addq    $4, %rax
    jmp     .Lvec_loop

.Lreduce:
    vextractf128 $1, %ymm2, %xmm0  # reduce ymm2 to a scalar in xmm2
    vaddpd  %xmm0, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2

.Lscalar_loop:
    cmpq    %rdi, %rax             # while (j < m)
    jae     .Lrow_end
    vmovsd  (%rdx,%rax,8), %xmm1   # a = A[i][j]
    vmulsd  (%r9,%rax,8), %xmm1, %xmm4   # a * p[j]
    vaddsd  %xmm4, %xmm2, %xmm2    # sum += a * p[j]
    vmulsd  %xmm3, %xmm1, %xmm1    # a * r[i]  (from fresh load of a)
    vaddsd  (%rcx,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rcx,%rax,8)   # s[j] += a * r[i]
    incq    %rax
    jmp     .Lscalar_loop

.Lrow_end:
    vmovsd  %xmm2, (%r8)           # q[i] = sum
    addq    $8, %r10               # next r element
    addq    $8, %r8                # next q element
    leaq    (%rdx,%rdi,8), %rdx    # next row of A
    decq    %rsi
    jne     .Lrow_loop

    vzeroupper
    ret

    .size bicg, .-bicg
