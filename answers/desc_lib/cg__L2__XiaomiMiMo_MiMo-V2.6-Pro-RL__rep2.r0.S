/* -------------------------------------------------------------------------
 * cg() - conjugate gradient for the 7 point Laplacian on an nx*ny*nz grid
 *        with homogeneous Dirichlet boundary conditions
 *
 *   double cg(long nx, long ny, long nz, long iters,
 *             const double *b, double *x, double *work);
 *
 *   Point (i,j,k) is stored at index (i*ny+j)*nz+k, i.e. k is the inner
 *   (contiguous) index, j runs with stride nz and i with stride ny*nz.
 *   r = work, p = work+N, q = work+2N with N = nx*ny*nz.
 *
 *   GNU assembler (AT&T), x86-64, System V ABI, SSE2/AVX/AVX2 only.
 *   No external calls: the two hot kernels ("apply A", "dot") are
 *   entered by jumping to them and left with a plain RET onto an address
 *   that the caller pushed.
 * ------------------------------------------------------------------------- */

        .text

/* ==================================================================
 *  vector macros
 *  Every macro clobbers %rax, %rcx, %r11 and the vector registers
 *  used inside it.  Pointer arguments must therefore be registers
 *  other than %rax / %rcx / %r11.  All counts are element counts.
 * ================================================================== */

/* dst[i] = 6 * src[i] ; constant 6.0 kept in -200(%rbp) */
        .macro  VSCALE6 dst, src, cnt
        movq    \cnt, %r11
        vbroadcastsd -200(%rbp), %ymm5
        movq    %r11, %rax
        shrq    $2, %rax
        xorq    %rcx, %rcx
        testq   %rax, %rax
        je      .Lsc6t\@
.Lsc6v\@:
        vmovupd (\src, %rcx, 8), %ymm0
        vmulpd  %ymm5, %ymm0, %ymm0
        vmovupd %ymm0, (\dst, %rcx, 8)
        addq    $4, %rcx
        decq    %rax
        jnz     .Lsc6v\@
.Lsc6t\@:
        movq    %r11, %rax
        andq    $3, %rax
        jz      .Lsc6d\@
.Lsc6s\@:
        vmovsd  (\src, %rcx, 8), %xmm0
        vmulsd  %xmm5, %xmm0, %xmm0
        vmovsd  %xmm0, (\dst, %rcx, 8)
        incq    %rcx
        decq    %rax
        jnz     .Lsc6s\@
.Lsc6d\@:
        .endm

/* dst[i] = dst[i] - left[i] - right[i] */
        .macro  VSUBPAIR dst, left, right, cnt
        movq    \cnt, %r11
        movq    %r11, %rax
        shrq    $2, %rax
        xorq    %rcx, %rcx
        testq   %rax, %rax
        je      .Lsp2t\@
.Lsp2v\@:
        vmovupd (\dst, %rcx, 8), %ymm0
        vmovupd (\left, %rcx, 8), %ymm1
        vsubpd  %ymm1, %ymm0, %ymm0
        vmovupd (\right, %rcx, 8), %ymm1
        vsubpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (\dst, %rcx, 8)
        addq    $4, %rcx
        decq    %rax
        jnz     .Lsp2v\@
.Lsp2t\@:
        movq    %r11, %rax
        andq    $3, %rax
        jz      .Lsp2d\@
.Lsp2s\@:
        vmovsd  (\dst, %rcx, 8), %xmm0
        vmovsd  (\left, %rcx, 8), %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  (\right, %rcx, 8), %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (\dst, %rcx, 8)
        incq    %rcx
        decq    %rax
        jnz     .Lsp2s\@
.Lsp2d\@:
        .endm

/* dst[i] = dst[i] - src[i] */
        .macro  VSUB dst, src, cnt
        movq    \cnt, %r11
        movq    %r11, %rax
        shrq    $2, %rax
        xorq    %rcx, %rcx
        testq   %rax, %rax
        je      .Lsp1t\@
.Lsp1v\@:
        vmovupd (\dst, %rcx, 8), %ymm0
        vmovupd (\src, %rcx, 8), %ymm1
        vsubpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (\dst, %rcx, 8)
        addq    $4, %rcx
        decq    %rax
        jnz     .Lsp1v\@
.Lsp1t\@:
        movq    %r11, %rax
        andq    $3, %rax
        jz      .Lsp1d\@
.Lsp1s\@:
        vmovsd  (\dst, %rcx, 8), %xmm0
        vmovsd  (\src, %rcx, 8), %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (\dst, %rcx, 8)
        incq    %rcx
        decq    %rax
        jnz     .Lsp1s\@
