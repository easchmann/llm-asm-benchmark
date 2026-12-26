/* mm3 : G = (A*B) * (C*D)  with E = A*B, F = C*D
 *
 *   A: ni x nk    B: nk x nj    ->  E: ni x nj
 *   C: nj x nm    D: nm x nl    ->  F: nj x nl
 *   E: ni x nj    F: nj x nl    ->  G: ni x nl
 *
 * All row-major.  x86-64 System V, AVX/AVX2 only (no FMA, no AVX-512).
 */

        .text
        .globl  mm3
        .type   mm3,@function

/* ------------------------------------------------------------------
 * Macro GEMM Mv, Kv, Nv, Xv, Yv, Ov
 *
 *   Ov[M x N] = Xv[M x K] * Yv[K x N]      (row-major, overwrite)
 *
 * Mv..Ov are memory operands (stack slots, %rbp-relative) holding
 * the values; they are loaded into registers at the start.
 *
 * Internal registers:
 *   r8 = M   r9 = K   r10 = N
 *   r11 = X   rbx = Y   r12 = O
 *   r13 = K*8 (X row stride)   r14 = N*8 (Y / O row stride)
 *   rsi = i   rdi = j   rcx = k   rax,rdx,r15 = temps
 *   OROW (= -8(%rbp)) holds &O[i][0] for the current row.
 * ------------------------------------------------------------------ */

/* local frame slot used as scratch by the macro */
#define OROW  -8(%rbp)

.macro GEMM Mv, Kv, Nv, Xv, Yv, Ov
        movq    \Mv,  %r8
        movq    \Kv,  %r9
        movq    \Nv,  %r10
        movq    \Xv,  %r11
        movq    \Yv,  %rbx
        movq    \Ov,  %r12

        testq   %r8,  %r8
        jle     9f
        testq   %r10, %r10
        jle     9f

        movq    %r9,  %r13
        shlq    $3,   %r13                  /* K*8 */
        movq    %r10, %r14
        shlq    $3,   %r14                  /* N*8 */

        xorq    %rsi, %rsi                  /* i = 0 */

        /* ---------------- row loop ---------------- */
1:
        movq    %rsi, %rax
        imulq   %r13, %rax
        leaq    (%r11,%rax), %r15           /* r15 = &X[i][0] */
        movq    %rsi, %rax
        imulq   %r14, %rax
        addq    %r12, %rax
        movq    %rax, OROW                  /* &O[i][0] */

        xorq    %rdi, %rdi                  /* j = 0 */

        /* ---------- 8 columns per iteration ---------- */
2:
        leaq    8(%rdi), %rax
        cmpq    %r10, %rax
        jg      4f                          /* -> j4 block */

        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

        leaq    (%rbx,%rdi,8), %rdx         /* &Y[0][j] */
        xorq    %rcx, %rcx
        movq    %r9,  %rax
        andq    $-2,  %rax                  /* K & ~1 */
        jz      31f
3:
        vbroadcastsd (%r15,%rcx,8), %ymm4
        vmulpd  (%rdx),   %ymm4, %ymm6
        vmulpd  32(%rdx), %ymm4, %ymm7
        vaddpd  %ymm6, %ymm0, %ymm0
        vaddpd  %ymm7, %ymm1, %ymm1
        addq    %r14, %rdx

        vbroadcastsd 8(%r15,%rcx,8), %ymm5
        vmulpd  (%rdx),   %ymm5, %ymm6
        vmulpd  32(%rdx), %ymm5, %ymm7
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3
        addq    %r14, %rdx

        addq    $2,   %rcx
        cmpq    %rax, %rcx
        jl      3b
31:                                         /* odd k remainder */
        cmpq    %r9,  %rcx
        jge     32f
        vbroadcastsd (%r15,%rcx,8), %ymm4
        vmulpd  (%rdx),   %ymm4, %ymm6
        vmulpd  32(%rdx), %ymm4, %ymm7
        vaddpd  %ymm6, %ymm0, %ymm0
        vaddpd  %ymm7, %ymm1, %ymm1
32:
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm1, %ymm1
        movq    OROW, %rdx
        vmovupd %ymm0, (%rdx,%rdi,8)
        vmovupd %ymm1, 32(%rdx,%rdi,8)
        addq    $8,   %rdi
        jmp     2b

        /* ---------- 4 columns ---------- */
4:
        leaq    4(%rdi), %rax
        cmpq    %r10, %rax
        jg      6f                          /* -> scalar tail */

        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm2, %ymm2, %ymm2
        leaq    (%rbx,%rdi,8), %rdx
        xorq    %rcx, %rcx
        movq    %r9,  %rax
        andq    $-2,  %rax
        jz      51f
5:
        vbroadcastsd (%r15,%rcx,8), %ymm4
        vmulpd  (%rdx), %ymm4, %ymm6
        vaddpd  %ymm6, %ymm0, %ymm0
        addq    %r14, %rdx

        vbroadcastsd 8(%r15,%rcx,8), %ymm5
        vmulpd  (%rdx), %ymm5, %ymm7
        vaddpd  %ymm7, %ymm2, %ymm2
        addq    %r14, %rdx

        addq    $2,   %rcx
        cmpq    %rax, %rcx
        jl      5b
51:
        cmpq    %r9,  %rcx
        jge     52f
        vbroadcastsd (%r15,%rcx,8), %ymm4
        vmulpd  (%rdx), %ymm4, %ymm6
        vaddpd  %ymm6, %ymm0, %ymm0
