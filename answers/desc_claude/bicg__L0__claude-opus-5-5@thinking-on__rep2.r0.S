# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# System V arguments:
#   rdi = m
#   rsi = n
#   rdx = A
#   rcx = s
#   r8  = q
#   r9  = p
#   8(%rsp) = r
#
# s[j] keeps the reference's per-element order (multiply, then add, no FMA).
# q[i] is summed in four vector lanes plus a scalar tail, so its summation
# order differs from the sequential reference.

    .text
    .globl  bicg
    .type   bicg, @function
bicg:
    movq    8(%rsp), %r10            # r10 = r
    movq    %rdi, %r11
    andq    $-4, %r11                # r11 = m rounded down to a multiple of 4

    # ---- s[0..m) = 0.0 ----
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax
.Lzero_vec:
    cmpq    %r11, %rax
    jae     .Lzero_tail
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lzero_vec
.Lzero_tail:
    cmpq    %rdi, %rax
    jae     .Louter
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lzero_tail

    # ---- one iteration per row i ----
.Louter:
    vbroadcastsd (%r10), %ymm0       # ymm0 = r[i] in all lanes
    vxorpd  %ymm1, %ymm1, %ymm1      # vector accumulator for q[i]
    vxorpd  %xmm5, %xmm5, %xmm5      # scalar accumulator for q[i]
    xorl    %eax, %eax               # j = 0

.Linner_vec:
    cmpq    %r11, %rax
    jae     .Linner_tail
    vmovupd (%rdx,%rax,8), %ymm2     # A[i*m + j .. j+3]
    vmulpd  %ymm0, %ymm2, %ymm3      # r[i] * A
    vaddpd  (%rcx,%rax,8), %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)     # s[j] += r[i] * A
    vmulpd  (%r9,%rax,8), %ymm2, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1      # q accumulator += A * p[j]
    addq    $4, %rax
    jmp     .Linner_vec

.Linner_tail:
    cmpq    %rdi, %rax
    jae     .Linner_done
    vmovsd  (%rdx,%rax,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm3
    vaddsd  (%rcx,%rax,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    vmulsd  (%r9,%rax,8), %xmm2, %xmm4
    vaddsd  %xmm4, %xmm5, %xmm5
    incq    %rax
    jmp     .Linner_tail

.Linner_done:
    # Horizontal sum of ymm1, then add the scalar tail.
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm1
    vmovsd  %xmm1, (%r8)             # q[i]

    addq    $8, %r8                  # next q
    addq    $8, %r10                 # next r
    leaq    (%rdx,%rdi,8), %rdx      # next row of A
    decq    %rsi
    jnz     .Louter

    vzeroupper
    ret
    .size   bicg, .-bicg

    .section .note.GNU-stack,"",@progbits
