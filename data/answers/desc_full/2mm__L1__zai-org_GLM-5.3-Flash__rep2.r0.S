/* mm2.S — GNU assembler, AT&T syntax, x86-64 System V
 *
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D)
 *
 * tmp[i][j] = alpha * sum_k A[i][k]*B[k][j]
 * D[i][j]   = beta*D[i][j] + sum_k tmp[i][k]*C[k][j]
 *
 * Uses AVX (256-bit) for the innermost loops with scalar tails.
 * No AVX-512, no function calls.
 */

    .text
    .globl  mm2
    .type   mm2, @function
mm2:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* ------- stash arguments (stack args are at rbp+16/24/32) ------- */
    mov     %r8,  -8(%rbp)          /* tmp  */
    mov     %r9,  -16(%rbp)         /* A    */
    mov     16(%rbp), %rax
    mov     %rax, -24(%rbp)         /* B    */
    mov     24(%rbp), %rax
    mov     %rax, -32(%rbp)         /* C    */
    mov     32(%rbp), %rax
    mov     %rax, -40(%rbp)         /* D    */
    vmovsd  %xmm0, -48(%rbp)        /* alpha (spill, reloaded into xmm1) */
    vmovsd  %xmm1, -56(%rbp)        /* beta  */
    mov     %rdi, -88(%rbp)         /* ni   */

    mov     %rsi, %r12              /* r12 = nj (element count) */
    mov     %rdx, %r13              /* r13 = nk (element count) */
    mov     %rcx, %rbx              /* rbx = nl (element count) */

    /* ================================================================
       Phase 1:  tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
       For each row i: zero tmp row, then for each k add
       (alpha*A[i][k]) broadcast times the B row (axpy over the row).
       ================================================================ */
    vmovsd  -48(%rbp), %xmm1        /* xmm1 = alpha */
    mov     -8(%rbp),  %r14         /* r14 = current tmp row pointer */
    mov     -16(%rbp), %r9          /* r9  = current A row pointer   */
    mov     -24(%rbp), %rdx         /* rdx = B base (persists)       */
    mov     -88(%rbp), %r15         /* i = ni */

.Li1_loop:
    /* --- zero tmp row (i) --- */
    mov     %r12, %rcx
    mov     %r14, %rsi
.Lz_loop:
    cmp     $4, %rcx
    jl      .Lz_tail
    vxorpd  %ymm2, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi)
    add     $32, %rsi
    sub     $4, %rcx
    jmp     .Lz_loop
.Lz_tail:
    test    %rcx, %rcx
    jz      .Lz_done
    vxorpd  %xmm2, %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi)
    add     $8, %rsi
    dec     %rcx
    jmp     .Lz_tail
.Lz_done:
    /* --- k loop: axpy tmp row += broadcast(alpha*A[i][k]) * B row k --- */
    mov     %r9, %rax               /* rax = &A[i][k], walks down A row  */
    mov     -24(%rbp), %rdi         /* rdi = current B row (walks to next
                                       row automatically after each pass) */
    mov     %r13, %r8               /* k = nk */
.Lk1_loop:
    vmovsd  (%rax), %xmm0           /* a = A[i][k]           */
    vmulsd  %xmm1, %xmm0, %xmm0     /* a *= alpha            */
    vmovsd  %xmm0, -96(%rbp)
    vbroadcastsd -96(%rbp), %ymm0   /* ymm0 = a in all lanes */
    mov     %r12, %rcx              /* j = nj */
.Lj1_loop:
    cmp     $4, %rcx
    jl      .Lj1_tail
    vmovupd (%rdi), %ymm2           /* B[k][j..j+3]            */
    vmulpd  %ymm0, %ymm2, %ymm2     /* a * B[...]              */
    vmovupd (%rsi), %ymm3           /* tmp[i][j..j+3]          */
    vaddpd  %ymm2, %ymm3, %ymm3     /* += product              */
    vmovupd %ymm3, (%rsi)
    add     $32, %rdi
    add     $32, %rsi
    sub     $4, %rcx
    jmp     .Lj1_loop
