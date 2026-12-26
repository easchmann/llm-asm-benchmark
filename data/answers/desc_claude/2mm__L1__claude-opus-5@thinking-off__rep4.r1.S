    .text
    .globl mm2
    .type mm2, @function

/*
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D)
 *
 * rdi = ni, rsi = nj, rdx = nk, rcx = nl
 * xmm0 = alpha, xmm1 = beta
 * stack args (after push rbx,r12,r13,r14,r15 then mov rsp,rbp):
 *   56(%rbp) = tmp
 *   64(%rbp) = A
 *   72(%rbp) = B
 *   80(%rbp) = C
 *   88(%rbp) = D
 */

mm2:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp
    mov     %rsp, %rbp
    /* layout now:
     *  0(%rbp) = saved rbp
     *  8(%rbp) = saved r15
     * 16(%rbp) = saved r14
     * 24(%rbp) = saved r13
     * 32(%rbp) = saved r12
     * 40(%rbp) = saved rbx
     * 48(%rbp) = return address
     * 56(%rbp) = first stack arg (tmp)
     */
    sub     $128, %rsp

    mov     56(%rbp), %r8           /* tmp */
    mov     64(%rbp), %r9           /* A   */
    mov     72(%rbp), %r10          /* B   */
    mov     80(%rbp), %r11          /* C   */
    mov     88(%rbp), %rbx          /* D   */

    mov     %rdi, -8(%rbp)          /* ni */
    mov     %rsi, -16(%rbp)         /* nj */
    mov     %rdx, -24(%rbp)         /* nk */
    mov     %rcx, -32(%rbp)         /* nl */
    mov     %r8,  -40(%rbp)         /* tmp */
    mov     %r9,  -48(%rbp)         /* A */
    mov     %r10, -56(%rbp)         /* B */
    mov     %r11, -64(%rbp)         /* C */
    mov     %rbx, -72(%rbp)         /* D */
    vmovsd  %xmm0, -80(%rbp)        /* alpha */
    vmovsd  %xmm1, -88(%rbp)        /* beta  */

/* ======================================================================
 * PASS 1:  tmp[i][j] = alpha * sum_k A[i][k]*B[k][j]
 * Loop order i, k, j; alpha folded into the A scalar.
 * ====================================================================== */

    mov     -8(%rbp), %r12          /* i counter = ni */
    mov     -40(%rbp), %r13         /* tmp row ptr */
    mov     -48(%rbp), %r14         /* A row ptr */

.Lp1_i:
    /* --- zero tmp row (nj doubles) --- */
    mov     -16(%rbp), %rcx         /* nj */
    xor     %rax, %rax
    vxorpd  %xmm0, %xmm0, %xmm0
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

    /* --- k loop --- */
    mov     -24(%rbp), %r15         /* nk */
    mov     -56(%rbp), %r10         /* B row ptr = B */
    xor     %r8, %r8                /* k index */
.Lp1_k:
    cmp     %r15, %r8
    jge     .Lp1_kend

    /* s = alpha * A[i][k] */
    vmovsd  (%r14,%r8,8), %xmm1
    vmulsd  -80(%rbp), %xmm1, %xmm1
    vbroadcastsd %xmm1, %ymm2

    mov     -16(%rbp), %rcx         /* nj */
    mov     %rcx, %rdx
    and     $-8, %rdx
    xor     %rax, %rax

.Lp1_j8:
    cmp     %rdx, %rax
    jge     .Lp1_j8e
    vmovupd (%r10,%rax,8), %ymm3
    vmovupd 32(%r10,%rax,8), %ymm4
    vmovupd (%r13,%rax,8), %ymm5
    vmovupd 32(%r13,%rax,8), %ymm6
    vfmadd231pd %ymm2, %ymm3, %ymm5
    vfmadd231pd %ymm2, %ymm4, %ymm6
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
    vmovupd (%r13,%rax,8), %ymm5
    vfmadd231pd %ymm2, %ymm3, %ymm5
    vmovupd %ymm5, (%r13,%rax,8)
    add     $4, %rax
    jmp     .Lp1_j4
