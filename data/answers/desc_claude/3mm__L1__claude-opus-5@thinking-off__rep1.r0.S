/* call-id: 473796 */
    .text
    .globl mm3
    .type  mm3, @function

/*
 *  void mm3(long ni, long nj, long nk, long nl, long nm,
 *           double *E, const double *A, const double *B,
 *           double *F, const double *C, const double *D,
 *           double *G);
 *
 *    E(ni x nj) = A(ni x nk) * B(nk x nj)
 *    F(nj x nl) = C(nj x nm) * D(nm x nl)
 *    G(ni x nl) = E(ni x nj) * F(nj x nl)
 *
 *  Implemented with one internal GEMM kernel, entered by `jmp` and
 *  returned from by `jmp *%rbp` (no call/ret to any other function).
 *
 *  Kernel contract:
 *     %rdi = M        rows of dest / rows of lhs
 *     %rsi = N        cols of dest / cols of rhs
 *     %rdx = K        cols of lhs / rows of rhs
 *     %r8  = lhs pointer   (M x K, row major)
 *     %r9  = rhs pointer   (K x N, row major)
 *     %rcx = dest pointer  (M x N, row major)
 *     %rbp = return address (jump target)
 *  Clobbers: rax, rbx, rdi, rsi, rdx, rcx, r8, r9, r10, r11,
 *            r12, r13, r14, r15, ymm0-ymm7
 */

mm3:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $56, %rsp

    /* ---- stash the arguments in our frame ---------------------- */
    /*  incoming:
     *    rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
     *    stack (after 7 pushes + sub): see offsets below
     *    112(%rsp)=A 120(%rsp)=B 128(%rsp)=F
     *    136(%rsp)=C 144(%rsp)=D 152(%rsp)=G
     */
    movq    %rdi,  0(%rsp)      /* ni */
    movq    %rsi,  8(%rsp)      /* nj */
    movq    %rdx, 16(%rsp)      /* nk */
    movq    %rcx, 24(%rsp)      /* nl */
    movq    %r8,  32(%rsp)      /* nm */
    movq    %r9,  40(%rsp)      /* E  */

    movq    112(%rsp), %rax
    movq    %rax, 48(%rsp)      /* A  */

    /* ===== 1st product:  E = A * B   (ni x nj, inner nk) ========= */
    movq     0(%rsp), %rdi      /* M = ni */
    movq     8(%rsp), %rsi      /* N = nj */
    movq    16(%rsp), %rdx      /* K = nk */
    movq    48(%rsp), %r8       /* lhs = A */
    movq   120(%rsp), %r9       /* rhs = B */
    movq    40(%rsp), %rcx      /* dst = E */
    leaq    .Lret1(%rip), %rbp
    jmp     .Lgemm
.Lret1:

    /* ===== 2nd product:  F = C * D   (nj x nl, inner nm) ========= */
    movq     8(%rsp), %rdi      /* M = nj */
    movq    24(%rsp), %rsi      /* N = nl */
    movq    32(%rsp), %rdx      /* K = nm */
    movq   136(%rsp), %r8       /* lhs = C */
    movq   144(%rsp), %r9       /* rhs = D */
    movq   128(%rsp), %rcx      /* dst = F */
    leaq    .Lret2(%rip), %rbp
    jmp     .Lgemm
.Lret2:

    /* ===== 3rd product:  G = E * F   (ni x nl, inner nj) ========= */
    movq     0(%rsp), %rdi      /* M = ni */
    movq    24(%rsp), %rsi      /* N = nl */
    movq     8(%rsp), %rdx      /* K = nj */
    movq    40(%rsp), %r8       /* lhs = E */
    movq   128(%rsp), %r9       /* rhs = F */
    movq   152(%rsp), %rcx      /* dst = G */
    leaq    .Lret3(%rip), %rbp
    jmp     .Lgemm
.Lret3:

    vzeroupper
    addq    $56, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret


/* ================================================================= *
 *  Internal GEMM kernel:  dst[M x N] = lhs[M x K] * rhs[K x N]
 *
 *  Loop order i, k, j:  for each output row we first zero it, then
 *  accumulate rank-1 updates  dst_row += lhs[i][k] * rhs_row[k].
 *  Both rhs rows and the dst row are walked contiguously, which is
 *  cache friendly and vectorises cleanly with 256-bit AVX.
 * ================================================================= */
    .p2align 5
.Lgemm:
    testq   %rdi, %rdi
    jle     .Lgemm_done
    testq   %rsi, %rsi
    jle     .Lgemm_done

    movq    %rsi, %r10
    shlq    $3, %r10            /* r10 = N*8  : rhs / dst row stride */
    movq    %rdx, %r11
    shlq    $3, %r11            /* r11 = K*8  : lhs row stride       */

    /* r14 = N rounded down to multiple of 8 (main vector trip) */
    movq    %rsi, %r14
    andq    $-8, %r14

.Lgemm_i:
    /* ---------- zero the destination row: dst[0..N-1] = 0 -------- */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
    cmpq    %r14, %rax
    jae     .Lzero_tail
.Lzero_vec:
    vmovupd %ymm0,   (%rcx,%rax,8)
    vmovupd %ymm0, 32(%rcx,%rax,8)
    addq    $8, %rax
    cmpq    %r14, %rax
    jb      .Lzero_vec
.Lzero_tail:
    cmpq    %rsi, %rax
    jae     .Lzero_end
.Lzero_sc:
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jb      .Lzero_sc
.Lzero_end:

    /* ---------- accumulate over k -------------------------------- */
    testq   %rdx, %rdx
    jle     .Lgemm_i_next

    movq    %r9,  %r12          /* r12 = &rhs[k][0], k = 0 */
    xorq    %r13, %r13          /* r13 = k                 */

.Lgemm_k:
    vbroadcastsd (%r8,%r13,8), %ymm1    /* a = lhs[i][k] */

    xorq    %rax, %rax
    cmpq    %r14, %rax
    jae     .Lk_tail

    .p2align 4
.Lk_vec:
    vmovupd   (%r12,%rax,8), %ymm2
    vmovupd 32(%r12,%rax,8), %ymm3
    vmulpd  %ymm1, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vmovupd   (%rcx,%rax,8), %ymm4
    vmovupd 32(%rcx,%rax,8), %ymm5
    vaddpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm3, %ymm5, %ymm5
    vmovupd %ymm4,   (%rcx,%rax,8)
    vmovupd %ymm5, 32(%rcx,%rax,8)
    addq    $8, %rax
    cmpq    %r14, %rax
    jb      .Lk_vec

.Lk_tail:
    cmpq    %rsi, %rax
    jae     .Lk_next
.Lk_sc:
    vmovsd  (%r12,%rax,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  (%rcx,%rax,8), %xmm4
    vaddsd  %xmm2, %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jb      .Lk_sc

.Lk_next:
    addq    %r10, %r12          /* next rhs row */
    incq    %r13
    cmpq    %rdx, %r13
    jb      .Lgemm_k

.Lgemm_i_next:
    addq    %r11, %r8           /* next lhs row */
    addq    %r10, %rcx          /* next dst row */
    decq    %rdi
    jnz     .Lgemm_i

.Lgemm_done:
    jmp     *%rbp

    .size   mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
