/*
 *  cg - unpreconditioned conjugate gradient for the 3D 7-point Laplacian
 *
 *  double cg(long nx, long ny, long nz, long iters,
 *            const double *b, double *x, double *work);
 *
 *  work layout:  0 .. N-1     : r
 *                N .. 2N-1    : p
 *               2N .. 3N-1    : Ap          (N = nx*ny*nz)
 *
 *  AT&T syntax, SysV ABI, x86-64, AVX/AVX2 only, no calls.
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

/* =====================================================================
 *   helper macros
 *
 *   BMUL :  di[i] = c * si[i]           di=rdi  si=rsi  n=rax  c=xmm0
 *   BADD :  di[i] += c * si[i]          di=rdi  si=rsi  n=rax  c=xmm0
 *   BDOT :  xmm0 = sum_i di[i]*si[i]    di=rdi  si=rsi  n=rax
 *
 *   All of them only touch rax,rcx,rdi,rsi and ymm1..ymm4 / xmm1..xmm5.
 * ===================================================================== */

        /* ---- dst = c * src ---------------------------------------- */
        .macro  BMUL
        vmovsd          %xmm0, -8(%rsp)         /* red zone scratch     */
        vbroadcastsd    -8(%rsp), %ymm3
        movq            %rax, %rcx
        sarq            $2, %rcx                /* n / 4                */
        testq           %rcx, %rcx
        jz              .Lbm_s\@
.Lbm_v\@:
        vmovupd         (%rsi), %ymm1
        vmulpd          %ymm3, %ymm1, %ymm2
        vmovupd         %ymm2, (%rdi)
        addq            $32, %rsi
        addq            $32, %rdi
        decq            %rcx
        jnz             .Lbm_v\@
.Lbm_s\@:
        movq            %rax, %rcx
        andq            $3, %rcx                /* n % 4                */
        jz              .Lbm_d\@
.Lbm_t\@:
        vmovsd          (%rsi), %xmm1
        vmulsd          %xmm0, %xmm1, %xmm1
        vmovsd          %xmm1, (%rdi)
        addq            $8, %rsi
        addq            $8, %rdi
        decq            %rcx
        jnz             .Lbm_t\@
.Lbm_d\@:
        .endm

        /* ---- dst += c * src --------------------------------------- */
        .macro  BADD
        vmovsd          %xmm0, -8(%rsp)
        vbroadcastsd    -8(%rsp), %ymm3
        movq            %rax, %rcx
        sarq            $2, %rcx
        testq           %rcx, %rcx
        jz              .Lba_s\@
.Lba_v\@:
        vmovupd         (%rsi), %ymm1
        vmulpd          %ymm3, %ymm1, %ymm2
        vmovupd         (%rdi), %ymm1
        vaddpd          %ymm1, %ymm2, %ymm2
        vmovupd         %ymm2, (%rdi)
        addq            $32, %rsi
        addq            $32, %rdi
        decq            %rcx
        jnz             .Lba_v\@
.Lba_s\@:
        movq            %rax, %rcx
        andq            $3, %rcx
        jz              .Lba_d\@
.Lba_t\@:
        vmovsd          (%rsi), %xmm1
        vmulsd          %xmm0, %xmm1, %xmm1
        vaddsd          (%rdi), %xmm1, %xmm1
        vmovsd          %xmm1, (%rdi)
        addq            $8, %rsi
        addq            $8, %rdi
        decq            %rcx
        jnz             .Lba_t\@
.Lba_d\@:
        .endm

        /* ---- dot product -> xmm0 ---------------------------------- */
        .macro  BDOT
        vxorpd          %ymm4, %ymm4, %ymm4
        vxorpd          %xmm5, %xmm5, %xmm5
        movq            %rax, %rcx
        sarq            $2, %rcx
        testq           %rcx, %rcx
        jz              .Lbd_s\@
.Lbd_v\@:
        vmovupd         (%rdi), %ymm1
        vmovupd         (%rsi), %ymm2
        vmulpd          %ymm2, %ymm1, %ymm3
        vaddpd          %ymm3, %ymm4, %ymm4
        addq            $32, %rdi
        addq            $32, %rsi
        decq            %rcx
        jnz             .Lbd_v\@