.Lsp1d\@:
        .endm

/* dst[i] = a[i] - b[i] */
        .macro  VDIFF dst, a, b, cnt
        movq    \cnt, %r11
        movq    %r11, %rax
        shrq    $2, %rax
        xorq    %rcx, %rcx
        testq   %rax, %rax
        je      .Lsd6t\@
.Lsd6v\@:
        vmovupd (\a, %rcx, 8), %ymm0
        vmovupd (\b, %rcx, 8), %ymm1
        vsubpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (\dst, %rcx, 8)
        addq    $4, %rcx
        decq    %rax
        jnz     .Lsd6v\@
.Lsd6t\@:
        movq    %r11, %rax
        andq    $3, %rax
        jz      .Lsd6d\@
.Lsd6s\@:
        vmovsd  (\a, %rcx, 8), %xmm0
        vmovsd  (\b, %rcx, 8), %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (\dst, %rcx, 8)
        incq    %rcx
        decq    %rax
        jnz     .Lsd6s\@
.Lsd6d\@:
        .endm

/* dst[i] = src[i] */
        .macro  VCPY dst, src, cnt
        movq    \cnt, %r11
        movq    %r11, %rax
        shrq    $2, %rax
        xorq    %rcx, %rcx
        testq   %rax, %rax
        je      .Lsc4t\@
.Lsc4v\@:
        vmovupd (\src, %rcx, 8), %ymm0
        vmovupd %ymm0, (\dst, %rcx, 8)
        addq    $4, %rcx
        decq    %rax
        jnz     .Lsc4v\@
.Lsc4t\@:
        movq    %r11, %rax
        andq    $3, %rax
        jz      .Lsc4d\@
.Lsc4s\@:
        vmovsd  (\src, %rcx, 8), %xmm0
        vmovsd  %xmm0, (\dst, %rcx, 8)
        incq    %rcx
        decq    %rax
        jnz     .Lsc4s\@
.Lsc4d\@:
        .endm

/* dst[i] = base[i] + (*al) * mul[i] */
        .macro  VAXPBY dst, base, mul, cnt, al
        movq    \cnt, %r11
        vbroadcastsd \al, %ymm5
        movq    %r11, %rax
        shrq    $2, %rax
        xorq    %rcx, %rcx
        testq   %rax, %rax
        je      .Lmbt\@
.Lmbv\@:
        vmovupd (\mul, %rcx, 8), %ymm0
        vmulpd  %ymm5, %ymm0, %ymm0
        vmovupd (\base, %rcx, 8), %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (\dst, %rcx, 8)
        addq    $4, %rcx
        decq    %rax
        jnz     .Lmbv\@
.Lmbt\@:
        movq    %r11, %rax
        andq    $3, %rax
        jz      .Lmbd\@
.Lmbs\@:
        vmovsd  (\mul, %rcx, 8), %xmm0
        vmulsd  %xmm5, %xmm0, %xmm0
        vmovsd  (\base, %rcx, 8), %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (\dst, %rcx, 8)
        incq    %rcx
        decq    %rax
        jnz     .Lmbs\@
.Lmbd\@:
        .endm

/* dst[i] = dst[i] - (*al) * mul[i] */
        .macro  VSMSB dst, mul, cnt, al
        movq    \cnt, %r11
        vbroadcastsd \al, %ymm5
        movq    %r11, %rax
        shrq    $2, %rax
        xorq    %rcx, %rcx
        testq   %rax, %rax
        je      .Lmst\@
.Lmsv\@:
        vmovupd (\dst, %rcx, 8), %ymm1
        vmovupd (\mul, %rcx, 8), %ymm0
        vmulpd  %ymm5, %ymm0, %ymm0
        vsubpd  %ymm0, %ymm1, %ymm0
        vmovupd %ymm0, (\dst, %rcx, 8)
        addq    $4, %rcx
        decq    %rax
        jnz     .Lmsv\@
.Lmst\@:
        movq    %r11, %rax
        andq    $3, %rax
        jz      .Lmsd\@
.Lmss\@:
        vmovsd  (\dst, %rcx, 8), %xmm1
        vmovsd  (\mul, %rcx, 8), %xmm0
        vmulsd  %xmm5, %xmm0, %xmm0
        vsubsd  %ymm0, %xmm1, %xmm0
        vmovsd  %xmm0, (\dst, %rcx, 8)
        incq    %rcx
        decq    %rax
        jnz     .Lmss\@
