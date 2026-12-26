    .text
    .globl mm2
    .type mm2, @function

/*
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D)
 *
 * Integer/pointer args in order: ni, nj, nk, nl, tmp, A, B, C, D
 *   rdi = ni
 *   rsi = nj
 *   rdx = nk
 *   rcx = nl
 *   r8  = tmp
 *   r9  = A
 *   16(%rbp) = B
 *   24(%rbp) = C
 *   32(%rbp) = D
 * Doubles: xmm0 = alpha, xmm1 = beta
 */

mm2:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $96, %rsp
    /*
     *   8(%rbp) = return address
     *  16(%rbp) = B
     *  24(%rbp) = C
     *  32(%rbp) = D
     *  -8(%rbp) = saved rbx
     * -16(%rbp) = saved r12
     * -24(%rbp) = saved r13
     * -32(%rbp) = saved r14
     * -40(%rbp) = saved r15
     * locals: -48 .. -128
     */

    mov     %rdi, -48(%rbp)         /* ni    */
    mov     %rsi, -56(%rbp)         /* nj    */
    mov     %rdx, -64(%rbp)         /* nk    */
    mov     %rcx, -72(%rbp)         /* nl    */
    mov     %r8,  -80(%rbp)         /* tmp   */
    mov     %r9,  -88(%rbp)         /* A     */
    mov     16(%rbp), %rax
    mov     %rax, -96(%rbp)         /* B     */
    mov     24(%rbp), %rax
    mov     %rax, -104(%rbp)        /* C     */
    mov     32(%rbp), %rax
    mov     %rax, -112(%rbp)        /* D     */
    vmovsd  %xmm0, -120(%rbp)       /* alpha */
    vmovsd  %xmm1, -128(%rbp)       /* beta  */

/* ======================================================================
 * PASS 1:  tmp[i][j] = alpha * sum_k A[i][k]*B[k][j]
 * Loop order i, k, j; alpha folded into the A scalar.
 * ====================================================================== */

    mov     -48(%rbp), %r12         /* i counter = ni */
    mov     -80(%rbp), %r13         /* tmp row ptr */
    mov     -88(%rbp), %r14         /* A row ptr   */

.Lp1_i:
    /* --- zero tmp row (nj doubles) --- */
    mov     -56(%rbp), %rcx         /* nj */
    xor     %rax, %rax
    vxorpd  %ymm0, %ymm0, %ymm0
    mov     %rcx, %rdx
    and     $-4, %rdx
.Lp1_z4:
    cmp     %rdx, %rax
    jge     .Lp1_z4e
    vmovupd %ymm0, (%r13,%rax,8)
    add     $4, %rax
    jmp     .Lp1_z4
.Lp1_z4e:
    cmp     %rcx, %rax
    jge     .Lp1_zdone
    vmovsd  %xmm0, (%r13,%rax,8)
    inc     %rax
    jmp     .Lp1_z4e
.Lp1_zdone:

    /* --- k loop over nk --- */
    mov     -64(%rbp), %r15         /* nk */
    mov     -96(%rbp), %r10         /* B row ptr = B */
    xor     %r8, %r8                /* k index */
.Lp1_k:
    cmp     %r15, %r8
    jge     .Lp1_kend

    /* s = alpha * A[i][k] */
    vmovsd  (%r14,%r8,8), %xmm1
    vmulsd  -120(%rbp), %xmm1, %xmm1
    vbroadcastsd %xmm1, %ymm2

    mov     -56(%rbp), %rcx         /* nj */
    mov     %rcx, %rdx
    and     $-8, %rdx
    xor     %rax, %rax

.Lp1_j8:
    cmp     %rdx, %rax
    jge     .Lp1_j8e
    vmovupd (%r10,%rax,8), %ymm3
    vmovupd 32(%r10,%rax,8), %ymm4
    vmulpd  %ymm2, %ymm3, %ymm3
    vmulpd  %ymm2, %ymm4, %ymm4
    vmovupd (%r13,%rax,8), %ymm5
    vmovupd 32(%r13,%rax,8), %ymm6
    vaddpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm4, %ymm6, %ymm6
    vmovupd %ymm5, (%r13,%rax,8)
    vmovupd %ymm6, 32(%r13,%rax,8)
    add     $8, %rax
    jmp     .Lp1_j8
.Lp1_j8e:
    mov     %rcx, %rdx
    and     $-4, %rdx
