    .text
    .globl  fwd_bwd_apply
    .type   fwd_bwd_apply, @function

# void fwd_bwd_apply(const double *w, double *g, const double *M, long cols,
#                    double *h, const double *z, long rows)
#
# System V AMD64 argument registers:
#   rdi = w, rsi = g, rdx = M, rcx = cols, r8 = h, r9 = z, [rsp+8] = rows
#
# Register allocation after the prologue:
#   r12 = w, r13 = g, r14 = M, r15 = cols, rbx = h, rbp = z, r11 = rows
#   r9  = current column pointer, r10 = column index j
#   rax = row index i, rcx = vector loop limit
#
# M is column-major: M(i,j) = M[j*rows + i].

fwd_bwd_apply:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    56(%rsp), %r11          # rows (7th argument: 48 bytes of pushes + 8)

    movq    %rdi, %r12              # w
    movq    %rsi, %r13              # g
    movq    %rdx, %r14              # M
    movq    %rcx, %r15              # cols
    movq    %r8,  %rbx              # h
    movq    %r9,  %rbp              # z

# ----------------------------------------------------------------------
# g = M * w :  g(:) = sum_j M(:,j) * w(j)
# ----------------------------------------------------------------------

    # Zero g (it is output-only, contents undefined on entry).
    vxorpd  %ymm8, %ymm8, %ymm8
    xorq    %rax, %rax              # i = 0
    movq    %r11, %rcx
    andq    $-4, %rcx               # limit = rows & ~3
.Lzg_vec:
    cmpq    %rcx, %rax
    jae     .Lzg_tail
    vmovupd %ymm8, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lzg_vec
.Lzg_tail:
    cmpq    %r11, %rax
    jae     .Lzg_done
    vmovsd  %xmm8, (%r13,%rax,8)
    incq    %rax
    jmp     .Lzg_tail
.Lzg_done:

    # Accumulate column by column: g(:) += M(:,j) * w(j)
    xorq    %r10, %r10              # j = 0
    movq    %r14, %r9              # column pointer = M
.Lg_col:
    cmpq    %r15, %r10
    jae     .Lg_done
    vbroadcastsd (%r12,%r10,8), %ymm1   # ymm1 = w(j) in all lanes (AVX2)
    xorq    %rax, %rax              # i = 0
    movq    %r11, %rcx
    andq    $-8, %rcx               # limit for the 8-wide main loop
.Lg_8:
    cmpq    %rcx, %rax
    jae     .Lg_4setup
    vmovupd (%r9,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%r13,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)
    vmovupd 32(%r9,%rax,8), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  32(%r13,%rax,8), %ymm3, %ymm3
    vmovupd %ymm3, 32(%r13,%rax,8)
    addq    $8, %rax
    jmp     .Lg_8
.Lg_4setup:
    movq    %r11, %rcx
    andq    $-4, %rcx               # limit for the 4-wide loop
.Lg_4:
    cmpq    %rcx, %rax
    jae     .Lg_tail
    vmovupd (%r9,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%r13,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lg_4
.Lg_tail:
    cmpq    %r11, %rax
    jae     .Lg_next
    vmovsd  (%r9,%rax,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r13,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%rax,8)
    incq    %rax
    jmp     .Lg_tail
.Lg_next:
    leaq    (%r9,%r11,8), %r9       # advance to next column
    incq    %r10
    jmp     .Lg_col
.Lg_done:

# ----------------------------------------------------------------------
# h = M^T * z :  h(j) = dot(M(:,j), z)
# ----------------------------------------------------------------------

    xorq    %r10, %r10              # j = 0
    movq    %r14, %r9              # column pointer = M
.Lh_col:
    cmpq    %r15, %r10
    jae     .Lh_done
    vxorpd  %ymm4, %ymm4, %ymm4     # four independent partial-sum accumulators
    vxorpd  %ymm5, %ymm5, %ymm5
    vxorpd  %ymm6, %ymm6, %ymm6
    vxorpd  %ymm7, %ymm7, %ymm7
    xorq    %rax, %rax              # i = 0
    movq    %r11, %rcx
    andq    $-16, %rcx              # limit for the 16-wide main loop
.Lh_16:
    cmpq    %rcx, %rax
    jae     .Lh_4setup
    vmovupd (%r9,%rax,8), %ymm0
    vmulpd  (%rbp,%rax,8), %ymm0, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm4
    vmovupd 32(%r9,%rax,8), %ymm1
    vmulpd  32(%rbp,%rax,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm5, %ymm5
    vmovupd 64(%r9,%rax,8), %ymm2
    vmulpd  64(%rbp,%rax,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm6, %ymm6
    vmovupd 96(%r9,%rax,8), %ymm3
    vmulpd  96(%rbp,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm7, %ymm7
    addq    $16, %rax
    jmp     .Lh_16
.Lh_4setup:
    movq    %r11, %rcx
    andq    $-4, %rcx               # limit for the 4-wide loop
.Lh_4:
    cmpq    %rcx, %rax
    jae     .Lh_tail
    vmovupd (%r9,%rax,8), %ymm0
    vmulpd  (%rbp,%rax,8), %ymm0, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm4
    addq    $4, %rax
    jmp     .Lh_4
.Lh_tail:
    vaddpd  %ymm5, %ymm4, %ymm4     # fold the four accumulators into ymm4
    vaddpd  %ymm7, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4
    vxorpd  %xmm0, %xmm0, %xmm0     # scalar remainder accumulator
.Lh_1:
    cmpq    %r11, %rax
    jae     .Lh_sum
    vmovsd  (%r9,%rax,8), %xmm1
    vmulsd  (%rbp,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .Lh_1
.Lh_sum:
    # Horizontal sum of ymm4 plus scalar remainder xmm0.
    vextractf128 $1, %ymm4, %xmm5   # xmm5 = high half of ymm4
    vaddpd  %xmm5, %xmm4, %xmm4     # [x0+x2, x1+x3]
    vunpckhpd %xmm4, %xmm4, %xmm5   # xmm5[0] = x1+x3
    vaddsd  %xmm5, %xmm4, %xmm4     # sum of the four lanes
    vaddsd  %xmm0, %xmm4, %xmm4     # plus the scalar tail
    vmovsd  %xmm4, (%rbx,%r10,8)    # h(j)
    leaq    (%r9,%r11,8), %r9       # advance to next column
    incq    %r10
    jmp     .Lh_col
.Lh_done:

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   fwd_bwd_apply, .-fwd_bwd_apply

    .section .note.GNU-stack,"",@progbits
