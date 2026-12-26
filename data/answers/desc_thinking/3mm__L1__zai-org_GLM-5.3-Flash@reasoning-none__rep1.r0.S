/*
 * mm3.S - triple matrix product, x86-64 Linux, System V ABI, GNU as (AT&T).
 *
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G);
 *
 * Computes, all row-major:
 *   E (ni x nj) = A (ni x nk) * B (nk x nj)
 *   F (nj x nl) = C (nj x nm) * D (nm x nl)
 *   G (ni x nl) = E (ni x nj) * F (nj x nl)
 *
 * Uses only AVX (no FMA3, no AVX-512).  All matrix memory operands use
 * unaligned-safe moves (vmovupd / vmovsd / vbroadcastsd).
 *
 * The multiply is register blocked in 4-row x 8-column tiles:
 *   j0 loop (columns, step 8)  {  i0 loop (rows, step 4)  { k loop }  }
 * Leftover rows are done one row at a time (two ymm accumulators),
 * leftover columns (1..7 of the last block) are done with one 4-wide
 * vector plus scalar dot products.  Everything below is inlined three
 * times (once per product) via assembler macros, so no calls at all.
 */

    .text
    .p2align 4
    .globl mm3
    .type mm3, @function

/*
 * GEMM: out = A * B
 *   in:  rdi = out (M x N), rsi = A (M x K), rdx = B (K x N),
 *        rcx = M, r8 = N, r9 = K
 *   clobbers: rax, rbx, rbp, r10-r15, ymm0-ymm15
 */
.macro GEMM
    mov %r8, %rbp
    shl $3, %rbp                   /* rbp = N*8, row stride of B/out in bytes */
    xor %r11, %r11                 /* j0 = 0, current 8-column block */

.Ljloop_\@:
    mov %r8, %rax
    sub $8, %rax                   /* rax = N - 8 */
    cmp %rax, %r11
    jg .Ljtail_\@                  /* no full 8-column block left */
    xor %rax, %rax                 /* i0 = 0 */
.Liloop_\@:
    lea 4(%rax), %r10
    cmp %rcx, %r10
    jg .Litail_\@                  /* fewer than 4 rows remain */
    mov %rax, %rbx
    shl $3, %rbx
    imul %r9, %rbx                 /* i0*K*8 */
    add %rsi, %rbx                 /* rbx = &A[i0][0] */
    lea (%rbx,%r9,8), %r12         /* &A[i0+1][0] */
    lea (%r12,%r9,8), %r13         /* &A[i0+2][0] */
    lea (%r13,%r9,8), %r14         /* &A[i0+3][0] */
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3
    vxorpd %ymm4, %ymm4, %ymm4
    vxorpd %ymm5, %ymm5, %ymm5
    vxorpd %ymm6, %ymm6, %ymm6
    vxorpd %ymm7, %ymm7, %ymm7
    lea (%rdx,%r11,8), %r15        /* r15 = &B[k][j0] (k = 0) */
    xor %r10, %r10                 /* k = 0 */
    .p2align 4
