/*
 * long cholesky(long n, double *A)
 *
 * In-place Cholesky factorization of an n x n matrix stored row-major.
 * Only the lower triangle (including the diagonal) is read/written.
 * Returns 0 on success, or j+1 if a non-positive diagonal pivot is
 * encountered at column j.
 *
 * Uses AVX (256-bit) vectorization for the dot products over k,
 * with a scalar tail for the remainder elements.
 */

    .text
    .globl  cholesky
    .type   cholesky, @function
    .align  16
cholesky:
    push    %r12
    push    %r13
    xor     %eax, %eax              /* return value in case of early exit */
    test    %rdi, %rdi
    jle     .Lexit

    /* rdi = n, rsi = A, r8 = j (column index) */
    xor     %r8d, %r8d

.Lcol_loop:
    cmp     %rdi, %r8
    jge     .Lok                    /* all columns done -> return 0 */

    /* r10 = &A[j][0] */
    mov     %rdi, %rax
    imul    %r8, %rax
    lea     (%rsi,%rax,8), %r10

    /* ---- s = sum_{k=0}^{j-1} A[j][k]^2 ---- */
    mov     %r8, %r9                /* r9 = number of elements */
    xor     %r11, %r11              /* r11 = byte offset */
    vxorpd  %ymm1, %ymm1, %ymm1     /* vector accumulator */
    vxorpd  %xmm0, %xmm0, %xmm0     /* scalar accumulator (tail) */
.Lsq_vec:
    cmp     $4, %r9
    jl      .Lsq_scal
    vmovupd (%r10,%r11), %ymm2
    vmulpd  %ymm2, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    add     $32, %r11
    sub     $4, %r9
    jmp     .Lsq_vec
.Lsq_scal:
    test    %r9, %r9
    jz      .Lsq_done
    vmovsd  (%r10,%r11), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    add     $8, %r11
    dec     %r9
    jmp     .Lsq_scal
.Lsq_done:
    /* horizontal reduction of ymm1 */
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1     /* xmm1 = s */

    /* ---- d = A[j][j] - s ---- */
    vmovsd  (%r10,%r8,8), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2

    /* ---- if !(d > 0) return j + 1 ---- */
    vxorpd  %xmm4, %xmm4, %xmm4
    vcomisd %xmm4, %xmm2            /* compare d against 0.0 */
    jbe     .Lfail                  /* d <= 0 or NaN -> fail */

    /* ---- A[j][j] = sqrt(d); pivot kept in xmm3 ---- */
    vsqrtsd %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r10,%r8,8)

    /* ---- update rows i = j+1 .. n-1 ---- */
    lea     1(%r8), %r12            /* i = j + 1 */
.Lrow_loop:
    cmp     %rdi, %r12
    jge     .Lcol_next

    /* r13 = &A[i][0] */
    mov     %rdi, %rax
    imul    %r12, %rax
    lea     (%rsi,%rax,8), %r13

    /* ---- s = sum_{k=0}^{j-1} A[i][k] * A[j][k] ---- */
    mov     %r8, %r9                /* r9 = j (element count) */
    xor     %r11, %r11              /* r11 = byte offset */
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %xmm0, %xmm0, %xmm0
.Ldp_vec:
    cmp     $4, %r9
    jl      .Ldp_scal
    vmovupd (%r10,%r11), %ymm2      /* A[j][k..k+3] */
    vmovupd (%r13,%r11), %ymm4      /* A[i][k..k+3] */
    vmulpd  %ymm2, %ymm4, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    add     $32, %r11
    sub     $4, %r9
    jmp     .Ldp_vec
.Ldp_scal:
    test    %r9, %r9
    jz      .Ldp_done
    vmovsd  (%r10,%r11), %xmm2      /* A[j][k] */
    vmulsd  (%r13,%r11), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    add     $8, %r11
    dec     %r9
    jmp     .Ldp_scal
.Ldp_done:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1     /* xmm1 = s */

    /* ---- A[i][j] = (A[i][j] - s) / pivot ---- */
    vmovsd  (%r13,%r8,8), %xmm5
    vsubsd  %xmm1, %xmm5, %xmm5
    vdivsd  %xmm3, %xmm5, %xmm5
    vmovsd  %xmm5, (%r13,%r8,8)

    inc     %r12
    jmp     .Lrow_loop

.Lcol_next:
    inc     %r8
    jmp     .Lcol_loop

.Lok:
    xor     %eax, %eax
    jmp     .Lexit
.Lfail:
    lea     1(%r8), %rax
.Lexit:
    vzeroupper
    pop     %r13
    pop     %r12
    ret

    .size   cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