.Lmsd\@:
        .endm

/* *(double*)loc = sum_i a[i]*b[i]   (loc is a memory operand) */
        .macro  VDOT loc, a, b, cnt
        xorq    %rcx, %rcx
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        movq    \cnt, %r11
        movq    %r11, %rax
        shrq    $4, %rax
        testq   %rax, %rax
        je      .Ldot\@
.Ldotv\@:
        vmovupd 0(\a, %rcx, 8), %ymm4
        vmovupd 0(\b, %rcx, 8), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        vmovupd 32(\a, %rcx, 8), %ymm4
        vmovupd 32(\b, %rcx, 8), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1
        vmovupd 64(\a, %rcx, 8), %ymm4
        vmovupd 64(\b, %rcx, 8), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2
        vmovupd 96(\a, %rcx, 8), %ymm4
        vmovupd 96(\b, %rcx, 8), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3
        addq    $16, %rcx
        decq    %rax
        jnz     .Ldotv\@
.Ldot\@:
        movq    %r11, %rax
        andq    $15, %rax
        jz      .Ldots\@
.Ldott\@:
        vmovsd  (\a, %rcx, 8), %xmm4
        vmovsd  (\b, %rcx, 8), %xmm5
        vmulsd  %xmm5, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        incq    %rcx
        decq    %rax
        jnz     .Ldott\@
.Ldots\@:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, \loc
        .endm

/* ==================================================================
 *  main driver
 * ================================================================== */
        .p2align 4
        .globl  cg
        .type   cg, @function
cg:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $224, %rsp

        /* ---- save the incoming arguments ------------------------- */
        movq    %rdi, -56(%rbp)          /* nx    */
        movq    %rsi, -64(%rbp)          /* ny    */
        movq    %rdx, -72(%rbp)          /* nz    */
        movq    %rcx, -112(%rbp)         /* iters */
        movq    %r8,  -120(%rbp)         /* b     */
        movq    %r9,  -128(%rbp)         /* x     */
        movq    16(%rbp), %rax           /* work  */
        movq    %rax, -136(%rbp)         /* r = work                  */

        /* ---- strides and sizes ---------------------------------- */
        movq    %rdx, %rax               /* nz */
        shlq    $3, %rax                 /* rs  = 8*nz  (bytes) */
        movq    %rax, -80(%rbp)
        movq    %rsi, %rax               /* ny */
        imulq   %rdx, %rax               /* ny*nz */
        shlq    $3, %rax                 /* ps  = 8*ny*nz (bytes) */
        movq    %rax, -88(%rbp)
        movq    %rdi, %rax               /* nx */
        imulq   -88(%rbp), %rax          /* Nbytes = 8*nx*ny*nz */
        movq    %rax, -96(%rbp)
        shrq    $3, %rax
        movq    %rax, -104(%rbp)         /* N  (elements) */

        /* work[] is split into r, p, q */
        movq    -136(%rbp), %rax
        addq    -96(%rbp), %rax
        movq    %rax, -144(%rbp)         /* p */
        addq    -96(%rbp), %rax
        movq    %rax, -152(%rbp)         /* q */

        /* constant 6.0 for the stencil */
        movabsq $0x4018000000000000, %rax
        movq    %rax, -200(%rbp)

        /* ---- r = A x -------------------------------------------- */
        leaq    .Lr0(%rip), %rax
        pushq   %rax
        movq    -128(%rbp), %r8          /* src = x */
        movq    -136(%rbp), %r9          /* dst = r */
        jmp     .LApplyA
.Lr0:
        /* ---- r = b - r ------------------------------------------ */
        movq    -136(%rbp), %rdi
        movq    -120(%rbp), %rsi
        movq    -136(%rbp), %rdx
        movq    -104(%rbp), %rcx
        VDIFF   %rdi, %rsi, %rdx, %rcx

        /* ---- p = r ---------------------------------------------- */
        movq    -144(%rbp), %rdi
        movq    -136(%rbp), %rsi
        movq    -104(%rbp), %rcx
        VCPY    %rdi, %rsi, %rcx

        /* ---- rr = r.r ------------------------------------------- */
        movq    -136(%rbp), %rdi
        movq    -136(%rbp), %rsi
        movq    -104(%rbp), %rdx
        VDOT    -160(%rbp), %rdi, %rsi, %rdx

        /* ---- conjugate gradient iterations ---------------------- */
        .p2align 4