.Lp1_j4e:
.Lp1_j1:
    cmp     %rcx, %rax
    jge     .Lp1_j1e
    vmovsd  (%r10,%rax,8), %xmm3
    vmovsd  (%r13,%rax,8), %xmm5
    vfmadd231sd %xmm1, %xmm3, %xmm5
    vmovsd  %xmm5, (%r13,%rax,8)
    inc     %rax
    jmp     .Lp1_j1
.Lp1_j1e:

    /* advance B row */
    mov     -16(%rbp), %rax
    lea     (%r10,%rax,8), %r10
    inc     %r8
    jmp     .Lp1_k
.Lp1_kend:

    /* advance tmp row, A row */
    mov     -16(%rbp), %rax
    lea     (%r13,%rax,8), %r13
    mov     -24(%rbp), %rax
    lea     (%r14,%rax,8), %r14

    dec     %r12
    jnz     .Lp1_i

/* ======================================================================
 * PASS 2:  D[i][l] = beta*D[i][l] + sum_k tmp[i][k]*C[k][l]
 *          (k runs over nj, l over nl)
 * ====================================================================== */

    mov     -8(%rbp), %r12          /* i counter */
    mov     -40(%rbp), %r13         /* tmp row */
    mov     -72(%rbp), %rbx         /* D row */

.Lp2_i:
    /* --- D[i][:] *= beta --- */
    mov     -32(%rbp), %rcx         /* nl */
    vbroadcastsd -88(%rbp), %ymm7   /* beta */
    vmovsd  -88(%rbp), %xmm8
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
    mov     -16(%rbp), %r15         /* nj */
    mov     -64(%rbp), %r10         /* C row ptr */
    xor     %r8, %r8
.Lp2_k:
    cmp     %r15, %r8
    jge     .Lp2_kend

    vmovsd  (%r13,%r8,8), %xmm1     /* t = tmp[i][k] */
    vbroadcastsd %xmm1, %ymm2

    mov     -32(%rbp), %rcx         /* nl */
    mov     %rcx, %rdx
    and     $-8, %rdx
    xor     %rax, %rax
.Lp2_l8:
    cmp     %rdx, %rax
    jge     .Lp2_l8e
    vmovupd (%r10,%rax,8), %ymm3
    vmovupd 32(%r10,%rax,8), %ymm4
    vmovupd (%rbx,%rax,8), %ymm5
    vmovupd 32(%rbx,%rax,8), %ymm6
    vfmadd231pd %ymm2, %ymm3, %ymm5
    vfmadd231pd %ymm2, %ymm4, %ymm6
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
    vmovupd (%rbx,%rax,8), %ymm5
    vfmadd231pd %ymm2, %ymm3, %ymm5
    vmovupd %ymm5, (%rbx,%rax,8)
    add     $4, %rax
    jmp     .Lp2_l4
.Lp2_l4e:
.Lp2_l1:
    cmp     %rcx, %rax
    jge     .Lp2_l1e
    vmovsd  (%r10,%rax,8), %xmm3
    vmovsd  (%rbx,%rax,8), %xmm5
    vfmadd231sd %xmm1, %xmm3, %xmm5
    vmovsd  %xmm5, (%rbx,%rax,8)
    inc     %rax
    jmp     .Lp2_l1
.Lp2_l1e:

    mov     -32(%rbp), %rax
    lea     (%r10,%rax,8), %r10     /* next C row */
    inc     %r8
    jmp     .Lp2_k
.Lp2_kend:

    mov     -16(%rbp), %rax
    lea     (%r13,%rax,8), %r13     /* next tmp row */
    mov     -32(%rbp), %rax
    lea     (%rbx,%rax,8), %rbx     /* next D row */

    dec     %r12
    jnz     .Lp2_i

    vzeroupper
    mov     %rbp, %rsp
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
