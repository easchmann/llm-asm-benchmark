/*  double cg(long nx, long ny, long nz, long iters,
 *            const double *b, double *x, double *work);
 *
 *  Grid storage: point (i,j,k) lives at index (i*ny + j)*nz + k.
 *  N = nx*ny*nz.
 *  Scratch:  r = work + 0*N ,  p = work + N ,  q = work + 2N   (N doubles each)
 *
 *  Stack slots after "subq $200,%rsp":
 *      0  x        8  b       16  r       24  p       32  q
 *     40  N       48  iters   56  si      64  nz      72  nx
 *     80  ny      88  nz      96  rr     104  i      112  j
 *    120  8*nz   128  8*si   136  alpha  144  beta   152  rr_new
 */

        .text

/* ------------------------------------------------------------------ *
 *  APPLY_A :  v = A u   (7-point Laplacian, zero Dirichlet border)
 *      %rdi = source (u) , %rsi = destination (v)
 *      clobbers rax, rdx, rcx, rdi, rsi, r8-r11, xmm0, ymm0-3, ymm15
 * ------------------------------------------------------------------ */
        .macro  APPLY_A
        vbroadcastsd    .Lsix(%rip), %ymm15
        movq    64(%rsp), %rcx              /* rcx = nz = line length  */
        movq    %rdi, %rax                  /* u line pointer          */
        movq    %rsi, %rdx                  /* v line pointer          */
        movq    $0, 104(%rsp)               /* i = 0                   */
        movq    $0, 112(%rsp)               /* j = 0                   */

LAp_line\@:
        cmpq    $1, %rcx
        je      LAp_one\@

        /* --- k = 0 : v[0] = 6 u[0] - u[1] --- */
        movsd   (%rax), %xmm0
        mulsd   .Lsix(%rip), %xmm0
        subsd   8(%rax), %xmm0
        movsd   %xmm0, (%rdx)

        /* --- k = nz-1 --- */
        movsd   -8(%rax,%rcx,8), %xmm0
        mulsd   .Lsix(%rip), %xmm0
        subsd   -16(%rax,%rcx,8), %xmm0
        movsd   %xmm0, -8(%rdx,%rcx,8)

        /* --- interior k = 1 .. nz-2 --- */
        cmpq    $2, %rcx
        jle     LAp_stg\@
        movq    %rcx, %r9
        subq    $2, %r9                     /* count = nz-2            */
        leaq    8(%rax), %r10               /* &u[1]                   */
        leaq    8(%rdx), %r11               /* &v[1]                   */
        movq    %r9, %rdi
        andq    $3, %rdi                    /* scalar tail count       */
        shrq    $2, %r9
        je      LAp_ict\@
LAp_icv\@:
        vmovupd -8(%r10), %ymm1             /* u[k-1]                  */
        vmovupd (%r10),   %ymm2             /* u[k]                    */
        vmovupd 8(%r10),  %ymm3             /* u[k+1]                  */
        vmulpd  %ymm15, %ymm2, %ymm0
        vsubpd  %ymm1, %ymm0, %ymm0
        vsubpd  %ymm3, %ymm0, %ymm0
        vmovupd %ymm0, (%r11)
        addq    $32, %r10
        addq    $32, %r11
        decq    %r9
        jnz     LAp_icv\@
        testq   %rdi, %rdi
        je      LAp_stg\@
LAp_ict\@:
        movsd   (%r10), %xmm0
        mulsd   .Lsix(%rip), %xmm0
        subsd   -8(%r10), %xmm0
        subsd   8(%r10), %xmm0
        movsd   %xmm0, (%r11)
        addq    $8, %r10
        addq    $8, %r11
        decq    %rdi
        jnz     LAp_ict\@
        jmp     LAp_stg\@

LAp_one\@:                                  /* nz == 1                 */
        movsd   (%rax), %xmm0
        mulsd   .Lsix(%rip), %xmm0
        movsd   %xmm0, (%rdx)

/* ---- subtract the four neighbouring lines / planes ---- */
LAp_stg\@:
        /* j > 0 : previous line (one shorter stride in k) */
        movq    112(%rsp), %r9
        testq   %r9, %r9
        jz      LAp_b2\@
        movq    %rax, %r10
        subq    120(%rsp), %r10
        movq    %rdx, %r11
        movq    %rcx, %r9
        shrq    $2, %r9
        je      LB1t\@
LB1v\@:
        vmovupd (%r10), %ymm0
        vmovupd (%r11), %ymm1
        vsubpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%r11)
        addq    $32, %r10
        addq    $32, %r11
        decq    %r9
        jnz     LB1v\@
LB1t\@:
        movq    %rcx, %r9
        andq    $3, %r9
        je      LB1d\@