.Lp1_j4:
    cmp     %rdx, %rax
    jge     .Lp1_j4e
    vmovupd (%r10,%rax,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vmovupd (%r13,%rax,8), %ymm5
    vaddpd  %ymm3, %ymm5, %ymm5
    vmovupd %ymm5, (%r13,%rax,8)
    add     $4, %rax
    jmp     .Lp1_j4
.Lp1_j4e:
.Lp1_j1:
    cmp     %rcx, %rax
    jge     .Lp1_j1e
    vmovsd  (%r10,%rax,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  (%r13,%rax,8), %xmm5
    vaddsd  %xmm3, %xmm5, %xmm5
    vmovsd  %xmm5, (%r13,%rax,8)
    inc     %rax
    jmp     .Lp1_j1
.Lp1_j1e:

    /* advance B row pointer by nj doubles */
    mov     -56(%rbp), %rax
    lea     (%r10,%rax,8), %r10
    inc     %r8
    jmp     .Lp1_k
.Lp1_kend:

    /* advance tmp row (nj) and A row (nk) */
    mov     -56(%rbp), %rax
    lea     (%r13,%rax,8), %r13
    mov     -64(%rbp), %rax
    lea     (%r14,%rax,8), %r14

    dec     %r12
    jnz     .Lp1_i

/* ======================================================================
 * PASS 2:  D[i][l] = beta*D[i][l] + sum_k tmp[i][k]*C[k][l]
 *          (k runs over nj, l over nl)
 * ====================================================================== */

    mov     -48(%rbp), %r12         /* i counter = ni */
    mov     -80(%rbp), %r13         /* tmp row ptr */
    mov     -112(%rbp), %rbx        /* D row ptr   */

.Lp2_i:
    /* --- D[i][:] *= beta --- */
    mov     -72(%rbp), %rcx         /* nl */
    vbroadcastsd -128(%rbp), %ymm7  /* beta (ymm) */
    vmovsd  -128(%rbp), %xmm8       /* beta (scalar) */
    mov     %rcx, %rdx
    and     $-4, %rdx
    xor     %rax, %rax
.Lp2_b4:
    cmp     %rdx, %rax
    jge     .Lp2_b4e
    vmovupd (%rbx,%rax,8), %ymm0
    vmulpd  %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, (%rbx,%rax,8)
    add     $4, %rax
    jmp     .Lp2_b4
.Lp2_b4e:
    cmp     %rcx, %rax
    jge     .Lp2_bdone
    vmovsd  (%rbx,%rax,8), %xmm0
    vmulsd  %xmm8, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx,%rax,8)
    inc     %rax
    jmp     .Lp2_b4e
.Lp2_bdone:

    /* --- k loop over nj --- */
    mov     -56(%rbp), %r15         /* nj */
    mov     -104(%rbp), %r10        /* C row ptr = C */
    xor     %r8, %r8
.Lp2_k:
    cmp     %r15, %r8
    jge     .Lp2_kend

    vmovsd  (%r13,%r8,8), %xmm1     /* t = tmp[i][k] */
    vbroadcastsd %xmm1, %ymm2

    mov     -72(%rbp), %rcx         /* nl */
    mov     %rcx, %rdx
    and     $-8, %rdx
    xor     %rax, %rax
.Lp2_l8:
    cmp     %rdx, %rax
    jge     .Lp2_l8e
    vmovupd (%r10,%rax,8), %ymm3
    vmovupd 32(%r10,%rax,8), %ymm4
    vmulpd  %ymm2, %ymm3, %ymm3
    vmulpd  %ymm2, %ymm4, %ymm4
    vmovupd (%rbx,%rax,8), %ymm5
    vmovupd 32(%rbx,%rax,8), %ymm6
    vaddpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm4, %ymm6, %ymm6
    vmovupd %ymm5, (%rbx,%rax,8)
    vmovupd %ymm6, 32(%rbx,%rax,8)
    add     $8, %rax
    jmp     .Lp2_l8
.Lp2_l8e:
    mov     %rcx, %rdx
    and     $-4, %rdx
.Lp2_l4:
    cmp     %rdx, %rax
    jge     .Lp2_l4e
    vmovupd (%r10,%rax,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vmovupd (%rbx,%rax,8), %ymm5
    vaddpd  %ymm3, %ymm5, %ymm5
    vmovupd %ymm5, (%rbx,%rax,8)
    add     $4, %rax
    jmp     .Lp2_l4
.Lp2_l4e:
.Lp2_l1:
    cmp     %rcx, %rax
    jge     .Lp2_l1e
    vmovsd  (%r10,%rax,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  (%rbx,%rax,8), %xmm5
    vaddsd  %xmm3, %xmm5, %xmm5
    vmovsd  %xmm5, (%rbx,%rax,8)
    inc     %rax
    jmp     .Lp2_l1
.Lp2_l1e:

    mov     -72(%rbp), %rax
    lea     (%r10,%rax,8), %r10     /* next C row (nl doubles) */
    inc     %r8
    jmp     .Lp2_k
.Lp2_kend:

    mov     -56(%rbp), %rax
    lea     (%r13,%rax,8), %r13     /* next tmp row (nj doubles) */
    mov     -72(%rbp), %rax
    lea     (%rbx,%rax,8), %rbx     /* next D row (nl doubles) */

    dec     %r12
    jnz     .Lp2_i

    vzeroupper
    add     $96, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
