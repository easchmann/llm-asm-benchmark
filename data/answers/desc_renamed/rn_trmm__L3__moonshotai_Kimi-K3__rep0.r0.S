# tri_left_apply:  X := factor * (L^T X)
#
#   void tri_left_apply(double *X, long cols, const double *L,
#                       double factor, long dim)
#
# System V ABI:  rdi = X, rsi = cols, rdx = L, xmm0 = factor, rcx = dim
#
# L is unit lower triangular, column-major, so
#       (L^T X)[i,j] = X[i,j] + sum_{k=i+1..dim-1} L[k,i] * X[k,j].
# Each column of X is processed from the top row downward; row i reads only
# rows k > i, which have not been modified yet, so the update is in place.
# The inner sum is a dot product of two contiguous runs:
#   L column i below the diagonal (ends at L + (i+1)*dim)  and
#   the tail of the X column           (ends at x + dim),
# walked with one negative byte index from those end pointers.

    .text
    .globl tri_left_apply
    .type  tri_left_apply, @function

tri_left_apply:
    mov     %rdi, %r8               # r8 = base of current X column
.Lcol_loop:
    lea     (%r8,%rcx,8), %r9       # r9  = r8 + dim*8   (end of this X column)
    lea     (%rdx,%rcx,8), %r11     # r11 = L  + dim*8   (end ptr of L col 0)
    xor     %r10d, %r10d            # i = 0
.Lrow_loop:
    mov     %r10, %rax              # rax = (i+1-dim)*8: negative byte offset of
    inc     %rax                    # the first dot-product element from the
    sub     %rcx, %rax              # end pointers (n = dim-1-i elements)
    shl     $3, %rax
    vxorpd  %ymm1, %ymm1, %ymm1     # four dot-product accumulators
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4
    cmp     $-128, %rax
    jg      1f
2:                                  # main loop: 16 doubles per iteration
    vmovupd (%r11,%rax), %ymm5
    vmulpd  (%r9,%rax), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    vmovupd 32(%r11,%rax), %ymm6
    vmulpd  32(%r9,%rax), %ymm6, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2
    vmovupd 64(%r11,%rax), %ymm7
    vmulpd  64(%r9,%rax), %ymm7, %ymm7
    vaddpd  %ymm7, %ymm3, %ymm3
    vmovupd 96(%r11,%rax), %ymm8
    vmulpd  96(%r9,%rax), %ymm8, %ymm8
    vaddpd  %ymm8, %ymm4, %ymm4
    add     $128, %rax
    cmp     $-128, %rax
    jle     2b
1:
    cmp     $-32, %rax
    jg      3f
4:                                  # 4 doubles per iteration
    vmovupd (%r11,%rax), %ymm5
    vmulpd  (%r9,%rax), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    add     $32, %rax
    cmp     $-32, %rax
    jle     4b
3:                                  # reduce the accumulators to one scalar
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vextractf128 $1, %ymm1, %xmm5
    vaddpd  %xmm5, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1
    test    %rax, %rax              # remaining 0..3 doubles
    jz      5f
6:
    vmovsd  (%r11,%rax), %xmm5
    vmulsd  (%r9,%rax), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1
    add     $8, %rax
    test    %rax, %rax
    jnz     6b
5:                                  # X[i] = factor * (X[i] + dot)
    vmovsd  (%r8,%r10,8), %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%r10,8)
    inc     %r10
    lea     (%r11,%rcx,8), %r11     # end ptr of next column of L
    cmp     %rcx, %r10
    jl      .Lrow_loop
    lea     (%r8,%rcx,8), %r8       # next column of X
    dec     %rsi
    jnz     .Lcol_loop
    vzeroupper
    ret
    .size tri_left_apply, .-tri_left_apply
    .section .note.GNU-stack,"",@progbits
