# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp)
#
# y = A^T * (A * x);  tmp holds the intermediate result A * x.
# GNU assembler, AT&T syntax, System V ABI, Linux x86-64.
# Uses only AVX (256-bit) instructions: no AVX-512, no FMA.
# The broadcast of the intermediate scalar is done with plain AVX
# loads/inserts instead of vbroadcastsd-from-memory, whose encoding
# is AVX2/EVEX and can fault on machines without AVX2.

    .text
    .globl atax
    .type  atax, @function
    .p2align 4
atax:
# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp (all caller-saved)

    mov    %rsi, %r11
    and    $-4, %r11               # r11 = n & ~3, end of the vector part

    # ---- clear y (initial contents undefined) ----
    vxorpd %ymm0, %ymm0, %ymm0
    xor    %r10, %r10
.Lclear_vec:
    cmp    %r11, %r10
    jae    .Lclear_tail
    vmovups %ymm0, (%r8,%r10,8)
    add    $4, %r10
    jmp    .Lclear_vec
.Lclear_tail:
    cmp    %rsi, %r10
    jae    .Lclear_done
    vmovsd %xmm0, (%r8,%r10,8)
    inc    %r10
    jmp    .Lclear_tail
.Lclear_done:

    # ---- row loop, m iterations ----
    # rdx = A + 8*n*i (current row), r9 = tmp + 8*i (slot for this row)
.Lrow:
    # (a) s = sum_j A[i][j] * x[j]
    vxorpd %ymm1, %ymm1, %ymm1
    xor    %r10, %r10
.Ldot_vec:
    cmp    %r11, %r10
    jae    .Ldot_reduce
    vmovupd (%rdx,%r10,8), %ymm2        # A[i][j..j+3]
    vmulpd (%rcx,%r10,8), %ymm2, %ymm2  # * x[j..j+3]
    vaddpd %ymm2, %ymm1, %ymm1
    add    $4, %r10
    jmp    .Ldot_vec
.Ldot_reduce:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1          # fold upper 128 bits into lower
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1          # scalar sum in xmm1
.Ldot_scal:
    cmp    %rsi, %r10
    jae    .Ldot_done
    vmovsd (%rdx,%r10,8), %xmm2
    vmulsd (%rcx,%r10,8), %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    inc    %r10
    jmp    .Ldot_scal
.Ldot_done:
    vmovsd %xmm1, (%r9)                 # tmp[i] = s

    # broadcast s into all four lanes of ymm4 (AVX1 only)
    vmovddup %xmm1, %xmm5               # xmm5 = {s, s}
    vxorpd   %ymm4, %ymm4, %ymm4
    vinsertf128 $0, %xmm5, %ymm4, %ymm4 # ymm4 = {s, s, 0, 0}
    vinsertf128 $1, %xmm5, %ymm4, %ymm4 # ymm4 = {s, s, s, s}

    # (c) y[j] += A[i][j] * s for all j
    xor    %r10, %r10
.Lup_vec:
    cmp    %r11, %r10
    jae    .Lup_tail
    vmulpd (%rdx,%r10,8), %ymm4, %ymm2  # A[i][j..j+3] * s
    vaddpd (%r8,%r10,8), %ymm2, %ymm2   # += y[j..j+3]
    vmovupd %ymm2, (%r8,%r10,8)
    add    $4, %r10
    jmp    .Lup_vec
.Lup_tail:
    cmp    %rsi, %r10
    jae    .Lup_done
    vmulsd (%rdx,%r10,8), %xmm4, %xmm2  # A[i][j] * s
    vaddsd (%r8,%r10,8), %xmm2, %xmm2   # += y[j]
    vmovsd %xmm2, (%r8,%r10,8)
    inc    %r10
    jmp    .Lup_tail
.Lup_done:

    # advance to next row and next tmp slot
    lea    (%rdx,%rsi,8), %rdx
    add    $8, %r9
    dec    %rdi
    jne    .Lrow

    vzeroupper
    ret
    .size atax, .-atax
