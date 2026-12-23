/* call-id: 481412 */
/*
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D)
 *
 * tmp (ni x nj) = alpha * A (ni x nk) * B (nk x nj)
 * D   (ni x nl) = beta * D  + tmp (ni x nj) * C (nj x nl)
 *
 * All matrices are row-major, double precision, 64-bit leading dims.
 * tmp is scratch (its contents may end up as alpha*(A*B), which is fine).
 */

    .text
    .globl  mm2
    .p2align 4
    .type   mm2, @function
mm2:
    push    %rbp
    mov     %rsp, %rbp
    sub     $32, %rsp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* Stack frame layout:
     *   -8(%rbp)  : ni
     *  -16(%rbp)  : alpha
     *  -24(%rbp)  : beta
     *  -32(%rbp)  : tmp base pointer
     *  -40..-72   : saved rbx, r12, r13, r14, r15
     *   16(%rbp)  : B (stack arg)
     *   24(%rbp)  : C (stack arg)
     *   32(%rbp)  : D (stack arg)
     */
    mov     %rdi, -8(%rbp)            /* ni    */
    vmovsd  %xmm0, -16(%rbp)          /* alpha */
    vmovsd  %xmm1, -24(%rbp)          /* beta  */
    mov     %r8, -32(%rbp)            /* tmp   */

    /* register plan:
     *   r12 = rows left, r13 = nj, r10 = nk, r14 = nl
     *   rbx = current tmp row, r15 = current A row, r8 = B base
     */
    mov     %rdi, %r12
    mov     %rsi, %r13
    mov     %rdx, %r10
    mov     %rcx, %r14
    mov     %r8,  %rbx
    mov     %r9,  %r15
    mov     16(%rbp), %r8

/* ------------------------------------------------------------------ */
/* Phase 1:  tmp = alpha * (A * B)                                     */
/*   for each row i: zero tmp row, then for each k:                    */
/*     tmp_row[j] += A[i][k] * B[k][j]                                 */
/*   finally scale the row by alpha.                                   */
/* ------------------------------------------------------------------ */
    test    %r12, %r12
    jz      .Lph2
.Lrow1:
    /* zero the current tmp row (rbx) */
    mov     %rbx, %rax
    mov     %r13, %rcx
    vpxor   %ymm2, %ymm2, %ymm2
.Lzero_v:
    cmp     $4, %rcx
    jb      .Lzero_t
    vmovupd %ymm2, (%rax)
    add     $32, %rax
    sub     $4, %rcx
    jmp     .Lzero_v
.Lzero_t:
    test    %rcx, %rcx
    jz      .Lzero_d
    movq    $0, (%rax)
    add     $8, %rax
    sub     $1, %rcx
    jmp     .Lzero_t
.Lzero_d:

    /* k loop: tmp_row[:] += A[i][k] * B_row(k)[:] */
    mov     %r8,  %rsi                /* B row pointer (walks rows)   */
    mov     %r15, %rax                /* &A[i][k]                     */
    mov     %r10, %rdx                /* k counter                     */
    test    %rdx, %rdx
    jz      .Lk1done
.Lk1:
    vbroadcastsd (%rax), %ymm0        /* ymm0 = A[i][k] everywhere     */
    mov     %rbx, %rdi
    mov     %r13, %rcx
.Lj1:
    cmp     $4, %rcx
    jb      .Ljt1
    vmovupd (%rdi), %ymm2
    vmulpd  (%rsi), %ymm0, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi)
    add     $32, %rdi
    add     $32, %rsi
    sub     $4, %rcx
    jmp     .Lj1
.Ljt1:
    test    %rcx, %rcx
    jz      .Lkd1
    vmovsd  (%rdi), %xmm2
    vmulsd  (%rsi), %xmm0, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdi)
    add     $8, %rdi
    add     $8, %rsi
    sub     $1, %rcx
    jmp     .Ljt1
