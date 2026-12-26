/*
 *  double cg(long nx, long ny, long nz, long iters,
 *            const double *b, double *x, double *work);
 *
 *  Unpreconditioned conjugate gradient for  A x = b  with
 *      A = 3D 7-point Laplacian  (6*u at a point minus its six
 *      neighbours, neighbours outside the grid count as zero),
 *      grid index = (i*ny + j)*nz + k.
 *
 *  work layout (N = nx*ny*nz doubles):
 *      work + 0*N : r      (residual)
 *      work + 1*N : p      (search direction)
 *      work + 2*N : Ap     (A*p  (also used for A*x while starting up))
 *
 *  GNU assembler, AT&T syntax, x86-64 system V, AVX/AVX2 only, no calls.
 */

        .section        .rodata
        .align  8
.Lc_one:
        .double 1.0
.Lc_mone:
        .double -1.0
.Lc_six:
        .double 6.0

        .text
        .globl  cg
        .type   cg, @function

/* ---------------------------------------------------------------------
 *  Vector kernel macros
 *
 *  common convention:
 *      rdi  = ptr A     (advanced to A + 8n on exit)
 *      rsi  = ptr B     (advanced to B + 8n on exit)
 *      rax  = n         (number of doubles, preserved)
 *      xmm0 = scalar c  (preserved)
 *  clobbers: rcx and the ymm/xmm registers listed per macro
 * --------------------------------------------------------------------- */

        /*  A[i] = c * B[i]                                   */
        .macro  VSET
        vmovsd          %xmm0, -8(%rsp)         /* red zone scratch */
        vbroadcastsd    -8(%rsp), %ymm3
        movq            %rax, %rcx
        shrq            $2, %rcx
        testq           %rcx, %rcx
        jz              .Lvs_s\@
.Lvs_v\@:
        vmovupd         (%rsi), %ymm1
        vmulpd          %ymm3, %ymm1, %ymm1
        vmovupd         %ymm1, (%rdi)
        addq            $32, %rsi
        addq            $32, %rdi
        decq            %rcx
        jnz             .Lvs_v\@
.Lvs_s\@:
        movq            %rax, %rcx
        andq            $3, %rcx
        jz              .Lvs_e\@
.Lvs_t\@:
        vmovsd          (%rsi), %xmm1
        vmulsd          %xmm0, %xmm1, %xmm1
        vmovsd          %xmm1, (%rdi)
        addq            $8, %rsi
        addq            $8, %rdi
        decq            %rcx
        jnz             .Lvs_t\@
.Lvs_e\@:
        .endm

        /*  A[i] = A[i] + c * B[i]                            */
        .macro  VAXPY
        vmovsd          %xmm0, -8(%rsp)
        vbroadcastsd    -8(%rsp), %ymm3
        movq            %rax, %rcx
        shrq            $2, %rcx
        testq           %rcx, %rcx
        jz              .Lvx_s\@
.Lvx_v\@:
        vmovupd         (%rsi), %ymm1
        vmulpd          %ymm3, %ymm1, %ymm2
        vmovupd         (%rdi), %ymm1
        vaddpd          %ymm1, %ymm2, %ymm2
        vmovupd         %ymm2, (%rdi)
        addq            $32, %rsi
        addq            $32, %rdi
        decq            %rcx
        jnz             .Lvx_v\@
.Lvx_s\@:
        movq            %rax, %rcx
        andq            $3, %rcx
        jz              .Lvx_e\@
.Lvx_t\@:
        vmovsd          (%rsi), %xmm1
        vmulsd          %xmm0, %xmm1, %xmm1
        vaddsd          (%rdi), %xmm1, %xmm1
        vmovsd          %xmm1, (%rdi)
        addq            $8, %rsi
        addq            $8, %rdi
        decq            %rcx
        jnz             .Lvx_t\@
.Lvx_e\@:
        .endm

        /*  A[i] = B[i] + c * A[i]                            */
        .macro  VPYAB
        vmovsd          %xmm0, -8(%rsp)
        vbroadcastsd    -8(%rsp), %ymm3
        movq            %rax, %rcx
        shrq            $2, %rcx
        testq           %rcx, %rcx
        jz              .Lvp_s\@
.Lvp_v\@:
        vmovupd         (%rdi), %ymm1
        vmulpd          %ymm3, %ymm1, %ymm2
        vmovupd         (%rsi), %ymm1
        vaddpd          %ymm1, %ymm2, %ymm2
        vmovupd         %ymm2, (%rdi)
        addq            $32, %rsi
        addq            $32, %rdi
        decq            %rcx
        jnz             .Lvp_v\@
.Lvp_s\@:
        movq            %rax, %rcx
        andq            $3, %rcx
        jz              .Lvp_e\@