.Lkloop_\@:
    vbroadcastsd (%rbx,%r10,8), %ymm8
    vbroadcastsd (%r12,%r10,8), %ymm9
    vbroadcastsd (%r13,%r10,8), %ymm10
    vbroadcastsd (%r14,%r10,8), %ymm11
    vmovupd (%r15), %ymm12         /* B[k][j0..j0+3] */
    vmovupd 32(%r15), %ymm13       /* B[k][j0+4..j0+7] */
    add %rbp, %r15
    vmulpd %ymm12, %ymm8, %ymm14
    vaddpd %ymm14, %ymm0, %ymm0
    vmulpd %ymm13, %ymm8, %ymm15
    vaddpd %ymm15, %ymm4, %ymm4
    vmulpd %ymm12, %ymm9, %ymm14
    vaddpd %ymm14, %ymm1, %ymm1
    vmulpd %ymm13, %ymm9, %ymm15
    vaddpd %ymm15, %ymm5, %ymm5
    vmulpd %ymm12, %ymm10, %ymm14
    vaddpd %ymm14, %ymm2, %ymm2
    vmulpd %ymm13, %ymm10, %ymm15
    vaddpd %ymm15, %ymm6, %ymm6
    vmulpd %ymm12, %ymm11, %ymm14
    vaddpd %ymm14, %ymm3, %ymm3
    vmulpd %ymm13, %ymm11, %ymm15
    vaddpd %ymm15, %ymm7, %ymm7
    add $1, %r10
    cmp %r9, %r10
    jl .Lkloop_\@
    /* store 4x8 tile */
    mov %rax, %r10
    imul %rbp, %r10                /* i0*N8 */
    lea (%r10,%r11,8), %r15
    add %rdi, %r15                 /* &out[i0][j0] */
    vmovupd %ymm0, (%r15)
    vmovupd %ymm4, 32(%r15)
    add %rbp, %r15
    vmovupd %ymm1, (%r15)
    vmovupd %ymm5, 32(%r15)
    add %rbp, %r15
    vmovupd %ymm2, (%r15)
    vmovupd %ymm6, 32(%r15)
    add %rbp, %r15
    vmovupd %ymm3, (%r15)
    vmovupd %ymm7, 32(%r15)
    add $4, %rax
    jmp .Liloop_\@

.Litail_\@:                        /* leftover rows of a full 8-column block */
    cmp %rcx, %rax
    jge .Lnextj_\@
    mov %rax, %rbx
    shl $3, %rbx
    imul %r9, %rbx
    add %rsi, %rbx                 /* rbx = &A[i][0] */
    mov %rax, %r12
    imul %rbp, %r12                /* i*N8 */
    lea (%r12,%r11,8), %r12
    add %rdi, %r12                 /* &out[i][j0] */
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    lea (%rdx,%r11,8), %r15
    xor %r10, %r10
    .p2align 4
.Ltrowk_\@:
    vbroadcastsd (%rbx,%r10,8), %ymm2
    vmovupd (%r15), %ymm12
    vmovupd 32(%r15), %ymm13
    add %rbp, %r15
    vmulpd %ymm12, %ymm2, %ymm14
    vaddpd %ymm14, %ymm0, %ymm0
    vmulpd %ymm13, %ymm2, %ymm15
    vaddpd %ymm15, %ymm1, %ymm1
    add $1, %r10
    cmp %r9, %r10
    jl .Ltrowk_\@
    vmovupd %ymm0, (%r12)
    vmovupd %ymm1, 32(%r12)
    add $1, %rax
    jmp .Litail_\@
.Lnextj_\@:
    add $8, %r11
    jmp .Ljloop_\@

.Ljtail_\@:                        /* remaining 1..7 columns */
    mov %r8, %rax
    sub %r11, %rax                 /* rem = N - j0 */
    test %rax, %rax
    jz .Ldone_\@
    cmp $4, %rax
    jl .Lscal_\@
    /* first 4 leftover columns, vectorized over k, all rows */
    xor %rax, %rax
.Lvrow_\@:
    cmp %rcx, %rax
    jge .Lscal_\@
    mov %rax, %rbx
    shl $3, %rbx
    imul %r9, %rbx
    add %rsi, %rbx                 /* rbx = &A[i][0] */
    mov %rax, %r12
    imul %rbp, %r12
    lea (%r12,%r11,8), %r12
    add %rdi, %r12                 /* &out[i][j0] */
    vxorpd %ymm0, %ymm0, %ymm0
    lea (%rdx,%r11,8), %r15
    xor %r10, %r10
    .p2align 4
.Lvcolk_\@:
    vbroadcastsd (%rbx,%r10,8), %ymm2
    vmovupd (%r15), %ymm12
    add %rbp, %r15
    vmulpd %ymm12, %ymm2, %ymm14
    vaddpd %ymm14, %ymm0, %ymm0
    add $1, %r10
    cmp %r9, %r10
    jl .Lvcolk_\@
    vmovupd %ymm0, (%r12)
    add $1, %rax
    jmp .Lvrow_\@
