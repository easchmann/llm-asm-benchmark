# void bicg(long m, long n, const double *A, double *s, double *q,
#            const double *p, const double *r)
#
# Computes:
#   q[i] = sum_j A[i][j] * p[j]          (i = 0..n-1)
#   s[j] = sum_i A[i][j] * r[i]          (j = 0..m-1)
#
# A is n x m, row-major: A[i*m + j].
#
# GNU as, AT&T syntax, System V AMD64 ABI.
# Uses AVX/AVX2 (no AVX-512, no FMA-3 dependency beyond AVX2).

    .text
    .globl  bicg
    .type   bicg, @function

# Register allocation (System V):
#   rdi = m
#   rsi = n
#   rdx = A
#   rcx = s
#   r8  = q
#   r9  = p
#   [rsp+40] = r   (7th argument, after return address and 4 pushed regs)
#
# Internals:
#   rbx = pointer to current row of A (advances one row per iteration)
#   r12 = pointer to current element of r
#   r13 = pointer into p
#   r14 = pointer into s
#   ymm4 = 4-wide accumulator for q[i]
#   ymm5 = broadcast of r[i]
#   xmm6 = scalar r[i]
#   xmm7 = scalar accumulator for tail part of q[i]
bicg:
    push    rbx
    push    r12
    push    r13
    push    r14

    # ------------------------------------------------------------------
    # Zero s[0 .. m-1] (output only, undefined contents).
    # ------------------------------------------------------------------
    vxorpd  ymm0, ymm0, ymm0        # all-zero vector
    mov     r14, rcx                # s
    mov     rax, rdi                # m
    shr     rax, $2                 # number of 4-double blocks
    test    rax, rax
    jz      .Lzero_tail
.Lzero_vec:
    vmovupd [r14], ymm0
    add     r14, $32
    dec     rax
    jnz     .Lzero_vec
.Lzero_tail:
    mov     rax, rdi
    and     rax, $3                 # m % 4 remaining doubles
    jz      .Lzero_done
    xor     r10d, r10d
.Lzero_tail_loop:
    mov     [r14], r10              # store 8-byte zero
    add     r14, $8
    dec     rax
    jnz     .Lzero_tail_loop
.Lzero_done:

    # ------------------------------------------------------------------
    # Set up row loop.
    # ------------------------------------------------------------------
    mov     rbx, rdx                # A (current row pointer)
    mov     r12, [rsp+40]           # r
    # rdi = m, rsi = n, rcx = s, r8 = q, r9 = p (unchanged)

.Lrow_loop:
    # r_i = r[i]
    vmovsd  xmm6, [r12]
    vbroadcastsd ymm5, xmm6

    vxorpd  ymm4, ymm4, ymm4        # 4-wide accumulator for q[i]
    vpxor   xmm7, xmm7, xmm7        # scalar tail accumulator for q[i]

    # ------------------------------------------------------------------
    # Vector part: j blocks of 4 doubles.
    #   acc4 += A[i][j..j+3] * p[j..j+3]
    #   s[j..j+3] += A[i][j..j+3] * r_i
    # ------------------------------------------------------------------
    mov     rax, rdi                # m
    shr     rax, $2
    test    rax, rax
    jz      .Ltail
    mov     r13, r9                 # p
    mov     r14, rcx                # s
.Lj_vec:
    vmovupd ymm0, [rbx]             # A[i][j..j+3]
    vmovupd ymm1, [r13]             # p[j..j+3]
    vmulpd  ymm2, ymm0, ymm1
    vaddpd  ymm4, ymm4, ymm2        # q accumulator
    vmulpd  ymm2, ymm0, ymm5        # A[i][j..j+3] * r_i
    vmovupd ymm1, [r14]             # s[j..j+3]
    vaddpd  ymm1, ymm1, ymm2
    vmovupd [r14], ymm1
    add     rbx, $32
    add     r13, $32
    add     r14, $32
    dec     rax
    jnz     .Lj_vec

    # ------------------------------------------------------------------
    # Scalar tail: m % 4 remaining columns.
    # ------------------------------------------------------------------
.Ltail:
    mov     rdx, rdi
    and     rdx, $3
    jz      .Lrow_end
.Lj_tail:
    vmovsd  xmm0, [rbx]             # A[i][j]
    vmovsd  xmm1, [r13]             # p[j]
    vmulpd  xmm2, xmm0, xmm1
    vaddsd  xmm7, xmm7, xmm2        # scalar q accumulator
    vmulpd  xmm2, xmm0, xmm6        # A[i][j] * r_i
    vmovsd  xmm1, [r14]             # s[j]
    vaddsd  xmm1, xmm1, xmm2
    vmovsd  [r14], xmm1
    add     rbx, $8
    add     r13, $8
    add     r14, $8
    dec     rdx
    jnz     .Lj_tail

.Lrow_end:
    # ------------------------------------------------------------------
    # q[i] = horizontal sum of ymm4 + scalar tail (xmm7).
    # ------------------------------------------------------------------
    vextractf128 xmm1, ymm4, $1     # high two partial sums
    vaddpd  xmm1, xmm1, xmm4        # lane 0 = s0+s2, lane 1 = s1+s3
    vunpckhpd xmm2, xmm1, xmm1      # xmm2 = s1+s3
    vaddsd  xmm1, xmm1, xmm2
    vaddsd  xmm1, xmm1, xmm7        # add scalar tail
    vmovsd  [r8], xmm1
    add     r8, $8

    # Advance r to next element. rbx already points at the start of the
    # next row of A, since exactly m doubles were consumed this row.
    inc     r12
    dec     rsi
    jnz     .Lrow_loop

    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret

    .size   bicg, .-bicg