LB1s\@:
        movsd   (%r11), %xmm0
        subsd   (%r10), %xmm0
        movsd   %xmm0, (%r11)
        addq    $8, %r10
        addq    $8, %r11
        decq    %r9
        jnz     LB1s\@
LB1d\@:

LAp_b2\@:
        /* j < ny-1 : next line */
        movq    80(%rsp), %r9
        decq    %r9
        cmpq    %r9, 112(%rsp)
        jge     LAp_b3\@
        movq    %rax, %r10
        addq    120(%rsp), %r10
        movq    %rdx, %r11
        movq    %rcx, %r9
        shrq    $2, %r9
        je      LB2t\@
LB2v\@:
        vmovupd (%r10), %ymm0
        vmovupd (%r11), %ymm1
        vsubpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%r11)
        addq    $32, %r10
        addq    $32, %r11
        decq    %r9
        jnz     LB2v\@
LB2t\@:
        movq    %rcx, %r9
        andq    $3, %r9
        je      LB2d\@
LB2s\@:
        movsd   (%r11), %xmm0
        subsd   (%r10), %xmm0
        movsd   %xmm0, (%r11)
        addq    $8, %r10
        addq    $8, %r11
        decq    %r9
        jnz     LB2s\@
LB2d\@:

LAp_b3\@:
        /* i > 0 : same line in the previous plane */
        movq    104(%rsp), %r9
        testq   %r9, %r9
        jz      LAp_b4\@
        movq    %rax, %r10
        subq    128(%rsp), %r10
        movq    %rdx, %r11
        movq    %rcx, %r9
        shrq    $2, %r9
        je      LB3t\@
LB3v\@:
        vmovupd (%r10), %ymm0
        vmovupd (%r11), %ymm1
        vsubpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%r11)
        addq    $32, %r10
        addq    $32, %r11
        decq    %r9
        jnz     LB3v\@
LB3t\@:
        movq    %rcx, %r9
        andq    $3, %r9
        je      LB3d\@
LB3s\@:
        movsd   (%r11), %xmm0
        subsd   (%r10), %xmm0
        movsd   %xmm0, (%r11)
        addq    $8, %r10
        addq    $8, %r11
        decq    %r9
        jnz     LB3s\@
LB3d\@:

LAp_b4\@:
        /* i < nx-1 : same line in the next plane */
        movq    72(%rsp), %r9
        decq    %r9
        cmpq    %r9, 104(%rsp)
        jge     LAp_adv\@
        movq    %rax, %r10
        addq    128(%rsp), %r10
        movq    %rdx, %r11
        movq    %rcx, %r9
        shrq    $2, %r9
        je      LB4t\@
LB4v\@:
        vmovupd (%r10), %ymm0
        vmovupd (%r11), %ymm1
        vsubpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%r11)
        addq    $32, %r10
        addq    $32, %r11
        decq    %r9
        jnz     LB4v\@
LB4t\@:
        movq    %rcx, %r9
        andq    $3, %r9
        je      LB4d\@
LB4s\@:
        movsd   (%r11), %xmm0
        subsd   (%r10), %xmm0
        movsd   %xmm0, (%r11)
        addq    $8, %r10
        addq    $8, %r11
        decq    %r9
        jnz     LB4s\@
LB4d\@:

/* ---- next line / plane ---- */
LAp_adv\@:
        addq    120(%rsp), %rax
        addq    120(%rsp), %rdx
        movq    112(%rsp), %r9
        incq    %r9
        cmpq    80(%rsp), %r9
        jge     LAp_inc\@
        movq    %r9, 112(%rsp)
        jmp     LAp_line\@
LAp_inc\@:
        movq    $0, 112(%rsp)
        movq    104(%rsp), %r9
        incq    %r9
        cmpq    72(%rsp), %r9
        jge     LAp_done\@
        movq    %r9, 104(%rsp)
        jmp     LAp_line\@
LAp_done\@:
        .endm

/* ------------------------------------------------------------------ *
 *  DOTP : %r8 = a , %r9 = b , %rcx = N   ->   %xmm0 = a.b
 *      clobbers rax, rdx, r10, r11, xmm0-5, ymm0-5
 * ------------------------------------------------------------------ */
        .macro  DOTP
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        movq    %r8, %r10
        movq    %r9, %r11
        movq    %rcx, %rax
        shrq    $4, %rax                    /* 16 doubles per loop     */
        je      LDp_t\@
