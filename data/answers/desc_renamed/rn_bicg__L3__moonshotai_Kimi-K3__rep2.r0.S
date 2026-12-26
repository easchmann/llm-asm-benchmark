    .text
    .globl  fwd_bwd_apply
    .type   fwd_bwd_apply, @function
# void fwd_bwd_apply(const double *w, double *g, const double *M,
#                    long cols, double *h, const double *z, long rows)
# rdi = w, rsi = g, rdx = M, rcx = cols, r8 = h, r9 = z, 8(%rsp) = rows
#
# Single pass over M (column-major). For each column j:
#   g   += M[:,j] * w[j]        (g is zeroed first)
#   h[j] = dot(M[:,j], z)
fwd_bwd_apply:
    movq    8(%rsp), %r10             # rows
    movq    %rcx, %rax
    imulq   %r10, %rax                # cols * rows
    leaq    (%rdx,%rax,8), %rcx       # rcx = end of M
    movq    %r10, %r11
    andq    $-4, %r11                 # rows rounded down to multiple of 4

    # ---- zero g (its initial contents are undefined) ----
    vxorpd  %ymm1, %ymm1, %ymm1
    xorq    %rax, %rax
1:
    cmpq    %r11, %rax
    jae     2f
    vmovupd %ymm1, (%rsi,%rax,8)
    addq    $4, %rax
    jmp     1b
2:
    cmpq    %r10, %rax
    jae     4f
3:
    vmovsd  %xmm1, (%rsi,%rax,8)
    addq    $1, %rax
    cmpq    %r10, %rax
    jb      3b
4:

    # ---- fused pass over the columns of M ----
5:
    cmpq    %rcx, %rdx
    jae     9f                        # no more columns -> done
    vbroadcastsd (%rdi), %ymm0        # ymm0 = w[j]
    vxorpd  %ymm2, %ymm2, %ymm2       # dot-product accumulator
    xorq    %rax, %rax                # i = 0
6:
    cmpq    %r11, %rax
    jae     7f
    vmovupd (%rdx,%rax,8), %ymm1      # M[j*rows + i .. i+3]
    vmulpd  %ymm0, %ymm1, %ymm3
    vaddpd  (%rsi,%rax,8), %ymm3, %ymm3
    vmovupd %ymm3, (%rsi,%rax,8)      # g[i..i+3] += M[..] * w[j]
    vmulpd  (%r9,%rax,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2       # acc += M[..] * z[i..i+3]
    addq    $4, %rax
    jmp     6b
7:
    # horizontal sum of ymm2 into xmm2 (low double)
    vextractf128 $1, %ymm2, %xmm1
    vaddpd  %xmm1, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    # scalar tail for i = rows4 .. rows-1
    cmpq    %r10, %rax
    jae     8f
71:
    vmovsd  (%rdx,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm3
    vaddsd  (%rsi,%rax,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%rsi,%rax,8)      # g[i] += M[i] * w[j]
    vmulsd  (%r9,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2       # acc += M[i] * z[i]
    addq    $1, %rax
    cmpq    %r10, %rax
    jb      71b
8:
    vmovsd  %xmm2, (%r8)              # h[j] = dot result
    addq    $8, %r8
    addq    $8, %rdi                  # next w[j]
    leaq    (%rdx,%r10,8), %rdx       # next column of M
    jmp     5b
9:
    vzeroupper
    ret
    .size   fwd_bwd_apply, .-fwd_bwd_apply
    .section .note.GNU-stack,"",@progbits