.LITER:
        movq    -112(%rbp), %rax
        testq   %rax, %rax
        jz      .LFIN
        decq    %rax
        movq    %rax, -112(%rbp)

        /* nothing to do when the residual vanishes exactly */
        movq    -160(%rbp), %rax
        movabsq $0x7fffffffffffffff, %rcx
        andq    %rcx, %rax
        jz      .LFIN

        /* q = A p */
        leaq    .Lap(%rip), %rax
        pushq   %rax
        movq    -144(%rbp), %r8
        movq    -152(%rbp), %r9
        jmp     .LApplyA
.Lap:
        /* pq = p.q */
        movq    -144(%rbp), %rdi
        movq    -152(%rbp), %rsi
        movq    -104(%rbp), %rdx
        VDOT    -168(%rbp), %rdi, %rsi, %rdx

        /* alpha = rr / pq */
        vmovsd  -160(%rbp), %xmm0
        vmovsd  -168(%rbp), %xmm1
        vdivsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, -176(%rbp)

        /* x = x + alpha * p */
        movq    -128(%rbp), %rdi
        movq    -144(%rbp), %rsi
        movq    -104(%rbp), %rcx
        VAXPBY  %rdi, %rdi, %rsi, %rcx, -176(%rbp)

        /* r = r - alpha * q */
        movq    -136(%rbp), %rdi
        movq    -152(%rbp), %rsi
        movq    -104(%rbp), %rcx
        VSMSB   %rdi, %rsi, %rcx, -176(%rbp)

        /* rr_new = r.r */
        movq    -136(%rbp), %rdi
        movq    -136(%rbp), %rsi
        movq    -104(%rbp), %rdx
        VDOT    -192(%rbp), %rdi, %rsi, %rdx

        /* beta = rr_new / rr */
        vmovsd  -192(%rbp), %xmm0
        vmovsd  -160(%rbp), %xmm1
        vdivsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, -184(%rbp)

        /* p = r + beta * p */
        movq    -144(%rbp), %rdi
        movq    -136(%rbp), %rsi
        movq    -144(%rbp), %rdx
        movq    -104(%rbp), %rcx
        VAXPBY  %rdi, %rsi, %rdx, %rcx, -184(%rbp)

        /* rr = rr_new */
        vmovsd  -192(%rbp), %xmm0
        vmovsd  %xmm0, -160(%rbp)

        jmp     .LITER

.LFIN:
        vmovsd  -160(%rbp), %xmm0
        vzeroupper
        addq    $224, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   cg, .-cg

/* ==================================================================
 *  .LApplyA :  *dst = A(*src)   -- 7 point Laplacian, zero Dirichlet
 *
 *   in :  %r8 = source array, %r9 = destination array (no overlap)
 *   out:  none;  leaves the kernel with RET to the address the caller
 *         pushed, hence no CALL has to be used anywhere.
 *
 *   The stencil is evaluated in four passes over the destination
 *      1) dst = 6*src
 *      2) neighbours in k : dst[k] -= src[k-1] + src[k+1]
 *      3) neighbours in j : dst[j] -= src[j-1] + src[j+1]
 *      4) neighbours in i : dst[i] -= src[i-1] + src[i+1]
 *   where the contributions of neighbours that lie outside the grid
 *   are simply never subtracted (zero Dirichlet data).
 *   Kills: %r8 %r9 %r10 %r11 %r12 %r13 %r14 %r15 %rbx %rax %rcx %rdi %rsi %rdx
 * ================================================================== */
        .p2align 4
.LApplyA:
        movq    -56(%rbp), %r12          /* nx */
        movq    -64(%rbp), %r13          /* ny */
        movq    -72(%rbp), %r14          /* nz */
        movq    -80(%rbp), %rbx          /* rs = 8*nz        */
        movq    -88(%rbp), %r15          /* ps = 8*ny*nz     */

        /* ---------------- pass 1 : dst = 6 src ------------------- */
        movq    -104(%rbp), %rdx
        VSCALE6 %r9, %r8, %rdx

        /* ---------------- pass 2 : direction k ------------------- */
        movq    %r12, %r10
        imulq   %r13, %r10               /* rows = nx*ny */
        movq    %r9, %rdi
        addq    $8, %rdi                 /* -> dst[k=1]   */
        movq    %r8, %rsi                /* -> src[k=0]   */
        leaq    16(%r8), %rdx            /* -> src[k=2]   */
        cmpq    $2, %r14
        jb      .Lpa3                    /* nz == 1 : no k neighbours */
