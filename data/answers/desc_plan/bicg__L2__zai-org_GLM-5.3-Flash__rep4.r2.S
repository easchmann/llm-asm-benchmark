# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# Computes s = A^T r (m elements) and q = A p (n elements),
# where A is an n x m row-major matrix.
#
# Strategy: row-wise accumulation.
#   Phase 0: zero s[0..m-1].
#   Phase 1: for each row i in 0..n-1:
#     (a) q[i] = dot(A row i, p)
#     (b) s[j] += r[i] * A[i][j]  for j in 0..m-1
#
# Uses AVX (256-bit) vector loops plus scalar tails for m % 4 elements.
# GNU assembler, AT&T syntax, System V AMD64 ABI, Linux.

    .text
    .globl bicg
    .type  bicg, @function
bicg:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Arguments:
    #   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p,
    #   r (7th arg) at 8(%rsp) on entry -> 48(%rsp) after 5 pushes.
    mov  48(%rsp), %rbx        # rbx = r (base pointer)
    mov  %rcx, %r14            # r14 = s (base pointer)
    mov  %r8,  %r15            # r15 = q write cursor
    xor  %r12, %r12            # r12 = i (row counter) = 0

# ------------------------------------------------------------------
# Phase 0: zero s[0..m-1]
# ------------------------------------------------------------------
    # vector part: m/4 blocks of 4 doubles
    mov  %rdi, %r10
    shr  $2, %r10              # r10 = m >> 2
    vxorpd %ymm1, %ymm1, %ymm1
    mov  %r14, %rcx            # rcx = s cursor
    test %r10, %r10
    jz   .Lzero_tail
.Lzero_vec:
    vmovupd %ymm1, (%rcx)
    add  $32, %rcx
    dec  %r10
    jnz  .Lzero_vec
.Lzero_tail:
    # scalar part: m & 3 doubles
    mov  %rdi, %r11
    and  $3, %r11
    test %r11, %r11
    jz   .Lrow_loop
    vxorpd %xmm1, %xmm1, %xmm1
.Lzero_scalar:
    vmovsd %xmm1, (%rcx)
    add  $8, %rcx
    dec  %r11
    jnz  .Lzero_scalar

# ------------------------------------------------------------------
# Phase 1: outer loop over rows; rdx = base of current A row
# ------------------------------------------------------------------
.Lrow_loop:
    # ---------------- (a) q[i] = dot(A row i, p) ----------------
    mov  %rdx, %r13            # r13 = A cursor within row
    mov  %r9,  %rax            # rax = p cursor
    vxorpd %ymm2, %ymm2, %ymm2 # vector accumulator = 0
    mov  %rdi, %r10
    shr  $2, %r10              # r10 = m >> 2
    test %r10, %r10
    jz   .Ldot_tail_setup
.Ldot_vec:
    vmovupd (%r13), %ymm1      # A block
    vmovupd (%rax), %ymm3      # p block
    vmulpd %ymm3, %ymm1, %ymm1
    vaddpd %ymm1, %ymm2, %ymm2
    add  $32, %r13
    add  $32, %rax
    dec  %r10
    jnz  .Ldot_vec
.Ldot_tail_setup:
    mov  %rdi, %r11
    and  $3, %r11
    test %r11, %r11
    jz   .Ldot_hadd
    # NOTE: the scalar tail must NOT accumulate into xmm2 (the low
    # lanes of ymm2): VEX-128 ops zero the upper bits of their
    # destination, which would destroy lanes 1-3 of the vector
    # accumulator. Use a separate accumulator xmm4 instead.
    vxorpd %xmm4, %xmm4, %xmm4 # scalar tail accumulator = 0
.Ldot_scalar:
    vmovsd (%r13), %xmm1
    vmovsd (%rax), %xmm3
    vmulsd %xmm3, %xmm1, %xmm1
    vaddsd %xmm1, %xmm4, %xmm4
    add  $8, %r13
    add  $8, %rax
    dec  %r11
    jnz  .Ldot_scalar
.Ldot_hadd:
    # horizontal reduction of ymm2 (4 doubles) to xmm0 low lane
    vextractf128 $1, %ymm2, %xmm1
    vaddpd %xmm1, %xmm2, %xmm0   # lane0 = a0+a2, lane1 = a1+a3
    vhaddpd %xmm0, %xmm0, %xmm0  # lane0 = vector-part total
    # r11 is now 0 whether or not the tail ran, so re-derive the
    # tail count from m to decide whether to merge xmm4 in.
    mov  %rdi, %r11
    and  $3, %r11
    test %r11, %r11
    jz   .Ldot_store
    vaddsd %xmm4, %xmm0, %xmm0   # add the scalar-tail partial sum
.Ldot_store:
    vmovsd %xmm0, (%r15)         # q[i] = sum
    add  $8, %r15

    # ---------------- (b) s += r[i] * A row i ----------------
    vmovsd (%rbx,%r12,8), %xmm0  # xmm0 = r[i]
    vbroadcastsd %xmm0, %ymm0    # ymm0 = { r[i], r[i], r[i], r[i] }
    mov  %r14, %rcx              # rcx = s cursor
    mov  %rdx, %r13              # r13 = A cursor within row
    mov  %rdi, %r10
    shr  $2, %r10
    test %r10, %r10
    jz   .Lupd_tail
.Lupd_vec:
    vmovupd (%r13), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%rcx), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rcx)
    add  $32, %r13
    add  $32, %rcx
    dec  %r10
    jnz  .Lupd_vec
.Lupd_tail:
    mov  %rdi, %r11
    and  $3, %r11
    test %r11, %r11
    jz   .Lnext_row
.Lupd_scalar:
    vmovsd (%r13), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd (%rcx), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%rcx)
    add  $8, %r13
    add  $8, %rcx
    dec  %r11
    jnz  .Lupd_scalar

.Lnext_row:
    lea  (%rdx,%rdi,8), %rdx     # advance A to next row base (rdx += m*8)
    inc  %r12
    cmp  %rsi, %r12
    jne  .Lrow_loop

    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret
    .size bicg, .-bicg
