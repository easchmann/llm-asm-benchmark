# ----------------------------------------------------------------------
# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# Computes:  s = A^T r   (length m)      q = A p      (length n)
#            A is n x m, row-major: A[i*m + j]
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.
# Uses AVX/AVX2 (incl. FMA3 256-bit mul-add) plus VEX-encoded SSE2-class
# scalar double ops for tails and the horizontal reduction. No AVX-512.
# ----------------------------------------------------------------------
    .text
    .globl  bicg
    .p2align 4
bicg:
    # Prologue: 5 pushes keeps the stack alignment intact (entry rsp % 16 == 8;
    # after 5 pushes rsp % 16 == 0). No calls are made, so alignment is moot,
    # but it costs nothing.
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # 7th argument (r) sits at 8(%rsp) on entry (above the return address);
    # after 5 pushes it is at 48(%rsp).
    mov     48(%rsp), %rbx          # rbx -> r (input vector, length n)

    # Runtime loop bounds from m (rdi). Note m >= 1, so m >> 2 is exact
    # floor division by 4.
    mov     %rdi, %r14
    shr     $2, %r14                # r14 = floor(m/4)  (vector iterations)
    mov     %rdi, %r15
    and     $3, %r15                # r15 = m mod 4     (scalar tail count)

    # ---------------- Phase 0: zero s (s is output-only) ----------------
    # rcx (s) is deliberately NOT advanced here; the scratch pointer r10
    # does the walking so rcx starts at s[0] for the main loop.
    vxorpd  %ymm0, %ymm0, %ymm0     # ymm0 = 0 (also usable as scalar 0.0)
    mov     %rcx, %r10
    mov     %r14, %r11
    test    %r11, %r11
    jz      .Lzero_tail
.Lzero_vec:
    vmovupd %ymm0, (%r10)
    add     $32, %r10
    dec     %r11
    jnz     .Lzero_vec
.Lzero_tail:
    mov     %r15, %r11
    test    %r11, %r11
    jz      .Lzero_done
.Lzero_sc:
    vmovsd  %xmm0, (%r10)           # low lane of the zeroed ymm0 == 0.0
    add     $8, %r10
    dec     %r11
    jnz     .Lzero_sc
.Lzero_done:

    # ---------------- Main loop: one iteration per row i ----------------
    # Register state at loop entry of every iteration:
    #   rdx -> current row start of A,   rcx -> same s offset
    #   r9  -> same p offset,            r8  -> &q[i]
    #   rbx -> &r[i],                    rsi = rows remaining
    #
    # NOTE: the inner loops previously advanced the pointers by 32 bytes per
    # vector iteration and 8 bytes per scalar iteration is exactly 8*m bytes
    # per row.  The plan's extra "+= row stride" at the end of each outer
    # iteration was a mistake (it would double-advance); it is therefore
    # omitted here.  Subtracting nothing else, each stream advances exactly
    # one row per outer iteration:  32*floor(m/4) + 8*(m mod 4) == 8*m.
.Louter:
    vxorpd  %ymm0, %ymm0, %ymm0     # fresh 4-lane q accumulator per row
    vbroadcastsd (%rbx), %ymm2      # ymm2 = r[i] in all lanes
    add     $8, %rbx

    # ---- vector part: j = 0 .. 4*floor(m/4)-1, blocks of 4 doubles ----
    mov     %r14, %r11
    test    %r11, %r11
    jz      .Ltail
.Lvec:
    vmovupd (%rdx), %ymm1           # ymm1 = A[i*m+j .. j+3]
    vmovupd (%r9),  %ymm3           # ymm3 = p[j .. j+3]
    vfmadd231pd %ymm3, %ymm1, %ymm0 # qacc += A * p      (per-lane)
    vmovupd (%rcx), %ymm4           # ymm4 = s[j .. j+3]
    vfmadd231pd %ymm2, %ymm1, %ymm4 # ymm4 += A * r[i]   (r[i] broadcast)
    vmovupd %ymm4, (%rcx)
    add     $32, %rdx
    add     $32, %r9
    add     $32, %rcx
    dec     %r11
    jnz     .Lvec

    # ---- scalar tail: j = 4*floor(m/4) .. m-1 (0..3 iterations) ----
    mov     %r15, %r11
    test    %r11, %r11
    jz      .Lreduce
.Lsc:
    vmovsd  (%rdx), %xmm3           # A element
    vmovsd  (%r9),  %xmm5           # p element
    vmulsd  %xmm5, %xmm3, %xmm3     # A * p
    vaddsd  %xmm3, %xmm0, %xmm0     # fold into low lane of q accumulator
    vmulsd  %xmm2, %xmm3, %xmm6     # A * r[i]  (low lane of ymm2 == r[i])
    vmovsd  (%rcx), %xmm4           # s element
    vaddsd  %xmm6, %xmm4, %xmm4     # s += A * r[i]
    vmovsd  %xmm4, (%rcx)
    add     $8, %rdx
    add     $8, %r9
    add     $8, %rcx
    dec     %r11
    jnz     .Lsc

    # ---- reduce 4-lane accumulator -> q[i], store, advance to next row ----
.Lreduce:
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = (l2, l3)
    vaddpd  %xmm0, %xmm1, %xmm1     # xmm1 = (l0+l2, l1+l3)
    vunpckhpd %xmm1, %xmm1, %xmm1   # both lanes = l1+l3
    vaddsd  %xmm1, %xmm1, %xmm1     # l0+l1+l2+l3
    vmovsd  %xmm1, (%r8)            # q[i] = partial dot product
    add     $8, %r8

    dec     %rsi
    jnz     .Louter

    # ---------------- Epilogue ----------------
    vzeroupper                      # avoid AVX/SSE transition penalties
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
