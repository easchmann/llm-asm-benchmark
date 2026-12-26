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
 * Argument mapping (SysV):
 *   rdi=ni rsi=nj rdx=nk rcx=nl xmm0=alpha xmm1=beta
 *   r8=tmp r9=A  stack: B, C, D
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
    sub     $64, %rsp

    /* locals (all below saved regs):
       rbp-48 : B base     rbp-56 : C base     rbp-64 : D base
       rbp-80 : ni         rbp-88 : alpha      rbp-96 : beta   */
    mov     %rsi, %r12              /* r12 = nj */
    mov     %rdx, %r13              /* r13 = nk */
    mov     %rcx, %rbx              /* rbx = nl */
    mov     %rdi, %r15              /* r15 = i counter (phase 1) */
    mov     %rdi, -80(%rbp)         /* save ni */

    mov     16(%rbp), %rax
    mov     %rax, -48(%rbp)         /* B base */
    mov     24(%rbp), %rax
    mov     %rax, -56(%rbp)         /* C base */
    mov     32(%rbp), %rax
    mov     %rax, -64(%rbp)         /* D base */
    vmovsd  %xmm0, -88(%rbp)        /* alpha */
    vmovsd  %xmm1, -96(%rbp)        /* beta  */

    mov     %r8,  %r14              /* r14 = current tmp row pointer */
    mov     %r8,  %r11              /* r11 = tmp base                */
    mov     %r9,  %r8               /* r8  = current A row pointer   */

    /* ================================================================
       Phase 1:  tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
       ================================================================ */
    movsd   -88(%rbp), %xmm1        /* xmm1 = alpha */
.Lp1_i:
    /* --- zero tmp row i --- */
    mov     %r12, %rcx              /* rcx = nj */
    mov     %r14, %rsi
.Lp1_zero:
    cmp     $4, %rcx
    jl      .Lp1_ztail
    vxorpd  %ymm2, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi)
    add     $32, %rsi
    sub     $4, %rcx
    jmp     .Lp1_zero
.Lp1_ztail:
    test    %rcx, %rcx
    jz      .Lp1_zdone
    vxorpd  %xmm2, %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi)
    add     $8, %rsi
    dec     %rcx
    jmp     .Lp1_ztail
.Lp1_zdone:
    /* --- axpy over the row for each k --- */
    mov     %r14, %rsi              /* rsi = tmp row element pointer  */
    mov     -48(%rbp), %rdi         /* rdi = current B row            */
    mov     %r8,  %rax              /* rax = &A[i][k]                 */
    mov     %r13, %r10              /* r10 = k counter                */
.Lp1_k:
    vmovsd  (%rax), %xmm0           /* a = A[i][k]        */
    vmulsd  %xmm1, %xmm0, %xmm0     /* a *= alpha         */
    vbroadcastsd %xmm0, %ymm0       /* ymm0 = a broadcast */
    mov     %r12, %rcx              /* j = nj */
.Lp1_j:
    cmp     $4, %rcx
    jl      .Lp1_jtail
    vmovupd (%rdi), %ymm2           /* B[k][j..j+3]   */
    vmulpd  %ymm0, %ymm2, %ymm2     /* a * B[...]     */
    vmovupd (%rsi), %ymm3           /* tmp[i][j..j+3] */
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rsi)
    add     $32, %rdi
    add     $32, %rsi
    sub     $4, %rcx
    jmp     .Lp1_j
.Lp1_jtail:
    test    %rcx, %rcx
    jz      .Lp1_jend
    vmulsd  (%rdi), %xmm0, %xmm2    /* a * B[k][j]   */
    vaddsd  (%rsi), %xmm2, %xmm2    /* + tmp[i][j]   */
    vmovsd  %xmm2, (%rsi)
    add     $8, %rdi
    add     $8, %rsi
    dec     %rcx
    jmp     .Lp1_jtail
.Lp1_jend:
    mov     %r14, %rsi              /* restore tmp row element pointer */
    add     $8, %rax                /* next A element                  */
    dec     %r10
    jnz     .Lp1_k
    /* advance to next tmp row / A row */
    mov     %r13, %rax
    shl     $3, %rax                /* 8*nk */
    add     %rax, %r8
    mov     %r12, %rax
    shl     $3, %rax                /* 8*nj */
    add     %rax, %r14
    dec     %r15
    jnz     .Lp1_i

    /* ================================================================
       Phase 2:  D[i][j] = beta*D[i][j] + sum_k tmp[i][k] * C[k][j]
       ================================================================ */
    mov     -80(%rbp), %r15         /* i counter = ni */
    movsd   -96(%rbp), %xmm7        /* xmm7 = beta scalar */
    vbroadcastsd %xmm7, %ymm1       /* ymm1 = beta broadcast */
    mov     -64(%rbp), %r14         /* r14 = current D row */
    mov     %r11, %r9               /* r9 = tmp element pointer (walks
                                       across all rows continuously) */
.Lp2_i:
    /* --- D row i *= beta --- */
    mov     %r14, %rsi
    mov     %rbx, %rcx              /* rcx = nl */
.Lp2_beta:
    cmp     $4, %rcx
    jl      .Lp2_btail
    vmovupd (%rsi), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi)
    add     $32, %rsi
    sub     $4, %rcx
    jmp     .Lp2_beta
.Lp2_btail:
    test    %rcx, %rcx
    jz      .Lp2_bdone
    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm7, %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi)
    add     $8, %rsi
    dec     %rcx
    jmp     .Lp2_btail
.Lp2_bdone:
    /* --- axpy over the row for each k --- */
    mov     -56(%rbp), %r10         /* r10 = current C row (starts at C
                                       base; advances one row per k)   */
    mov     %r12, %r8               /* r8 = k counter = nj            */
.Lp2_k:
    vmovsd  (%r9), %xmm0            /* v = tmp[i][k]      */
    vbroadcastsd %xmm0, %ymm0       /* ymm0 = v broadcast */
    mov     %r14, %rdi              /* reset D row element pointer to
                                       start of row i every k          */
    mov     %rbx, %rcx              /* j = nl */
.Lp2_j:
    cmp     $4, %rcx
    jl      .Lp2_jtail
    vmovupd (%r10), %ymm3           /* C[k][j..j+3] */
    vmulpd  %ymm0, %ymm3, %ymm3     /* v * C[...]   */
    vmovupd (%rdi), %ymm4           /* D[i][j..j+3] */
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rdi)
    add     $32, %r10
    add     $32, %rdi
    sub     $4, %rcx
    jmp     .Lp2_j
.Lp2_jtail:
    test    %rcx, %rcx
    jz      .Lp2_jend
    vmulsd  (%r10), %xmm0, %xmm2    /* v * C[k][j]   */
    vaddsd  (%rdi), %xmm2, %xmm2    /* + D[i][j]     */
    vmovsd  %xmm2, (%rdi)
    add     $8, %r10
    add     $8, %rdi
    dec     %rcx
    jmp     .Lp2_jtail
.Lp2_jend:
    add     $8, %r9                 /* next tmp element */
    dec     %r8
    jnz     .Lp2_k
    /* advance to next D row */
    mov     %rbx, %rax
    shl     $3, %rax                /* 8*nl */
    add     %rax, %r14
    dec     %r15
    jnz     .Lp2_i

    /* ------- epilogue ------- */
    vzeroupper
    add     $64, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
