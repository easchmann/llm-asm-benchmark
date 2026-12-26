# ----------------------------------------------------------------------
# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# Computes   s = A^T r   (s: length m)      q = A p      (q: length n)
# where A is an n x m row-major matrix: A[i*m + j].
#
# GNU assembler, AT&T syntax, System V AMD64.
# Uses AVX/AVX2 (256-bit FMA3 mul-add) plus VEX-encoded scalar-double
# ops for the tail and the horizontal reduction.  No AVX-512.
#
# NOTE: the s and p pointers are reset to their base at the start of
# every outer (row) iteration, because each row must visit all m
# columns of A and hence all m elements of s and p.  Only the A
# pointer marches forward monotonically (it walks the matrix
# linearly), together with q and r (one element per row).
# ----------------------------------------------------------------------
    .text
    .globl  bicg
    .type   bicg, @function
    .p2align 4
bicg:
    # Only rbx, r14, r15 (callee-saved) are needed; loop scratch lives in
    # the caller-saved rax/r10/r11 and xmm/ymm registers.  3 pushes.
    push    %rbx
    push    %r14
    push    %r15                  # rsp = entry_rsp - 24

    # 7th argument (r) is at 8(%rsp) on entry (above the return address);
    # after the 3 pushes it is at 32(%rsp).
    mov     32(%rsp), %rbx        # rbx -> r[0]

    # Runtime loop bounds from m (rdi).  m >= 1, so  m >> 2  is exact
    # floor division by 4.
    mov     %rdi, %r14
    shr     $2, %r14              # r14 = m/4      (vector blocks per row)
    mov     %rdi, %r15
    and     $3, %r15              # r15 = m mod 4  (scalar tail count)

    # Save base pointers of the per-row-reset streams.
    # rdi is free from here on (m has already been consumed above).
    mov     %rcx, %rdi            # rdi = s base
    mov     %r9,  %rax            # rax = p base

    # ---------------- Phase 0: zero s (s is output-only) ----------------
    # Walk s with scratch pointer r10; rcx (s) itself is left at s[0] so
    # the main loop accumulates in place starting at the first element.
    vxorpd  %ymm0, %ymm0, %ymm0   # ymm0 = 0 (low lane usable as scalar 0)
    mov     %rcx, %r10
    mov     %r14, %r11
    test    %r11, %r11
    jz      .Lztail
.Lzvec:
    vmovupd %ymm0, (%r10)         # 4 zero doubles
    add     $32, %r10
    dec     %r11
    jnz     .Lzvec
.Lztail:
    mov     %r15, %r11
    test    %r11, %r11
    jz      .Lzdone
.Lzsc:
    vmovsd  %xmm0, (%r10)         # one zero double
    add     $8, %r10
    dec     %r11
    jnz     .Lzsc
.Lzdone:

    # --------------------------------------------------------------------
    # Main loop: one iteration per row i = 0 .. n-1.
    #   rdx -> A[i*m]      (A stream, walks the whole matrix linearly)
    #   r9  -> p[0]..      (reset to p base each row)
    #   rcx -> s[0]..      (reset to s base each row)
    #   r8  -> &q[i]       (one store per row)
    #   rbx -> &r[i]       (one broadcast per row)
    # The inner loops advance rdx/r9/rcx by 32 (vector) and 8 (scalar)
    # bytes per element processed, i.e. exactly m*8 bytes per row, so the
    # A pointer never needs an explicit end-of-row fixup.
    # --------------------------------------------------------------------
.Louter:
    vxorpd  %ymm0, %ymm0, %ymm0   # 4-lane q accumulator for this row
    vxorpd  %xmm5, %xmm5, %xmm5   # scalar q accumulator for the tail
    mov     %rdi, %rcx            # rcx -> s[0]      (reset per row)
    mov     %rax, %r9             # r9  -> p[0]      (reset per row)
    vbroadcastsd (%rbx), %ymm2    # ymm2 = r[i] in all lanes
    add     $8, %rbx

    # ---- vector part: j = 0 .. 4*(m/4)-1, blocks of 4 doubles ----
    mov     %r14, %r11
    test    %r11, %r11
    jz      .Ltail
.Lvec:
    vmovupd (%rdx), %ymm1         # ymm1 = A[i*m+j .. j+3]
    vmovupd (%r9),  %ymm3         # ymm3 = p[j .. j+3]
    vfmadd231pd %ymm3, %ymm1, %ymm0   # ymm0 += A * p        (per lane)
    vmovupd (%rcx), %ymm4         # ymm4 = s[j .. j+3]
    vfmadd231pd %ymm2, %ymm1, %ymm4   # ymm4 += A * r[i]   (broadcast)
    vmovupd %ymm4, (%rcx)
    add     $32, %rdx
    add     $32, %r9
    add     $32, %rcx
    dec     %r11
    jnz     .Lvec

    # ---- scalar tail: j = 4*(m/4) .. m-1 (0..3 iterations) ----
    # Note: a dedicated scalar accumulator (xmm5) is used for the q
    # contribution of the tail; writing scalar VEX ops with ymm0 as the
    # destination would zero ymm0's upper 128 bits and destroy the
    # vector partial sums.  ymm0/ymm2 are only ever read here.
.Ltail:
    mov     %r15, %r11
    test    %r11, %r11
    jz      .Lreduce
.Lsc:
    vmovsd  (%rdx), %xmm3         # a     = A[i][j]
    vmovsd  (%r9),  %xmm4         # p[j]
    vmulsd  %xmm4, %xmm3, %xmm4   # a * p[j]
    vaddsd  %xmm4, %xmm5, %xmm5   # scalar q accumulator += a*p[j]
    vmulsd  %xmm2, %xmm3, %xmm6   # a * r[i]   (xmm2 = low lane of ymm2)
    vmovsd  (%rcx), %xmm7         # s[j]
    vaddsd  %xmm6, %xmm7, %xmm7   # s[j] += a * r[i]
    vmovsd  %xmm7, (%rcx)
    add     $8, %rdx
    add     $8, %r9
    add     $8, %rcx
    dec     %r11
    jnz     .Lsc

    # ---- reduce the 4-lane accumulator -> q[i], add tail part, store ----
.Lreduce:
    vextractf128 $1, %ymm0, %xmm1 # xmm1 = (l2, l3)
    vhaddpd %xmm1, %xmm0, %xmm1   # xmm1 = (l0+l1, l2+l3)
    vhaddpd %xmm1, %xmm1, %xmm1   # low lane = l0+l1+l2+l3
    vaddsd  %xmm5, %xmm1, %xmm1   # add scalar-tail contribution
    vmovsd  %xmm1, (%r8)          # q[i] = sum_j A[i][j]*p[j]
    add     $8, %r8

    dec     %rsi                  # n rows remaining
    jnz     .Louter

    # ---------------- Epilogue ----------------
    vzeroupper                   # avoid AVX/SSE transition penalties
    pop     %r15
    pop     %r14
    pop     %rbx
    ret
    .size   bicg, . - bicg