LDp_v\@:
        vmovupd   (%r10), %ymm4
        vmovupd   (%r11), %ymm5
        vmulpd    %ymm5, %ymm4, %ymm4
        vaddpd    %ymm4, %ymm0, %ymm0
        vmovupd  32(%r10), %ymm4
        vmovupd  32(%r11), %ymm5
        vmulpd    %ymm5, %ymm4, %ymm4
        vaddpd    %ymm4, %ymm1, %ymm1
        vmovupd  64(%r10), %ymm4
        vmovupd  64(%r11), %ymm5
        vmulpd    %ymm5, %ymm4, %ymm4
        vaddpd    %ymm4, %ymm2, %ymm2
        vmovupd  96(%r10), %ymm4
        vmovupd  96(%r11), %ymm5
        vmulpd    %ymm5, %ymm4, %ymm4
        vaddpd    %ymm4, %ymm3, %ymm3
        addq    $128, %r10
        addq    $128, %r11
        decq    %rax
        jnz     LDp_v\@
LDp_t\@:
        movq    %rcx, %rax
        andq    $15, %rax                   /* scalar tail             */
        je      LDp_d\@
LDp_s\@:
        movsd   (%r10), %xmm4
        mulsd   (%r11), %xmm4
        addsd   %xmm4, %xmm0
        addq    $8, %r10
        addq    $8, %r11
        decq    %rax
        jnz     LDp_s\@
LDp_d\@:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0
        .endm

/* ================================================================== */
        .globl  cg
        .type   cg, @function
cg:
        subq    $200, %rsp

        /* ---- save the 7 arguments ---- */
        movq    %rdi, 72(%rsp)              /* nx                      */
        movq    %rsi, 80(%rsp)              /* ny                      */
        movq    %rdx, 88(%rsp)              /* nz                      */
        movq    %rcx, 48(%rsp)              /* iters                   */
        movq    %r8,   8(%rsp)              /* b                       */
        movq    %r9,   0(%rsp)              /* x                       */
        movq    208(%rsp), %rax             /* work (7th arg)          */
        movq    %rax, 16(%rsp)              /* r = work                */

        /* ---- geometry ---- */
        movq    %rdx, 64(%rsp)              /* L = nz                  */
        leaq    (,%rdx,8), %rax             /* line step in bytes      */
        movq    %rax, 120(%rsp)
        movq    %rdx, %rax
        imulq   %rsi, %rax                  /* si = ny*nz              */
        movq    %rax, 56(%rsp)
        salq    $3, %rax                    /* plane step in bytes     */
        movq    %rax, 128(%rsp)
        movq    56(%rsp), %rax
        imulq   72(%rsp), %rax              /* N = nx*ny*nz            */
        movq    %rax, 40(%rsp)
        leaq    (,%rax,8), %rdx             /* 8*N                     */
        movq    16(%rsp), %rcx              /* r                       */
        leaq    (%rcx,%rdx), %rsi
        movq    %rsi, 24(%rsp)              /* p = r + N               */
        leaq    (%rsi,%rdx), %rsi
        movq    %rsi, 32(%rsp)              /* q = p + N               */

        /* ---- q = A x ,  r = b - q ,  p = r ---- */
        movq    0(%rsp), %rdi               /* u = x                   */
        movq    32(%rsp), %rsi              /* v = q                   */
        APPLY_A

        movq    40(%rsp), %rcx
        movq    8(%rsp), %r8                /* b                       */
        movq    32(%rsp), %r9               /* q                       */
        movq    16(%rsp), %r10              /* r                       */
        movq    24(%rsp), %r11              /* p                       */
        movq    %rcx, %rax
        shrq    $4, %rax                    /* 16 doubles per loop     */
        je      Linit_t
Linit_v:
        vmovupd   (%r8), %ymm0
        vsubpd    (%r9), %ymm0, %ymm0
        vmovupd  32(%r8), %ymm1
        vsubpd   32(%r9), %ymm1, %ymm1
        vmovupd  64(%r8), %ymm2
        vsubpd   64(%r9), %ymm2, %ymm2
        vmovupd  96(%r8), %ymm3
        vsubpd   96(%r9), %ymm3, %ymm3
        vmovupd  %ymm0,  (%r10)
        vmovupd  %ymm0,  (%r11)
        vmovupd  %ymm1, 32(%r10)
        vmovupd  %ymm1, 32(%r11)
        vmovupd  %ymm2, 64(%r10)
        vmovupd  %ymm2, 64(%r11)
        vmovupd  %ymm3, 96(%r10)
        vmovupd  %ymm3, 96(%r11)
        addq    $128, %r8
        addq    $128, %r9
        addq    $128, %r10
        addq    $128, %r11
        decq    %rax
        jnz     Linit_v
Linit_t:
        movq    %rcx, %rax
        andq    $15, %rax                   /* scalar tail             */
        je      Linit_d
Linit_s:
        movsd   (%r8), %xmm0
        subsd   (%r9), %xmm0
        movsd   %xmm0, (%r10)
        movsd   %xmm0, (%r11)
        addq    $8, %r8
        addq    $8, %r9
        addq    $8, %r10
        addq    $8, %r11
        decq    %rax
        jnz     Linit_s