.Lpa2:
        movq    %r14, %rax
        subq    $2, %rax                 /* nz-2 interior points */
        VSUBPAIR %rdi, %rsi, %rdx, %rax
        /* k = 0 : dst[0] -= src[1] */
        vmovsd  -8(%rdi), %xmm0
        vmovsd  8(%rsi), %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, -8(%rdi)
        /* k = nz-1 : dst[nz-1] -= src[nz-2] */
        leaq    -2(%r14), %rax
        vmovsd  (%rdi, %rax, 8), %xmm0
        vmovsd  (%rsi, %rax, 8), %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi, %rax, 8)
        /* next row */
        addq    %rbx, %rdi
        addq    %rbx, %rsi
        addq    %rbx, %rdx
        decq    %r10
        jnz     .Lpa2

        /* ---------------- pass 3 : direction j ------------------- */
.Lpa3:
        cmpq    $2, %r13
        jb      .Lpa4                    /* ny == 1 : no j neighbours */

        /* 3a) interior rows 1 .. ny-2 (needs ny >= 3) */
        cmpq    $3, %r13
        jb      .Lpa3b
        movq    %r12, %r10
        movq    %r9, %rdi
        addq    %rbx, %rdi               /* dst = row 1        */
        movq    %r8, %rsi                /* left = row 0       */
        leaq    (%r8, %rbx, 2), %rdx     /* right = row 2      */
.Lpa3a:
        movq    %r13, %rax
        subq    $2, %rax
        imulq   %r14, %rax               /* (ny-2)*nz elements */
        VSUBPAIR %rdi, %rsi, %rdx, %rax
        addq    %r15, %rdi
        addq    %r15, %rsi
        addq    %r15, %rdx
        decq    %r10
        jnz     .Lpa3a

        /* 3b) row 0 : dst -= src[row 1] */
.Lpa3b:
        movq    %r12, %r10
        movq    %r9, %rdi
        movq    %r8, %rsi
        addq    %rbx, %rsi
.Lpa3bl:
        movq    %r14, %rax
        VSUB    %rdi, %rsi, %rax
        addq    %r15, %rdi
        addq    %r15, %rsi
        decq    %r10
        jnz     .Lpa3bl

        /* 3c) row ny-1 : dst -= src[ny-2] */
        movq    %r12, %r10
        movq    %r9, %rdi
        movq    %r13, %rax
        decq    %rax
        imulq   %rbx, %rax
        addq    %rax, %rdi               /* dst = row ny-1     */
        movq    %r8, %rsi
        movq    %r13, %rax
        subq    $2, %rax
        imulq   %rbx, %rax
        addq    %rax, %rsi               /* src = row ny-2     */
.Lpa3cl:
        movq    %r14, %rax
        VSUB    %rdi, %rsi, %rax
        addq    %r15, %rdi
        addq    %r15, %rsi
        decq    %r10
        jnz     .Lpa3cl

        /* ---------------- pass 4 : direction i ------------------- */
.Lpa4:
        cmpq    $2, %r12
        jb      .Lpadone                 /* nx == 1 : no i neighbours */

        /* 4a) interior planes 1 .. nx-2 (needs nx >= 3) */
        cmpq    $3, %r12
        jb      .Lpa4b
        movq    %r12, %rax
        subq    $2, %rax
        imulq   %r13, %rax
        imulq   %r14, %rax               /* (nx-2)*ny*nz elements */
        movq    %r9, %rdi
        addq    %r15, %rdi               /* dst = plane 1        */
        movq    %r8, %rsi                /* left = plane 0       */
        leaq    (%r8, %r15, 2), %rdx     /* right = plane 2      */
        VSUBPAIR %rdi, %rsi, %rdx, %rax

        /* 4b) plane 0 : dst -= src[plane 1] */
.Lpa4b:
        movq    %r9, %rdi
        movq    %r8, %rsi
        addq    %r15, %rsi
        movq    %r15, %rdx
        shrq    $3, %rdx                 /* ny*nz elements */
        VSUB    %rdi, %rsi, %rdx

        /* 4c) plane nx-1 : dst -= src[nx-2] */
        movq    %r12, %rdi
        decq    %rdi
        imulq   %r15, %rdi
        addq    %r9, %rdi                /* dst = plane nx-1     */
        movq    %rdi, %rsi
        subq    %r15, %rsi               /* src = plane nx-2     */
        movq    %r15, %rdx
        shrq    $3, %rdx
        VSUB    %rdi, %rsi, %rdx

.Lpadone:
        ret