.Lscal_\@:                         /* finally 1..3 columns, scalar dots */
    mov %r8, %rax
    sub %r11, %rax                 /* rem (recomputed) */
    cmp $4, %rax
    jl .Lscol_\@
    add $4, %r11                   /* scalar columns start at j0+4 */
    sub $4, %rax                   /* number of scalar columns */
.Lscol_\@:
    test %rax, %rax
    jz .Ldone_\@
    xor %r13, %r13                 /* i = 0 */
.Lsrow_\@:
    cmp %rcx, %r13
    jge .Lsnext_\@
    mov %r13, %rbx
    shl $3, %rbx
    imul %r9, %rbx
    add %rsi, %rbx                 /* rbx = &A[i][0] */
    mov %r13, %r12
    imul %rbp, %r12
    lea (%r12,%r11,8), %r12
    add %rdi, %r12                 /* &out[i][col] */
    vxorpd %xmm0, %xmm0, %xmm0
    lea (%rdx,%r11,8), %r15        /* &B[0][col] */
    xor %r10, %r10
    .p2align 4
.Lsk_\@:
    vmovsd (%rbx,%r10,8), %xmm1    /* A[i][k] */
    vmulsd (%r15), %xmm1, %xmm1    /* * B[k][col] */
    vaddsd %xmm1, %xmm0, %xmm0
    add %rbp, %r15
    add $1, %r10
    cmp %r9, %r10
    jl .Lsk_\@
    vmovsd %xmm0, (%r12)
    add $1, %r13
    jmp .Lsrow_\@
.Lsnext_\@:
    add $1, %r11
    sub $1, %rax
    jmp .Lscol_\@
.Ldone_\@:
.endm

/*
 * mm3(ni, nj, nk, nl, nm, E, A, B, F, C, D, G)
 * regs: rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
 * stack: +8 A, +16 B, +24 F, +32 C, +40 D, +48 G (after return address)
 */
mm3:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $104, %rsp                 /* keeps rsp 16-byte aligned for calls */

    mov %rdi, (%rsp)               /* ni */
    mov %rsi, 8(%rsp)              /* nj */
    mov %rdx, 16(%rsp)             /* nk */
    mov %rcx, 24(%rsp)             /* nl */
    mov %r8, 32(%rsp)              /* nm */
    mov %r9, 40(%rsp)              /* E */

    /* rsp = entry_rsp - 152, so stack args are at +160, +168, ... */
    /* E = A * B : out=E, A=A, B=B, M=ni, N=nj, K=nk */
    mov 40(%rsp), %rdi
    mov 160(%rsp), %rsi            /* A */
    mov 168(%rsp), %rdx            /* B */
    mov (%rsp), %rcx               /* ni */
    mov 8(%rsp), %r8               /* nj */
    mov 16(%rsp), %r9              /* nk */
    GEMM

    /* F = C * D : out=F, A=C, B=D, M=nj, N=nl, K=nm */
    mov 176(%rsp), %rdi            /* F */
    mov 184(%rsp), %rsi            /* C */
    mov 192(%rsp), %rdx            /* D */
    mov 8(%rsp), %rcx              /* nj */
    mov 24(%rsp), %r8              /* nl */
    mov 32(%rsp), %r9              /* nm */
    GEMM

    /* G = E * F : out=G, A=E, B=F, M=ni, N=nl, K=nj */
    mov 200(%rsp), %rdi            /* G */
    mov 40(%rsp), %rsi             /* E (as computed above) */
    mov 176(%rsp), %rdx            /* F (as computed above) */
    mov (%rsp), %rcx               /* ni */
    mov 24(%rsp), %r8              /* nl */
    mov 8(%rsp), %r9               /* nj */
    GEMM

    vzeroupper
    add $104, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size mm3, .-mm3