.Lbd_s\@:
        movq            %rax, %rcx
        andq            $3, %rcx
        jz              .Lbd_r\@
.Lbd_t\@:
        vmovsd          (%rdi), %xmm1
        vmulsd          (%rsi), %xmm1, %xmm1
        vaddsd          %xmm1, %xmm5, %xmm5
        addq            $8, %rdi
        addq            $8, %rsi
        decq            %rcx
        jnz             .Lbd_t\@
.Lbd_r\@:
        vextractf128    $1, %ymm4, %xmm1
        vaddpd          %xmm1, %ymm4, %xmm1
        vunpckhpd       %xmm1, %xmm1, %xmm2
        vaddsd          %xmm2, %xmm1, %xmm1
        vaddsd          %xmm5, %xmm1, %xmm0
        .endm

        /* =============================================================
         *    Laplacian:  out = A in     (7 point stencil)
         *
         *    r8  = in   (const double *)
         *    r9  = out  (double *)
         *    r12 = N      r13 = nyz (= ny*nz)      r14 = nz
         *    clobbers rax,rcx,rdx,rsi,rdi,r10,r11 (and vector regs)
         *
         *    Neighbours outside the grid are zero, which is achieved by
         *    splitting the three contributions into shifted sub-arrays:
         *
         *      out = 6*in
         *      out[z]        -= in[z-1]  (z>0)   <-->  shifted array cut
         *      out[z]        -= in[z+1]
         *      ... same for the y and x directions ...
         * ============================================================= */
        .macro  LAPL
        /* out = 6 * in */
        movq            %r8, %rsi
        movq            %r9, %rdi
        movq            %r12, %rax
        vmovsd          .Lc_six(%rip), %xmm0
        BMUL
        vmovsd          .Lc_mone(%rip), %xmm0          /* c = -1 for the rest */

        /* ---- x-direction (whole array) --------------------------- */
        movq            %r12, %rdx
        subq            %r13, %rdx                     /* N - nyz          */
        jz              .Ll_i\@                        /* nx == 1          */
        movq            %rdx, %rax
        movq            %r8, %rsi
        leaq            (%r9,%r13,8), %rdi
        BADD
        movq            %r12, %rdx
        subq            %r13, %rdx
        movq            %rdx, %rax
        movq            %r9, %rdi
        leaq            (%r8,%r13,8), %rsi
        BADD
.Ll_i\@:
        leaq            (%r9,%r12,8), %rdx             /* end pointer      */

        /* ---- y-direction (inside each x-block) ------------------- */
        movq            %r13, %rax
        subq            %r14, %rax                     /* nyz - nz         */
        jz              .Ll_k\@                        /* ny == 1          */
        movq            %r8, %r10
        movq            %r9, %r11
.Ll_j\@:
        movq            %r13, %rax
        subq            %r14, %rax
        leaq            (%r11,%r14,8), %rdi            /* out + nz         */
        movq            %r10, %rsi                     /* in              */
        BADD
        movq            %r13, %rax
        subq            %r14, %rax
        movq            %r11, %rdi                     /* out             */
        leaq            (%r10,%r14,8), %rsi            /* in + nz         */
        BADD
        addq            %r13, %r10
        addq            %r13, %r11
        cmpq            %rdx, %r11
        jb              .Ll_j\@

        /* ---- z-direction (inside each row) ---------------------- */
.Ll_k\@:
        movq            %r14, %rax
        decq            %rax                           /* nz - 1          */
        jz              .Ll_e\@                        /* nz == 1         */
        movq            %r8, %r10
        movq            %r9, %r11
.Ll_kloop\@:
        movq            %r14, %rax
        decq            %rax
        leaq            8(%r11), %rdi                  /* out + 1         */
        movq            %r10, %rsi                     /* in              */
        BADD
        movq            %r14, %rax
        decq            %rax
        movq            %r11, %rdi                     /* out             */
        leaq            8(%r10), %rsi                  /* in + 1          */
        BADD
        addq            %r14, %r10
        addq            %r14, %r11
        cmpq            %rdx, %r11
        jb              .Ll_kloop\@
.Ll_e\@:
        .endm

/* =====================================================================
 *   main routine
 * ===================================================================== */

