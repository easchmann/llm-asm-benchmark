/* bicg:  s = A^T r,  q = A p
 *
 * Arguments (System V AMD64):
 *   rdi = m, rsi = n, rdx = A (n x m, row-major),
 *   rcx = s (m), r8 = q (n), r9 = p (m), r on stack
 *
 * Strategy: zero s, then make one pass over the rows of A.
 * For each row i: broadcast r[i], accumulate s[j] += A[i][j]*r[i]
 * (vectorized over j) and simultaneously compute the dot product
 * q[i] = sum_j A[i][j]*p[j].
 */
    .text
    .globl  bicg
    .type   bicg, @function
bicg:
    movq    8(%rsp), %r10          /* const double *r (7th argument) */
    pushq   %rbx
    movq    %rdx, %rbx             /* rbx = current row pointer (A + i*m) */
    movq    %rdi, %rdx
    andq    $-4, %rdx              /* rdx = m rounded down to multiple of 4 */

    /* --- zero s[0..m) --- */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
.Lzero_vec:
    cmpq    %rdx, %rax
    jae     .Lzero_tail
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lzero_vec
.Lzero_tail:
    cmpq    %rdi, %rax
    jae     .Lrows_init
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lzero_tail

    /* --- main loop over rows i = 0..n-1 --- */
.Lrows_init:
    xorq    %rax, %rax             /* i = 0 */
.Lrow_loop:
    cmpq    %rsi, %rax
    jae     .Ldone

    vbroadcastsd (%r10,%rax,8), %ymm2   /* ymm2 = r[i] in all lanes */
    vxorpd  %ymm1, %ymm1, %ymm1         /* q accumulator */
    xorq    %r11, %r11                  /* j = 0 */

    /* vector body: 4 columns at a time */
.Lcol_vec:
    cmpq    %rdx, %r11
    jae     .Lcol_reduce
    vmovupd (%rbx,%r11,8), %ymm3        /* A[i][j..j+3] */
    vmulpd  %ymm2, %ymm3, %ymm4
    vaddpd  (%rcx,%r11,8), %ymm4, %ymm4 /* s[j] += A[i][j]*r[i] */
    vmovupd %ymm4, (%rcx,%r11,8)
    vmulpd  (%r9,%r11,8), %ymm3, %ymm5  /* A[i][j]*p[j] */
    vaddpd  %ymm5, %ymm1, %ymm1
    addq    $4, %r11
    jmp     .Lcol_vec

    /* horizontal sum of q accumulator -> low lane of xmm1 */
.Lcol_reduce:
    vextractf128 $1, %ymm1, %xmm3
    vaddpd  %xmm3, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1

    /* scalar remainder columns */
.Lcol_scalar:
    cmpq    %rdi, %r11
    jae     .Lstore_q
    vmovsd  (%rbx,%r11,8), %xmm3        /* A[i][j] */
    vmulsd  %xmm2, %xmm3, %xmm4
    vaddsd  (%rcx,%r11,8), %xmm4, %xmm4 /* s[j] += A[i][j]*r[i] */
    vmovsd  %xmm4, (%rcx,%r11,8)
    vmulsd  (%r9,%r11,8), %xmm3, %xmm3  /* A[i][j]*p[j] */
    vaddsd  %xmm3, %xmm1, %xmm1
    incq    %r11
    jmp     .Lcol_scalar

.Lstore_q:
    vmovsd  %xmm1, (%r8,%rax,8)         /* q[i] */
    leaq    (%rbx,%rdi,8), %rbx         /* advance to next row of A */
    incq    %rax
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    popq    %rbx
    ret
    .size   bicg, .-bicg

    .section .note.GNU-stack,"",@progbits
