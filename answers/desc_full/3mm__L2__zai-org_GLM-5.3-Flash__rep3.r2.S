/*
 * mm3 — G = (A*B)*(C*D)
 *
 * Layout (row-major, element (i,j) at i*c + j):
 *   A: ni x nk    B: nk x nj    -> E: ni x nj  (intermediate A*B)
 *   C: nj x nm    D: nm x nl    -> F: nj x nl  (intermediate C*D)
 *   G = E * F :     G: ni x nl  (output)
 *
 * Algorithm:
 *   Phase 1: E[i][j] = sum_k A[i][k] * B[k][j]
 *   Phase 2: F[j][l] = sum_m C[j][m] * D[m][l]
 *   Phase 3: G[i][l] = sum_j E[i][j] * F[j][l]
 *
 * Each phase is the classic "broadcast one scalar, scale a row into an
 * accumulator row" outer-product formulation, vectorized 4 doubles at a
 * time with AVX (vmulpd/vaddpd), with a scalar tail for the last 1..3
 * columns of each row.  Both helper macros advance their destination
 * pointer while working but RESTORE it to the START of the destination
 * row before returning, so repeated calls accumulate into the same row
 * and the caller advances to the next row explicitly at row end.
 *
 * GNU assembler, AT&T syntax, System V AMD64 ABI.
 */

    .text
    .globl mm3
    .type mm3, @function

/*
 * ZROW dst, len
 *   Zero the row of `len` doubles at (\dst).  \dst is temporarily
 *   advanced but restored to its original (row start) value at the end.
 *   Clobbers: rax, rcx, rdx, ymm0.
 */
.macro ZROW dst, len
    mov \dst, %rdx                /* save row start */
    mov \len, %rax
    mov %rax, %rcx
    shr $2, %rcx
    jz 2f
    vpxor %ymm0, %ymm0, %ymm0
1:  vmovupd %ymm0, (\dst)
    add $32, \dst
    dec %rcx
    jnz 1b
2:  and $3, %eax
    jz 4f
    mov %eax, %ecx
    xor %eax, %eax
3:  mov %rax, (\dst)
    add $8, \dst
    dec %ecx
    jnz 3b
4:  mov %rdx, \dst                /* restore dst to row start */
.endm

/*
 * UPDROW dst, src, len
 *   dst[i] += src[i] * broadcast_scalar   (scalar in all lanes of ymm1)
 *   for i in 0..len-1.  \src is advanced by 8*len; \dst is advanced
 *   internally but restored to its original (row start) value at the
 *   end, so repeated calls accumulate into the same destination row.
 *   Clobbers: rax, rcx, rdx, ymm0, ymm2; \src advanced.
 */
.macro UPDROW dst, src, len
    mov \dst, %rdx                /* save row start */
    mov \len, %rax
    mov %rax, %rcx
    shr $2, %rcx
    jz 2f
1:  vmovupd (\dst), %ymm0
    vmulpd (\src), %ymm1, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (\dst)
    add $32, \dst
    add $32, \src
    dec %rcx
    jnz 1b
2:  and $3, %eax
    jz 4f
    mov %eax, %ecx
3:  vmovsd (\src), %xmm0
    vmulsd %xmm1, %xmm0, %xmm0
    vaddsd (\dst), %xmm0, %xmm0
    vmovsd %xmm0, (\dst)
    add $8, \dst
    add $8, \src
    dec %ecx
    jnz 3b
4:  mov %rdx, \dst                /* restore dst to row start */
.endm

/*
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G)
 *
 * Args: ni rdi | nj rsi | nk rdx | nl rcx | nm r8 | E r9
 *       (stack, after return address): A +0, B +8, F +16, C +24, D +32, G +40
 *
 * Callee-saved registers used: rbx, r12, r13, r14, r15.
 *
 * Scratch register roles inside each phase:
 *   rbx : pointer to the start of the current destination row
 *   r13 : pointer walking the elements of the current row of the
 *         left multiplicand (A / C / E)
 *   r12 : one-past-the-end of that row
 *   r14 : pointer walking rows of the right multiplicand (B / D / F);
 *         UPDROW advances it by exactly one row per call
 *   r9  : base of the right multiplicand
 *   r10 : destination row length (nj / nl / nl)
 *   r15 : left multiplicand row length (nk / nm / nj)
 *   rdi : remaining row counter
 */
    .p2align 5