.Lkd1:
    add     $8, %rax                  /* next A element */
    sub     $1, %rdx
    jnz     .Lk1
.Lk1done:

    /* scale the row by alpha */
    vbroadcastsd -16(%rbp), %ymm0
    mov     %rbx, %rdi
    mov     %r13, %rcx
.Ls1v:
    cmp     $4, %rcx
    jb      .Ls1t
    vmovupd (%rdi), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi)
    add     $32, %rdi
    sub     $4, %rcx
    jmp     .Ls1v
.Ls1t:
    test    %rcx, %rcx
    jz      .Ls1d
    vmulsd  (%rdi), %xmm0, %xmm2
    vmovsd  %xmm2, (%rdi)
    add     $8, %rdi
    sub     $1, %rcx
    jmp     .Ls1t
.Ls1d:

    lea     (%rbx,%r13,8), %rbx       /* tmp row += nj elements */
    lea     (%r15,%r10,8), %r15       /* A row += nk elements   */
    sub     $1, %r12
    jnz     .Lrow1

/* ------------------------------------------------------------------ */
/* Phase 2:  D = beta * D + tmp * C                                    */
/*   for each row i: scale D row by beta, then for each k:             */
/*     D_row[j] += tmp[i][k] * C[k][j]                                 */
/* ------------------------------------------------------------------ */
.Lph2:
    mov     -8(%rbp), %r12            /* ni        */
    mov     -32(%rbp), %rbx           /* tmp base  */
    mov     24(%rbp), %r8             /* C base    */
    mov     32(%rbp), %r9             /* D row ptr */

    test    %r12, %r12
    jz      .Ldone
.Lrow2:
    /* scale the current D row (r9) by beta */
    vbroadcastsd -24(%rbp), %ymm0
    mov     %r9, %rdi
    mov     %r14, %rcx
.Ls2v:
    cmp     $4, %rcx
    jb      .Ls2t
    vmovupd (%rdi), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi)
    add     $32, %rdi
    sub     $4, %rcx
    jmp     .Ls2v
.Ls2t:
    test    %rcx, %rcx
    jz      .Ls2d
    vmulsd  (%rdi), %xmm0, %xmm2
    vmovsd  %xmm2, (%rdi)
    add     $8, %rdi
    sub     $1, %rcx
    jmp     .Ls2t
.Ls2d:

    /* k loop: D_row[:] += tmp[i][k] * C_row(k)[:] */
    mov     %r8,  %rsi                /* C row pointer (walks rows)   */
    mov     %rbx, %rax                /* &tmp[i][k]                   */
    mov     %r13, %rdx                /* k counter                    */
    test    %rdx, %rdx
    jz      .Lk2done
.Lk2:
    vbroadcastsd (%rax), %ymm0        /* ymm0 = tmp[i][k] everywhere  */
    mov     %r9, %rdi
    mov     %r14, %rcx
.Lj2:
    cmp     $4, %rcx
    jb      .Ljt2
    vmovupd (%rdi), %ymm2
    vmulpd  (%rsi), %ymm0, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi)
    add     $32, %rdi
    add     $32, %rsi
    sub     $4, %rcx
    jmp     .Lj2
.Ljt2:
    test    %rcx, %rcx
    jz      .Lkd2
    vmovsd  (%rdi), %xmm2
    vmulsd  (%rsi), %xmm0, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdi)
    add     $8, %rdi
    add     $8, %rsi
    sub     $1, %rcx
    jmp     .Ljt2
.Lkd2:
    add     $8, %rax                  /* next tmp element */
    sub     $1, %rdx
    jnz     .Lk2
.Lk2done:

    lea     (%rbx,%r13,8), %rbx       /* tmp row += nj elements */
    lea     (%r9,%r14,8), %r9         /* D row   += nl elements */
    sub     $1, %r12
    jnz     .Lrow2

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    add     $32, %rsp
    pop     %rbp
    ret

    .size   mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