52:
        vaddpd  %ymm2, %ymm0, %ymm0
        movq    OROW, %rdx
        vmovupd %ymm0, (%rdx,%rdi,8)
        addq    $4,   %rdi

        /* ---------- scalar tail ---------- */
6:
        cmpq    %r10, %rdi
        jge     8f

        vxorpd  %xmm0, %xmm0, %xmm0
        vxorpd  %xmm2, %xmm2, %xmm2
        leaq    (%rbx,%rdi,8), %rdx
        xorq    %rcx, %rcx
        movq    %r9,  %rax
        andq    $-2,  %rax
        jz      71f
7:
        vmovsd  (%r15,%rcx,8), %xmm4
        vmulsd  (%rdx), %xmm4, %xmm6
        vaddsd  %xmm6, %xmm0, %xmm0
        addq    %r14, %rdx

        vmovsd  8(%r15,%rcx,8), %xmm5
        vmulsd  (%rdx), %xmm5, %xmm7
        vaddsd  %xmm7, %xmm2, %xmm2
        addq    %r14, %rdx

        addq    $2,   %rcx
        cmpq    %rax, %rcx
        jl      7b
71:
        cmpq    %r9,  %rcx
        jge     72f
        vmovsd  (%r15,%rcx,8), %xmm4
        vmulsd  (%rdx), %xmm4, %xmm6
        vaddsd  %xmm6, %xmm0, %xmm0
72:
        vaddsd  %xmm2, %xmm0, %xmm0
        movq    OROW, %rdx
        vmovsd  %xmm0, (%rdx,%rdi,8)
        incq    %rdi
        jmp     6b

8:                                          /* row done */
        incq    %rsi
        cmpq    %r8,  %rsi
        jl      1b
9:
.endm

/* ==================================================================
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D,
 *          double *G)
 *
 * Register args: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
 * Stack args at entry (relative to return address at 0(%rsp)):
 *   8(%rsp)=A, 16(%rsp)=B, 24(%rsp)=F, 32(%rsp)=C, 40(%rsp)=D, 48(%rsp)=G
 *
 * Prologue: push the 5 callee-saved GPRs FIRST, then establish the
 * frame pointer and allocate locals below it, so that the local slots
 * can never alias the saved-register area.
 *
 *   after  pushq rbx,r12,r13,r14,r15  (40 bytes)
 *   then   pushq rbp ; movq rsp,rbp   -> stack args at 56+8+... from rbp
 *
 * Layout once %rbp is set:
 *   0(%rbp)    = saved rbp
 *   8(%rbp)    = saved r15
 *   16(%rbp)   = saved r14
 *   24(%rbp)   = saved r13
 *   32(%rbp)   = saved r12
 *   40(%rbp)   = saved rbx
 *   48(%rbp)   = return address
 *   56(%rbp)   = A    64(%rbp) = B    72(%rbp) = F
 *   80(%rbp)   = C    88(%rbp) = D    96(%rbp) = G
 * Locals live at negative offsets from %rbp (fresh, unused space).
 * ================================================================== */
mm3:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        pushq   %rbp
        movq    %rsp, %rbp
        subq    $128, %rsp              /* locals; 16B-aligned */

        /* --- save all parameters into local stack slots ---
         *  -8(%rbp)  : scratch (OROW, used by GEMM)
         * -16(%rbp)  : ni      -48(%rbp) : E
         * -24(%rbp)  : nj      -56(%rbp) : A
         * -32(%rbp)  : nk      -64(%rbp) : B
         * -40(%rbp)  : nl      -72(%rbp) : F
         * -80(%rbp)  : nm      -88(%rbp) : C
         * -96(%rbp)  : D      -104(%rbp) : G
         */
        movq    %rdi, -16(%rbp)         /* ni */
        movq    %rsi, -24(%rbp)         /* nj */
        movq    %rdx, -32(%rbp)         /* nk */
        movq    %rcx, -40(%rbp)         /* nl */
        movq    %r8,  -80(%rbp)         /* nm */
        movq    %r9,  -48(%rbp)         /* E  */

        movq    56(%rbp), %rax
        movq    %rax, -56(%rbp)         /* A */
        movq    64(%rbp), %rax
        movq    %rax, -64(%rbp)         /* B */
        movq    72(%rbp), %rax
        movq    %rax, -72(%rbp)         /* F */
        movq    80(%rbp), %rax
        movq    %rax, -88(%rbp)         /* C */
        movq    88(%rbp), %rax
        movq    %rax, -96(%rbp)         /* D */
        movq    96(%rbp), %rax
        movq    %rax, -104(%rbp)        /* G */

        /* E[ni x nj] = A[ni x nk] * B[nk x nj] */
        GEMM -16(%rbp), -32(%rbp), -24(%rbp), -56(%rbp), -64(%rbp), -48(%rbp)

        /* F[nj x nl] = C[nj x nm] * D[nm x nl] */
        GEMM -24(%rbp), -80(%rbp), -40(%rbp), -88(%rbp), -96(%rbp), -72(%rbp)

        /* G[ni x nl] = E[ni x nj] * F[nj x nl] */
        GEMM -16(%rbp), -24(%rbp), -40(%rbp), -48(%rbp), -72(%rbp), -104(%rbp)

        vzeroupper
        movq    %rbp, %rsp
        popq    %rbp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   mm3, .-mm3
        .section .note.GNU-stack,"",@progbits