mm3:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $96, %rsp

    /* Stash all arguments in our frame. */
    mov %rdi, (%rsp)              /* ni */
    mov %rsi, 8(%rsp)             /* nj */
    mov %rdx, 16(%rsp)            /* nk */
    mov %rcx, 24(%rsp)            /* nl */
    mov %r8, 32(%rsp)             /* nm */
    mov %r9, 40(%rsp)             /* E  */
    mov 144(%rsp), %rax
    mov %rax, 48(%rsp)            /* A  */
    mov 152(%rsp), %rax
    mov %rax, 56(%rsp)            /* B  */
    mov 160(%rsp), %rax
    mov %rax, 64(%rsp)            /* F  */
    mov 168(%rsp), %rax
    mov %rax, 72(%rsp)            /* C  */
    mov 176(%rsp), %rax
    mov %rax, 80(%rsp)            /* D  */
    mov 184(%rsp), %rax
    mov %rax, 88(%rsp)            /* G  */

/* ---------------- Phase 1: E = A * B ---------------- */
    mov (%rsp), %rdi              /* ni */
    mov 8(%rsp), %r10             /* nj (E row length) */
    mov 16(%rsp), %r15            /* nk */
    mov 40(%rsp), %rbx            /* E  */
    mov 48(%rsp), %r13            /* A  */
    mov 56(%rsp), %r9             /* B  */
.Lp1_row:
    ZROW %rbx, %r10               /* zero current E row */
    lea (%r13,%r15,8), %r12       /* end of current A row */
    mov %r9, %r14                 /* first row of B */
.Lp1_k:
    cmp %r12, %r13
    jae .Lp1_rowend
    vbroadcastsd (%r13), %ymm1    /* a = A[i][k] */
    UPDROW %rbx, %r14, %r10       /* E row += a * B[k][:] */
    add $8, %r13
    jmp .Lp1_k
.Lp1_rowend:
    lea (%rbx,%r10,8), %rbx       /* advance to next E row */
    dec %rdi
    jnz .Lp1_row

/* ---------------- Phase 2: F = C * D ---------------- */
    mov 8(%rsp), %rdi             /* nj */
    mov 24(%rsp), %r10            /* nl (F row length) */
    mov 32(%rsp), %r15            /* nm */
    mov 64(%rsp), %rbx            /* F  */
    mov 72(%rsp), %r13            /* C  */
    mov 80(%rsp), %r9             /* D  */
.Lp2_row:
    ZROW %rbx, %r10               /* zero current F row */
    lea (%r13,%r15,8), %r12       /* end of current C row */
    mov %r9, %r14                 /* first row of D */
.Lp2_k:
    cmp %r12, %r13
    jae .Lp2_rowend
    vbroadcastsd (%r13), %ymm1    /* c = C[j][m] */
    UPDROW %rbx, %r14, %r10       /* F row += c * D[m][:] */
    add $8, %r13
    jmp .Lp2_k
.Lp2_rowend:
    lea (%rbx,%r10,8), %rbx       /* advance to next F row */
    dec %rdi
    jnz .Lp2_row

/* ---------------- Phase 3: G = E * F ---------------- */
    mov (%rsp), %rdi              /* ni */
    mov 8(%rsp), %r15             /* nj */
    mov 24(%rsp), %r10            /* nl (G row length) */
    mov 88(%rsp), %rbx            /* G  */
    mov 40(%rsp), %r13            /* E  */
    mov 64(%rsp), %r9             /* F  */
.Lp3_row:
    ZROW %rbx, %r10               /* zero current G row */
    lea (%r13,%r15,8), %r12       /* end of current E row */
    mov %r9, %r14                 /* first row of F */
.Lp3_k:
    cmp %r12, %r13
    jae .Lp3_rowend
    vbroadcastsd (%r13), %ymm1    /* e = E[i][j] */
    UPDROW %rbx, %r14, %r10       /* G row += e * F[j][:] */
    add $8, %r13
    jmp .Lp3_k
.Lp3_rowend:
    lea (%rbx,%r10,8), %rbx       /* advance to next G row */
    dec %rdi
    jnz .Lp3_row

    vzeroupper
    add $96, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size mm3, .-mm3