Linit_d:

        /* ---- rr = r.r ---- */
        movq    16(%rsp), %r8
        movq    16(%rsp), %r9
        movq    40(%rsp), %rcx
        DOTP
        movsd   %xmm0, 96(%rsp)

/* =================== CG iterations =================== */
Liter:
        movq    48(%rsp), %rax
        testq   %rax, %rax
        jz      Ldone
        decq    %rax
        movq    %rax, 48(%rsp)

        /* q = A p */
        movq    24(%rsp), %rdi
        movq    32(%rsp), %rsi
        APPLY_A

        /* alpha = rr / (p.q) */
        movq    24(%rsp), %r8
        movq    32(%rsp), %r9
        movq    40(%rsp), %rcx
        DOTP
        movsd   96(%rsp), %xmm1
        divsd   %xmm0, %xmm1
        movsd   %xmm1, 136(%rsp)            /* alpha                   */

        /* x += alpha*p ,  r -= alpha*q */
        movq    40(%rsp), %rcx
        movq    0(%rsp), %r8                /* x                       */
        movq    24(%rsp), %r9               /* p                       */
        movq    16(%rsp), %r10              /* r                       */
        movq    32(%rsp), %r11              /* q                       */
        vbroadcastsd 136(%rsp), %ymm7
        movq    %rcx, %rax
        shrq    $2, %rax                    /* 4 doubles per loop      */
        je      Lupd_t
Lupd_v:
        vmovupd   (%r8), %ymm0
        vmovupd   (%r9), %ymm1
        vmovupd  (%r10), %ymm2
        vmovupd  (%r11), %ymm3
        vmulpd   %ymm7, %ymm1, %ymm1
        vmulpd   %ymm7, %ymm3, %ymm3
        vaddpd   %ymm1, %ymm0, %ymm0
        vsubpd   %ymm3, %ymm2, %ymm2
        vmovupd  %ymm0,  (%r8)
        vmovupd  %ymm2, (%r10)
        addq    $32, %r8
        addq    $32, %r9
        addq    $32, %r10
        addq    $32, %r11
        decq    %rax
        jnz     Lupd_v
Lupd_t:
        movq    %rcx, %rax
        andq    $3, %rax
        je      Lupd_d
Lupd_s:
        movsd   (%r8), %xmm0
        movsd   (%r9), %xmm1
        mulsd   136(%rsp), %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, (%r8)
        movsd   (%r10), %xmm2
        movsd   (%r11), %xmm3
        mulsd   136(%rsp), %xmm3
        subsd   %xmm3, %xmm2
        movsd   %xmm2, (%r10)
        addq    $8, %r8
        addq    $8, %r9
        addq    $8, %r10
        addq    $8, %r11
        decq    %rax
        jnz     Lupd_s
Lupd_d:

        /* rr_new = r.r ,  beta = rr_new / rr */
        movq    16(%rsp), %r8
        movq    16(%rsp), %r9
        movq    40(%rsp), %rcx
        DOTP
        movsd   %xmm0, 152(%rsp)            /* rr_new                  */
        divsd   96(%rsp), %xmm0             /* beta                    */
        movsd   %xmm0, 144(%rsp)

        /* p = r + beta*p */
        movq    24(%rsp), %r8               /* p                       */
        movq    16(%rsp), %r9               /* r                       */
        movq    40(%rsp), %rcx
        vbroadcastsd 144(%rsp), %ymm6
        movq    %rcx, %rax
        shrq    $2, %rax
        je      Lpv_t
Lpv_v:
        vmovupd   (%r8), %ymm0
        vmovupd   (%r9), %ymm1
        vmulpd   %ymm6, %ymm0, %ymm0
        vaddpd   %ymm1, %ymm0, %ymm0
        vmovupd  %ymm0, (%r8)
        addq    $32, %r8
        addq    $32, %r9
        decq    %rax
        jnz     Lpv_v
Lpv_t:
        movq    %rcx, %rax
        andq    $3, %rax
        je      Lpv_d
Lpv_s:
        movsd   (%r8), %xmm0
        mulsd   144(%rsp), %xmm0
        addsd   (%r9), %xmm0
        movsd   %xmm0, (%r8)
        addq    $8, %r8
        addq    $8, %r9
        decq    %rax
        jnz     Lpv_s
Lpv_d:

        /* rr = rr_new */
        movsd   152(%rsp), %xmm0
        movsd   %xmm0, 96(%rsp)

        jmp     Liter

Ldone:
        movsd   96(%rsp), %xmm0
        addq    $200, %rsp
        ret
        .size   cg, .-cg

        .section        .rodata
        .align  8
.Lsix:
        .double 6.0

        .section        .note.GNU-stack,"",@progbits
