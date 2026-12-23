# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# Arguments (System V):
#   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r
#
# Register use:
#   rbx = m rounded down to a multiple of 4 (callee-saved, so it is pushed)
#   r10 = r, r11 = row index i, rax = column index j
#   rdx is advanced by one row (m doubles) per iteration.
#   ymm0 = accumulator for q[i], ymm1 = r[i] broadcast to all lanes.
#
# Only SSE2/AVX/AVX2 instructions are used (no FMA, no AVX-512).

    .text
    .globl  bicg
    .type   bicg, @function
bicg:
    movq    8(%rsp), %r10           # r (7th argument), read before the push
    pushq   %rbx

    movq    %rdi, %rbx
    andq    $-4, %rbx               # rbx = m & ~3

    # ---- s[j] = 0 for every j ----
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax
.Lzero_vec:
    cmpq    %rbx, %rax
    jae     .Lzero_tail
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lzero_vec
.Lzero_tail:
    cmpq    %rdi, %rax
    jae     .Lzero_done
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lzero_tail
.Lzero_done:

    # ---- loop over rows ----
    xorl    %r11d, %r11d            # i = 0
.Lrow:
    vbroadcastsd (%r10,%r11,8), %ymm1   # r[i] in all lanes
    vxorpd  %ymm0, %ymm0, %ymm0         # q accumulator = 0
    xorl    %eax, %eax                  # j = 0

    # Vector part: 4 columns per iteration
.Lcol_vec:
    cmpq    %rbx, %rax
    jae     .Lcol_vec_done
    vmovupd (%rdx,%rax,8), %ymm2        # A[i][j..j+3]
    vmulpd  (%r9,%rax,8), %ymm2, %ymm3  # A * p
    vaddpd  %ymm3, %ymm0, %ymm0         # accumulate q[i]
    vmulpd  %ymm1, %ymm2, %ymm3         # r[i] * A
    vaddpd  (%rcx,%rax,8), %ymm3, %ymm3 # + s[j..j+3]
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lcol_vec

.Lcol_vec_done:
    # Horizontal sum of ymm0 into the low lane of xmm0
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    # Scalar tail: remaining 0..3 columns
.Lcol_tail:
    cmpq    %rdi, %rax
    jae     .Lcol_done
    vmovsd  (%rdx,%rax,8), %xmm2        # A[i][j]
    vmulsd  (%r9,%rax,8), %xmm2, %xmm3  # A * p[j]
    vaddsd  %xmm3, %xmm0, %xmm0
    vmulsd  %xmm1, %xmm2, %xmm3         # r[i] * A
    vaddsd  (%rcx,%rax,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lcol_tail

.Lcol_done:
    vmovsd  %xmm0, (%r8,%r11,8)         # q[i] = sum
    leaq    (%rdx,%rdi,8), %rdx         # next row of A
    incq    %r11
    cmpq    %rsi, %r11
    jb      .Lrow

    vzeroupper
    popq    %rbx
    ret
    .size   bicg, .-bicg

    .section .note.GNU-stack,"",@progbits