.Lj1_tail:
    test    %rcx, %rcx
    jz      .Lj1_end
    vmovsd  (%rdi), %xmm2           /* B[k][j]     */
    vmulsd  %xmm0, %xmm2, %xmm2     /* a * B[k][j] */
    vaddsd  (%rsi), %xmm2, %xmm2    /* + tmp[i][j] */
    vmovsd  %xmm2, (%rsi)
    add     $8, %rdi
    add     $8, %rsi
    dec     %rcx
    jmp     .Lj1_tail
.Lj1_end:
    mov     %r14, %rsi              /* restore tmp row start */
    add     $8, %rax                /* next A element        */
    dec     %r8
    jnz     .Lk1_loop
    /* advance to next tmp row / A row */
    mov     %r12, %rax
    shl     $3, %rax                /* 8*nj */
    add     %rax, %r14
    mov     %r13, %rax
    shl     $3, %rax                /* 8*nk */
    add     %rax, %r9
    dec     %r15
    jnz     .Li1_loop

    /* ================================================================
       Phase 2:  D[i][j] = beta*D[i][j] + sum_k tmp[i][k]*C[k][j]
       For each row i: scale whole D row by beta, then for each k add
       broadcast(tmp[i][k]) times the C row k.
       ================================================================ */
    vbroadcastsd -56(%rbp), %ymm1   /* ymm1 = beta in all lanes */
    mov     -88(%rbp), %r15         /* i = ni */
    mov     -40(%rbp), %r14         /* r14 = current D row */
    mov     -32(%rbp), %rdx         /* rdx = C base (persists) */
    mov     -8(%rbp),  %r9          /* r9  = current tmp row (element ptr) */
.Li2_loop:
    /* --- D row (i) *= beta --- */
    mov     %rbx, %rcx
    mov     %r14, %rsi
.Lb_loop:
    cmp     $4, %rcx
    jl      .Lb_tail
    vmovupd (%rsi), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi)
    add     $32, %rsi
    sub     $4, %rcx
    jmp     .Lb_loop
.Lb_tail:
    test    %rcx, %rcx
    jz      .Lb_end
    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi)
    add     $8, %rsi
    dec     %rcx
    jmp     .Lb_tail
.Lb_end:
    /* --- k loop: D row += broadcast(tmp[i][k]) * C row k --- */
    mov     %rdx, %r10              /* r10 = current C row (walks to next
                                       row automatically after each pass) */
    mov     %r14, %rdi              /* rdi = current D element pointer */
    mov     %r13, %r8               /* k = nk */
.Lk2_loop:
    vmovsd  (%r9), %xmm0            /* v = tmp[i][k]         */
    vmovsd  %xmm0, -96(%rbp)
    vbroadcastsd -96(%rbp), %ymm0   /* ymm0 = v in all lanes */
    mov     %rbx, %rcx              /* j = nl */
.Lj2_loop:
    cmp     $4, %rcx
    jl      .Lj2_tail
    vmovupd (%r10), %ymm3           /* C[k][j..j+3]            */
    vmulpd  %ymm0, %ymm3, %ymm3     /* v * C[...]              */
    vmovupd (%rdi), %ymm4           /* D[i][j..j+3]            */
    vaddpd  %ymm3, %ymm4, %ymm4     /* += product              */
    vmovupd %ymm4, (%rdi)
    add     $32, %r10
    add     $32, %rdi
    sub     $4, %rcx
    jmp     .Lj2_loop
.Lj2_tail:
    test    %rcx, %rcx
    jz      .Lj2_end
    vmovsd  (%r10), %xmm2           /* C[k][j]       */
    vmulsd  %xmm0, %xmm2, %xmm2     /* v * C[k][j]   */
    vaddsd  (%rdi), %xmm2, %xmm2    /* + D[i][j]     */
    vmovsd  %xmm2, (%rdi)
    add     $8, %r10
    add     $8, %rdi
    dec     %rcx
    jmp     .Lj2_tail
.Lj2_end:
    add     $8, %r9                 /* next tmp element */
    dec     %r8
    jnz     .Lk2_loop
    /* advance to next D row */
    mov     %rbx, %rax
    shl     $3, %rax                /* 8*nl */
    add     %rax, %r14
    dec     %r15
    jnz     .Li2_loop

    /* ------- epilogue ------- */
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
