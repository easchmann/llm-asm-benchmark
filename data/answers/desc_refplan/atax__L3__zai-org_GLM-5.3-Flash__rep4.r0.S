# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# y = A^T * (A * x);  tmp holds the intermediate result A*x.
# GNU assembler, AT&T syntax, System V ABI, AVX (256-bit), no AVX-512, no FMA.

    .text
    .globl atax
    .type  atax, @function
atax:
# m  = %rdi
# n  = %rsi
# A  = %rdx
# x  = %rcx
# y  = %r8
# tmp= %r9
    mov    %rsi, %r11
    and    $-4, %r11               # r11 = n & ~3  (end of the vector part)

    # ---- clear y (its initial contents are undefined) ----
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

    # ---- row loop: i = 0 .. m-1 ----
.Lrow:
    # (a) dot product  s = sum_j A[i][j] * x[j]
    vxorpd %ymm1, %ymm1, %ymm1      # accumulator, four lanes
    xor    %r10, %r10
.Ldot_vec:
    cmp    %r11, %r10
    jae    .Ldot_reduce
    vmovupd (%rdx,%r10,8), %ymm2
    vmovupd (%rcx,%r10,8), %ymm3
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    add    $4, %r10
    jmp    .Ldot_vec
.Ldot_reduce:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1      # fold upper 128 bits into lower
    vunpckhpd %xmm1, %xmm1, %xmm2   # lane 1 into lane 0 position
    vaddsd %xmm2, %xmm1, %xmm1      # fold last lane -> scalar sum in xmm1
.Ldot_scal:
    cmp    %rsi, %r10
    jae    .Ldot_done
    vmovsd (%rdx,%r10,8), %xmm2
    vmulsd (%rcx,%r10,8), %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    inc    %r10
    jmp    .Ldot_scal
.Ldot_done:
    vmovsd %xmm1, (%r9)             # tmp[i] = s

    # (c) y[j] += A[i][j] * s   for all j
    vbroadcastsd (%r9), %ymm4       # broadcast tmp[i] (AVX1 memory form)
    xor    %r10, %r10
.Lup_vec:
    cmp    %r11, %r10
    jae    .Lup_tail
    vmovupd (%rdx,%r10,8), %ymm2
    vmulpd %ymm4, %ymm2, %ymm2
    vmovupd (%r8,%r10,8), %ymm3
    vaddpd %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%r10,8)
    add    $4, %r10
    jmp    .Lup_vec
.Lup_tail:
    cmp    %rsi, %r10
    jae    .Lup_done
.Lup_scal:
    vmovsd (%rdx,%r10,8), %xmm2
    vmulsd %xmm4, %xmm2, %xmm2
    vaddsd (%r8,%r10,8), %xmm2, %xmm3
    vmovsd %xmm3, (%r8,%r10,8)
    inc    %r10
    jmp    .Lup_scal
.Lup_done:

    # advance: row pointer += 8*n bytes, tmp pointer += 8 bytes, one fewer row
    lea    (%rdx,%rsi,8), %rdx
    add    $8, %r9
    dec    %rdi
    jne    .Lrow

    vzeroupper
    ret
    .size atax, .-atax