.Lvp_t\@:
        vmovsd          (%rdi), %xmm1
        vmulsd          %xmm0, %xmm1, %xmm1
        vaddsd          (%rsi), %xmm1, %xmm1
        vmovsd          %xmm1, (%rdi)
        addq            $8, %rsi
        addq            $8, %rdi
        decq            %rcx
        jnz             .Lvp_t\@
.Lvp_e\@:
        .endm

        /*  xmm0 = sum_i A[i]*B[i]                            */
        .macro  VDOT
        vxorpd          %ymm4, %ymm4, %ymm4
        vxorpd          %xmm5, %xmm5, %xmm5
        movq            %rax, %rcx
        shrq            $2, %rcx
        testq           %rcx, %rcx
        jz              .Lvd_s\@
.Lvd_v\@:
        vmovupd         (%rdi), %ymm1
        vmovupd         (%rsi), %ymm2
        vmulpd          %ymm2, %ymm1, %ymm3
        vaddpd          %ymm3, %ymm4, %ymm4
        addq            $32, %rdi
        addq            $32, %rsi
        decq            %rcx
        jnz             .Lvd_v\@
.Lvd_s\@:
        movq            %rax, %rcx
        andq            $3, %rcx
        jz              .Lvd_r\@
.Lvd_t\@:
        vmovsd          (%rdi), %xmm1
        vmulsd          (%rsi), %xmm1, %xmm1
        vaddsd          %xmm1, %xmm5, %xmm5
        addq            $8, %rdi
        addq            $8, %rsi
        decq            %rcx
        jnz             .Lvd_t\@
.Lvd_r\@:
        vextractf128    $0, %ymm4, %xmm1
        vextractf128    $1, %ymm4, %xmm2
        vaddpd          %xmm2, %xmm1, %xmm1
        vpermilpd       $1, %xmm1, %xmm2
        vaddsd          %xmm2, %xmm1, %xmm1
        vaddsd          %xmm5, %xmm1, %xmm0
        .endm

/* ---------------------------------------------------------------------
 *  LAPL :  out = A in   (7 point stencil)
 *
 *      r8  = in
 *      r9  = out
 *      r12 = N           r13 = nyz (= ny*nz)        r14 = nz
 *  clobbers rax, rcx, rdx, rsi, rdi, r10, r11 and the vector registers.
 *
 *  Neighbours outside the grid are zero: every directional contribution
 *  is applied to the interior part of the shifted arrays only.
 * --------------------------------------------------------------------- */
        .macro  LAPL
        /*  out = 6 * in  */
        movq            %r8, %rsi
        movq            %r9, %rdi
        movq            %r12, %rax
        vmovsd          .Lc_six(%rip), %xmm0
        VSET

        vmovsd          .Lc_mone(%rip), %xmm0           /* c = -1 */

        /* ---- i direction (whole array) ------------------------- */
        movq            %r12, %rdx
        subq            %r13, %rdx                      /* N - nyz      */
        jle             .Ll_idone\@                     /* nx == 1      */
        leaq            (%r9,%r13,8), %rdi
        movq            %r8, %rsi
        movq            %rdx, %rax
        VAXPY
        movq            %r12, %rdx
        subq            %r13, %rdx
        movq            %r9, %rdi
        leaq            (%r8,%r13,8), %rsi
        movq            %rdx, %rax
        VAXPY
.Ll_idone\@:

        /* ---- j direction (inside each i-block) ----------------- */
        movq            %r13, %rax
        subq            %r14, %rax                      /* nyz - nz     */
        jle             .Ll_jdone\@                     /* ny == 1      */
        leaq            (%r9,%r12,8), %rdx              /* end of out   */
        movq            %r8, %r10
        movq            %r9, %r11
.Ll_jloop\@:
        movq            %r13, %rax
        subq            %r14, %rax
        leaq            (%r11,%r14,8), %rdi             /* out + nz     */
        movq            %r10, %rsi                      /* in           */
        VAXPY
        movq            %r13, %rax
        subq            %r14, %rax
        movq            %r11, %rdi                      /* out          */
        leaq            (%r10,%r14,8), %rsi             /* in + nz      */
        VAXPY
        leaq            (%r10,%r13,8), %r10
        leaq            (%r11,%r13,8), %r11
        cmpq            %rdx, %r11
        jb              .Ll_jloop\@
.Ll_jdone\@:

        /* ---- k direction (inside each row) -------------------- */
        movq            %r14, %rax
        decq            %rax
        jle             .Ll_kdone\@                     /* nz == 1     */
        leaq            (%r9,%r12,8), %rdx
        movq            %r8, %r10
        movq            %r9, %r11
.Ll_kloop\@:
        movq            %r14, %rax
        decq            %rax
        leaq            8(%r11), %rdi                   /* out + 1     */
        movq            %r10, %rsi                      /* in          */
        VAXPY
        movq            %r14, %rax
        decq            %rax
        movq            %r11, %rdi                      /* out         */
        leaq            8(%r10), %rsi                   /* in + 1      */
        VAXPY
        leaq            (%r10,%r14,8), %r10
        leaq            (%r11,%r14,8), %r11
        cmpq            %rdx, %r11
        jb              .Ll_kloop\@