cg:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        movq    56(%rsp), %rbp                 /* work                    */
        subq    $96, %rsp

        movq    %rdi, 24(%rsp)                 /* nx                      */
        movq    %rsi, 32(%rsp)                 /* ny                      */
        movq    %rdx, 16(%rsp)                 /* nz                      */
        movq    %r8,  80(%rsp)                 /* b                       */
        movq    %r9,  %rbx                     /* x                       */

        imulq   %rdx, %rsi                     /* nyz = ny*nz             */
        movq    %rsi, %r13
        movq    %rsi, 8(%rsp)
        imulq   %rsi, %rdi                     /* N   = nx*nyz            */
        movq    %rdi, %r12
        movq    %rdi, 0(%rsp)
        movq    %rdx, %r14                     /* nz                      */
        movq    %rcx, %r15                     /* iters                   */

        /* work split */
        movq    %rbp, 40(%rsp)                 /* r  = work               */
        leaq    (%rbp,%r12,8), %rax
        movq    %rax, 48(%rsp)                 /* p  = work + 8N          */
        leaq    (%rax,%r12,8), %rax
        movq    %rax, 56(%rsp)                 /* Ap = work + 16N         */

        /* ---- r = b - A x,  p = r --------------------------------- */
        movq    %rbx, %r8
        movq    56(%rsp), %r9
        LAPL                                  /* Ap = A x                */

        movq    40(%rsp), %rdi
        movq    80(%rsp), %rsi
        movq    %r12, %rax
        vmovsd  .Lc_one(%rip), %xmm0
        BMUL                                  /* r = b                   */

        movq    40(%rsp), %rdi
        movq    56(%rsp), %rsi
        movq    %r12, %rax
        vmovsd  .Lc_mone(%rip), %xmm0
        BADD                                  /* r -= Ap                 */

        movq    48(%rsp), %rdi
        movq    40(%rsp), %rsi
        movq    %r12, %rax
        vmovsd  .Lc_one(%rip), %xmm0
        BMUL                                  /* p = r                   */

        movq    40(%rsp), %rdi
        movq    %rdi, %rsi
        movq    %r12, %rax
        BDOT                                   /* xmm0 = r.r = rsold     */
        vmovsd  %xmm0, 64(%rsp)

        testq   %r15, %r15
        jz      .Lcg_done

        /* ---- conjugate gradient iterations ----------------------- */
.Lcg_loop:
        /* Ap = A p */
        movq    48(%rsp), %r8
        movq    56(%rsp), %r9
        LAPL

        /* pAp = p.(A p) */
        movq    48(%rsp), %rdi
        movq    %rdi, %rsi
        movq    %r12, %rax
        BDOT

        /* alpha = rsold / pAp */
        vmovsd  64(%rsp), %xmm1
        vdivsd  %xmm0, %xmm1, %xmm2
        vmovsd  %xmm2, 72(%rsp)                /* alpha                  */

        /* x += alpha p */
        movq    %rbx, %rdi
        movq    48(%rsp), %rsi
        movq    %r12, %rax
        vmovsd  72(%rsp), %xmm0
        BADD

        /* r -= alpha Ap */
        movq    40(%rsp), %rdi
        movq    56(%rsp), %rsi
        movq    %r12, %rax
        vmovsd  72(%rsp), %xmm0
        vmulsd  .Lc_mone(%rip), %xmm0, %xmm0   /* -alpha                 */
        BADD

        /* rsnew = r.r */
        movq    40(%rsp), %rdi
        movq    %rdi, %rsi
        movq    %r12, %rax
        BDOT

        /* beta = rsnew / rsold ; rsold = rsnew */
        vmovsd  64(%rsp), %xmm1
        vdivsd  %xmm1, %xmm0, %xmm2
        vmovsd  %xmm0, 64(%rsp)

        /* p = r + beta p */
        movq    48(%rsp), %rdi
        movq    40(%rsp), %rsi
        movq    %r12, %rax
        vmovapd %xmm2, %xmm0
        BADD

        decq    %r15
        jnz     .Lcg_loop

.Lcg_done:
        vmovsd  64(%rsp), %xmm0                 /* return r.r             */
        vzeroupper
        addq    $96, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   cg, .-cg

        .section        .note.GNU-stack,"",@progbits
