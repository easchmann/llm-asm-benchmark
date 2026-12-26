# void tri_left_apply(double *X, long cols, const double *L,
#                     double factor, long dim)
#
# Computes X := factor * L^T * X, where L is unit lower triangular.
#
#   (L^T X)(i,j) = X(i,j) + sum_{k=i+1}^{dim-1} L(k,i) * X(k,j)
#
# Because row i of the result only depends on rows k >= i of X, processing
# rows top-down (i = 0 .. dim-1) makes the in-place update safe.
#
# For fixed (i, j) the needed L entries L(i+1..dim-1, i) are contiguous
# (column-major), and so are X(i+1..dim-1, j), so each row of a column is a
# contiguous dot product, vectorized 4 doubles at a time (16/iter unrolled).
#
# Arguments (System V AMD64):
#   rdi = X, rsi = cols, rdx = L, xmm0 = factor, rcx = dim

    .text
    .globl  tri_left_apply
    .type   tri_left_apply, @function
tri_left_apply:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14

    mov     %rcx, %r10
    shl     $3, %r10                # r10 = dim * 8 (byte stride of a column)
    lea     8(%r10), %r11           # r11 = (dim+1)*8 (step to next L column's
                                    #        first below-diagonal entry)
    mov     %rdi, %r8               # r8  = &X(0, j), current X column

col_loop:                           # rsi columns remaining
    lea     8(%rdx), %r9            # r9  = &L(1, 0); below-diagonal start of L col i
    xor     %ebx, %ebx              # rbx = i = 0
    lea     -1(%rcx), %r12          # r12 = n = dim-1-i (dot product length)
row_loop:
    lea     8(%r8,%rbx,8), %r14     # r14 = &X(i+1, j)
    mov     %r9, %r13               # r13 = &L(i+1, i)
    mov     %r12, %rax              # rax = elements left in dot product
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm6, %ymm6, %ymm6

dot16:                              # 16 doubles per iteration, 4 accumulators
    cmp     $16, %rax
    jb      dot4_test
    vmovupd (%r13), %ymm2
    vmovupd 32(%r13), %ymm5
    vmovupd 64(%r13), %ymm7
    vmovupd 96(%r13), %ymm8
    vmulpd  (%r14), %ymm2, %ymm2
    vmulpd  32(%r14), %ymm5, %ymm5
    vmulpd  64(%r14), %ymm7, %ymm7
    vmulpd  96(%r14), %ymm8, %ymm8
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm3, %ymm3
    vaddpd  %ymm7, %ymm4, %ymm4
    vaddpd  %ymm8, %ymm6, %ymm6
    add     $128, %r13
    add     $128, %r14
    sub     $16, %rax
    jmp     dot16

dot4_test:                          # then 4 doubles per iteration
    cmp     $4, %rax
    jb      dot_reduce
dot4:
    vmovupd (%r13), %ymm2
    vmulpd  (%r14), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    add     $32, %r13
    add     $32, %r14
    sub     $4, %rax
    cmp     $4, %rax
    jae     dot4

dot_reduce:                         # fold the 4 ymm accumulators to one scalar
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

dot_scalar:                         # remaining 0..3 doubles
    test    %rax, %rax
    jz      dot_done
    vmovsd  (%r13), %xmm2
    vmulsd  (%r14), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    add     $8, %r13
    add     $8, %r14
    dec     %rax
    jmp     dot_scalar

dot_done:
    # X(i,j) = factor * (X(i,j) + dot)
    vaddsd  (%r8,%rbx,8), %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%rbx,8)

    add     %r11, %r9               # next L column's below-diagonal start
    inc     %rbx
    dec     %r12
    cmp     %rbx, %rcx
    jne     row_loop

    add     %r10, %r8               # next X column
    dec     %rsi
    jnz     col_loop

    vzeroupper
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size   tri_left_apply, .-tri_left_apply
    .section .note.GNU-stack,"",@progbits