.Ll_kdone\@:
        .endm

/* =====================================================================
 *   cg
 * ===================================================================== */
cg:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    56(%rsp), %rbp                  /* work (7th argument) */
        subq    $112, %rsp

        /* stack layout (offsets from %rsp):
         *   0  : N      8  : nyz     16 : nz
         *  24  : b      32 : x
         *  40  : r      48 : p       56 : Ap
         *  64  : rsold  72 : alpha   80 : iters
         */
        movq    %r8,   24(%rsp)                 /* b        */
        movq    %r9,   32(%rsp)                 /* x        */
        movq    %rcx,  80(%rsp)                 /* iters    */
        movq    %rcx,  %r15

        /*  nyz = ny*nz ;  N = nx*ny*nz                                 */
        movq    %rdx, %r14                      /* r14 = nz             */
        movq    %rdx, 16(%rsp)
        imulq   %rsi, %rdx                      /* rdx = ny*nz          */
        movq    %rdx, %r13
        movq    %rdx, 8(%rsp)
        imulq   %rdx, %rdi                      /* rdi = N              */
        movq    %rdi, %r12
        movq    %rdi, 0(%rsp)

        /*  split work  */
        movq    %rbp, 40(%rsp)                  /* r  = work + 0*N      */
        leaq    (%rbp,%r12,8), %rax
        movq    %rax, 48(%rsp)                  /* p  = work + 1*N      */
        leaq    (%rax,%r12,8), %rax
        movq    %rax, 56(%rsp)                  /* Ap = work + 2*N      */

        /* ---- initialise: Ap = A x ,  r = b - A x ,  p = r ---- */
        movq    32(%rsp), %r8                   /* in  = x              */
        movq    56(%rsp), %r9                   /* out = Ap             */
        LAPL

        movq    40(%rsp), %rdi
        movq    24(%rsp), %rsi
        movq    %r12, %rax
        vmovsd  .Lc_one(%rip), %xmm0
        VSET                                    /* r = b                */

        movq    40(%rsp), %rdi
        movq    56(%rsp), %rsi
        movq    %r12, %rax
        vmovsd  .Lc_mone(%rip), %xmm0
        VAXPY                                   /* r -= Ap              */

        movq    48(%rsp), %rdi
        movq    40(%rsp), %rsi
        movq    %r12, %rax
        vmovsd  .Lc_one(%rip), %xmm0
        VSET                                    /* p = r                */

        /* ---- rsold = r . r ---- */
        movq    40(%rsp), %rdi
        movq    %rdi, %rsi
        movq    %r12, %rax
        VDOT
        vmovsd  %xmm0, 64(%rsp)

        testq   %r15, %r15
        jle     .Lcg_done

        /* ================= CG iterations ================= */
.Lcg_loop:
        /* Ap = A p */
        movq    48(%rsp), %r8
        movq    56(%rsp), %r9
        LAPL

        /* pAp = p . Ap */
        movq    48(%rsp), %rdi
        movq    56(%rsp), %rsi
        movq    %r12, %rax
        VDOT                                    /* xmm0 = pAp           */

        /* alpha = rsold / pAp */
        vmovsd  64(%rsp), %xmm1
        vdivsd  %xmm0, %xmm1, %xmm2
        vmovsd  %xmm2, 72(%rsp)

        /* x += alpha * p */
        movq    32(%rsp), %rdi
        movq    48(%rsp), %rsi
        movq    %r12, %rax
        vmovsd  72(%rsp), %xmm0
        VAXPY

        /* r -= alpha * Ap */
        movq    40(%rsp), %rdi
        movq    56(%rsp), %rsi
        movq    %r12, %rax
        vmovsd  72(%rsp), %xmm0
        vmulsd  .Lc_mone(%rip), %xmm0, %xmm0    /* -alpha               */
        VAXPY

        /* rsnew = r . r */
        movq    40(%rsp), %rdi
        movq    %rdi, %rsi
        movq    %r12, %rax
        VDOT

        /* beta = rsnew / rsold */
        vmovsd  64(%rsp), %xmm1
        vdivsd  %xmm1, %xmm0, %xmm2
        vmovsd  %xmm0, 64(%rsp)

        /* p = r + beta * p */
        movq    48(%rsp), %rdi
        movq    40(%rsp), %rsi
        movq    %r12, %rax
        vmovapd %xmm2, %xmm0
        VPYAB

        decq    %r15
        jnz     .Lcg_loop

.Lcg_done:
        vmovsd  64(%rsp), %xmm0                 /* return r . r         */
        vzeroupper
        addq    $112, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   cg, .-cg

        .section        .note.GNU-stack,"",@progbits
