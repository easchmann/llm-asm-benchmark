/* ==========================================================================
 *  double cg(long nx, long ny, long nz, long iters,
 *            const double *b, double *x, double *work);
 *
 *  Conjugate gradient for the 7 point Laplacian on an nx*ny*nz grid with
 *  homogeneous Dirichlet boundary conditions.
 *
 *  layout:  element (i,j,k) is at (i*ny + j)*nz + k
 *           r = work ,  p = work + N ,  q = work + 2*N ,  N = nx*ny*nz
 *
 *  GNU assembler (AT&T), x86-64 Linux, System V ABI.
 *  SSE2 + AVX + AVX2 only (no AVX-512), and no external function is called.
 *
 *  The small vector macros below use %rax, %rcx and %r11 as scratch (loop
 *  counters) and %ymm0..%ymm5 (plus %xmm6 in VDOT), so every pointer they
 *  take must live in a register other than %rax / %rcx / %r11.
 *  Counts may be registers or memory operands (they are loaded once).
 * ========================================================================== */

        .text

/* -----------------------------------------------------------------------
 *  dst[] = 6 * src[]     (the constant 6.0 lives in -200(%rbp))
 * ----------------------------------------------------------------------- */
        .macro  VSCALE6 dst, src, cnt
        movq    \cnt, %r11
        vbroadcastsd -200(%rbp), %ymm5
        movq    %r11, %rax
        shrq    $2, %rax
        xorq    %rcx, %rcx
        testq   %rax, %rax
        je      .Ls6_t\@
.Ls6_v\@:
        vmovupd (\src, %rcx, 8), %ymm0
        vmulpd  %ymm5, %ymm0, %ymm0
        vmovupd %ymm0, (\dst, %rcx, 8)
        addq    $4, %rcx
        decq    %rax
        jnz     .Ls6_v\@
.Ls6_t\@:
        movq    %r11, %rax
        andq    $3, %rax
        jz      .Ls6_d\@
.Ls6_s\@:
        vmovsd  (\src, %rcx, 8), %xmm0
        vmulsd  %xmm5, %xmm0, %xmm0
        vmovsd  %xmm0, (\dst, %rcx, 8)
        addq    $1, %rcx
        decq    %rax
        jnz     .Ls6_s\@
.Ls6_d\@:
        .endm

/* -----------------------------------------------------------------------
 *  dst[] = dst[] - src[]
 * ----------------------------------------------------------------------- */
        .macro  VSUBARR dst, src, cnt
        movq    \cnt, %r11
        movq    %r11, %rax
        shrq    $2, %rax
        xorq    %rcx, %rcx
        testq   %rax, %rax
        je      .Lsu_t\@
.Lsu_v\@:
        vmovupd (\dst, %rcx, 8), %ymm0
        vmovupd (\src, %rcx, 8), %ymm1
        vsubpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (\dst, %rcx, 8)
        addq    $4, %rcx
        decq    %rax
        jnz     .Lsu_v\@
.Lsu_t\@:
        movq    %r11, %rax
        andq    $3, %rax
        jz      .Lsu_d\@
.Lsu_s\@:
        vmovsd  (\dst, %rcx, 8), %xmm0
        vmovsd  (\src, %rcx, 8), %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (\dst, %rcx, 8)
        addq    $1, %rcx
        decq    %rax
        jnz     .Lsu_s\@
.Lsu_d\@:
        .endm

/* -----------------------------------------------------------------------
 *  dst[] = a[] - b[]
 * ----------------------------------------------------------------------- */
        .macro  VDIFF dst, a, b, cnt
        movq    \cnt, %r11
        movq    %r11, %rax
        shrq    $2, %rax
        xorq    %rcx, %rcx
        testq   %rax, %rax
        je      .Ldf_t\@
.Ldf_v\@:
        vmovupd (\a, %rcx, 8), %ymm0
        vmovupd (\b, %rcx, 8), %ymm1
        vsubpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (\dst, %rcx, 8)
        addq    $4, %rcx
        decq    %rax
        jnz     .Ldf_v\@
.Ldf_t\@:
        movq    %r11, %rax
        andq    $3, %rax
        jz      .Ldf_d\@
.Ldf_s\@:
        vmovsd  (\a, %rcx, 8), %xmm0
        vmovsd  (\b, %rcx, 8), %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (\dst, %rcx, 8)
        addq    $1, %rcx
        decq    %rax
        jnz     .Ldf_s\@
.Ldf_d\@:
        .endm

/* -----------------------------------------------------------------------
 *  dst[] = src[]
 * ----------------------------------------------------------------------- */
        .macro  VCPY dst, src, cnt
        movq    \cnt, %r11
        movq    %r11, %rax
        shrq    $2, %rax
        xorq    %rcx, %rcx
        testq   %rax, %rax
        je      .Lcp_t\@
.Lcp_v\@:
        vmovupd (\src, %rcx, 8), %ymm0
        vmovupd %ymm0, (\dst, %rcx, 8)
        addq    $4, %rcx
        decq    %rax
        jnz     .Lcp_v\@
.Lcp_t\@:
        movq    %r11, %rax
        andq    $3, %rax
        jz      .Lcp_d\@
.Lcp_s\@:
        vmovsd  (\src, %rcx, 8), %xmm0
        vmovsd  %xmm0, (\dst, %rcx, 8)
        addq    $1, %rcx
        decq    %rax
        jnz     .Lcp_s\@
.Lcp_d\@:
        .endm

/* -----------------------------------------------------------------------
 *  dst[] = base[] + (*s) * mul[]      (s is a memory operand)
 * ----------------------------------------------------------------------- */
        .macro  VAXPBY dst, base, mul, cnt, s
        movq    \cnt, %r11
        vbroadcastsd \s, %ymm5
        movq    %r11, %rax
        shrq    $2, %rax
        xorq    %rcx, %rcx
        testq   %rax, %rax
        je      .Lax_t\@
.Lax_v\@:
        vmovupd (\mul, %rcx, 8), %ymm0
        vmulpd  %ymm5, %ymm0, %ymm0
        vmovupd (\base, %rcx, 8), %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (\dst, %rcx, 8)
        addq    $4, %rcx
        decq    %rax
        jnz     .Lax_v\@
.Lax_t\@:
        movq    %r11, %rax
        andq    $3, %rax
        jz      .Lax_d\@
.Lax_s\@:
        vmovsd  (\mul, %rcx, 8), %xmm0
        vmulsd  %xmm5, %xmm0, %xmm0
        vmovsd  (\base, %rcx, 8), %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (\dst, %rcx, 8)
        addq    $1, %rcx
        decq    %rax
        jnz     .Lax_s\@
.Lax_d\@:
        .endm

/* -----------------------------------------------------------------------
 *  dst[] = dst[] - (*s) * mul[]       (s is a memory operand)
 * ----------------------------------------------------------------------- */
        .macro  VSMSB dst, mul, cnt, s
        movq    \cnt, %r11
        vbroadcastsd \s, %ymm5
        movq    %r11, %rax
        shrq    $2, %rax
        xorq    %rcx, %rcx
        testq   %rax, %rax
        je      .Lsm_t\@
.Lsm_v\@:
        vmovupd (\dst, %rcx, 8), %ymm1
        vmovupd (\mul, %rcx, 8), %ymm0
        vmulpd  %ymm5, %ymm0, %ymm0
        vsubpd  %ymm0, %ymm1, %ymm0
        vmovupd %ymm0, (\dst, %rcx, 8)
        addq    $4, %rcx
        decq    %rax
        jnz     .Lsm_v\@
.Lsm_t\@:
        movq    %r11, %rax
        andq    $3, %rax
        jz      .Lsm_d\@
.Lsm_s\@:
        vmovsd  (\dst, %rcx, 8), %xmm1
        vmovsd  (\mul, %rcx, 8), %xmm0
        vmulsd  %xmm5, %xmm0, %xmm0
        vsubsd  %xmm0, %xmm1, %xmm0
        vmovsd  %xmm0, (\dst, %rcx, 8)
        addq    $1, %rcx
        decq    %rax
        jnz     .Lsm_s\@
.Lsm_d\@:
        .endm

/* -----------------------------------------------------------------------
 *  *loc = sum_i a[i] * b[i]           (loc is a memory operand)
 *
 *  %ymm0..%ymm3 hold four partial vector sums.  The scalar tail MUST use a
 *  separate accumulator (%xmm6): a VEX 128-bit scalar op zeroes the upper
 *  lanes of its destination ymm register, so accumulating the tail into
 *  %xmm0 would wipe the vector partial sums kept in lanes 1..3.
 * ----------------------------------------------------------------------- */
        .macro  VDOT loc, a, b, cnt
        movq    \cnt, %r11
        xorq    %rcx, %rcx
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %xmm6, %xmm6, %xmm6
        movq    %r11, %rax
        shrq    $4, %rax
        testq   %rax, %rax
        je      .Ldt_t\@
.Ldt_v\@:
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
        jnz     .Ldt_v\@
.Ldt_t\@:
        movq    %r11, %rax
        andq    $15, %rax
        jz      .Ldt_r\@
.Ldt_s\@:
        vmovsd  (\a, %rcx, 8), %xmm4
        vmovsd  (\b, %rcx, 8), %xmm5
        vmulsd  %xmm5, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm6, %xmm6
        addq    $1, %rcx
        decq    %rax
        jnz     .Ldt_s\@
.Ldt_r\@:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm6, %xmm0, %xmm0
        vmovsd  %xmm0, \loc
        .endm

/* =======================================================================
 *  main driver
 * ======================================================================= */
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
        subq    $240, %rsp

        /* ---- incoming arguments ------------------------------- */
        movq    %rdi, -56(%rbp)            /* nx                  */
        movq    %rsi, -64(%rbp)            /* ny                  */
        movq    %rdx, -72(%rbp)            /* nz                  */
        movq    %rcx, -112(%rbp)           /* iters               */
        movq    %r8,  -120(%rbp)           /* b                   */
        movq    %r9,  -128(%rbp)           /* x                   */
        movq    16(%rbp), %rax
        movq    %rax, -136(%rbp)           /* work (= r)           */

        /* ---- strides / sizes --------------------------------- */
        movq    %rdx, %rax
        shlq    $3, %rax
        movq    %rax, -80(%rbp)            /* rs  = 8*nz          */
        movq    %rsi, %rax
        imulq   %rdx, %rax
        shlq    $3, %rax
        movq    %rax, -88(%rbp)            /* ps  = 8*ny*nz       */
        movq    %rdi, %rax
        imulq   -88(%rbp), %rax
        movq    %rax, -96(%rbp)            /* Nbytes = 8*N        */
        shrq    $3, %rax
        movq    %rax, -104(%rbp)           /* N (elements)        */

        /* ---- work splits into r, p, q ------------------------ */
        movq    -136(%rbp), %rax
        addq    -96(%rbp), %rax
        movq    %rax, -144(%rbp)           /* p = work + N        */
        addq    -96(%rbp), %rax
        movq    %rax, -152(%rbp)           /* q = work + 2*N      */

        /* ---- constants --------------------------------------- */
        movabsq $0x4018000000000000, %rax  /* 6.0                 */
        movq    %rax, -200(%rbp)
        movq    -72(%rbp), %rax
        decq    %rax
        movq    %rax, -208(%rbp)           /* nz-1                */
        movq    -64(%rbp), %rax
        decq    %rax
        imulq   -72(%rbp), %rax
        movq    %rax, -216(%rbp)           /* (ny-1)*nz           */
        movq    -56(%rbp), %rax
        decq    %rax
        imulq   -64(%rbp), %rax
        imulq   -72(%rbp), %rax
        movq    %rax, -224(%rbp)           /* (nx-1)*ny*nz        */

        /* ---- r = A x ----------------------------------------- */
        leaq    .Lr0(%rip), %rax
        pushq   %rax                       /* return address      */
        movq    -128(%rbp), %r8            /* src = x             */
        movq    -136(%rbp), %r9            /* dst = r             */
        jmp     .LApplyA
.Lr0:
        /* ---- r = b - A x ------------------------------------- */
        movq    -136(%rbp), %rdx
        movq    -120(%rbp), %rdi
        movq    -136(%rbp), %rsi
        VDIFF   %rdx, %rdi, %rsi, -104(%rbp)

        /* ---- p = r ------------------------------------------- */
        movq    -144(%rbp), %rdi
        movq    -136(%rbp), %rsi
        VCPY    %rdi, %rsi, -104(%rbp)

        /* ---- rr = r.r ---------------------------------------- */
        movq    -136(%rbp), %rdi
        movq    -136(%rbp), %rsi
        VDOT    -160(%rbp), %rdi, %rdi, -104(%rbp)

        /* =============== CG loop ============================== */
        .p2align 4
.LITER:
        movq    -112(%rbp), %rax
        testq   %rax, %rax
        jz      .LFIN
        decq    %rax
        movq    %rax, -112(%rbp)

        /* exact zero residual: x is already the solution */
        movq    -160(%rbp), %rax
        movabsq $0x7fffffffffffffff, %rcx
        andq    %rcx, %rax
        jz      .LFIN

        /* q = A p --------------------------------------------- */
        leaq    .Lap(%rip), %rax
        pushq   %rax
        movq    -144(%rbp), %r8
        movq    -152(%rbp), %r9
        jmp     .LApplyA
.Lap:
        /* pq = p.q -------------------------------------------- */
        movq    -144(%rbp), %rdi
        movq    -152(%rbp), %rsi
        VDOT    -168(%rbp), %rdi, %rsi, -104(%rbp)

        /* alpha = rr / pq ------------------------------------- */
        vmovsd  -160(%rbp), %xmm0
        vmovsd  -168(%rbp), %xmm1
        vdivsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, -176(%rbp)

        /* x = x + alpha * p ----------------------------------- */
        movq    -128(%rbp), %rdi
        movq    -128(%rbp), %rsi
        movq    -144(%rbp), %rdx
        VAXPBY  %rdi, %rsi, %rdx, -104(%rbp), -176(%rbp)

        /* r = r - alpha * q ----------------------------------- */
        movq    -136(%rbp), %rdi
        movq    -152(%rbp), %rsi
        VSMSB   %rdi, %rsi, -104(%rbp), -176(%rbp)

        /* rr_new = r.r ---------------------------------------- */
        movq    -136(%rbp), %rdi
        movq    -136(%rbp), %rsi
        VDOT    -192(%rbp), %rdi, %rdi, -104(%rbp)

        /* beta = rr_new / rr ---------------------------------- */
        vmovsd  -192(%rbp), %xmm0
        vmovsd  -160(%rbp), %xmm1
        vdivsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, -184(%rbp)

        /* p = r + beta * p ------------------------------------ */
        movq    -144(%rbp), %rdi
        movq    -136(%rbp), %rsi
        movq    -144(%rbp), %rdx
        VAXPBY  %rdi, %rsi, %rdx, -104(%rbp), -184(%rbp)

        /* rr = rr_new ----------------------------------------- */
        vmovsd  -192(%rbp), %xmm0
        vmovsd  %xmm0, -160(%rbp)

        jmp     .LITER

.LFIN:
        vmovsd  -160(%rbp), %xmm0
        vzeroupper
        addq    $240, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   cg, .-cg

/* =======================================================================
 *  .LApplyA : *dst = A(*src)   (7 point Laplacian, zero Dirichlet data)
 *
 *  in :  %r8 = source array , %r9 = destination array (they do not overlap)
 *  out:  nothing, the routine ends with a plain RET that pops the address
 *        the caller pushed (so no CALL is used anywhere in this file).
 *
 *  Passes over the destination:
 *     1) dst = 6 src
 *     2) k neighbours : dst[k] -= src[k-1] + src[k+1]
 *     3) j neighbours : dst[j] -= src[j-1] + src[j+1]
 *     4) i neighbours : dst[i] -= src[i-1] + src[i+1]
 *  Neighbours outside the grid are simply not subtracted (zero Dirichlet
 *  data), so no boundary special casing is needed at all.
 *
 *  Clobbers: %rax %rcx %rdx %rsi %rdi %rbx %r10 %r11 %r12 %r13 %r14 %r15
 *  ======================================================================= */
        .p2align 4
.LApplyA:
        movq    -56(%rbp), %r12            /* nx */
        movq    -64(%rbp), %r13            /* ny */
        movq    -72(%rbp), %r14            /* nz */
        movq    -80(%rbp), %rbx            /* rs = 8*nz            */
        movq    -88(%rbp), %r15            /* ps = 8*ny*nz         */

        /* ---------------- 1) dst = 6 src ---------------------- */
        VSCALE6 %r9, %r8, -104(%rbp)

        /* ---------------- 2) direction k ---------------------- */
        cmpq    $2, %r14
        jb      .Lpa3                       /* nz == 1 : nothing   */
        movq    %r12, %r10
        imulq   %r13, %r10                  /* nx*ny rows          */
        movq    %r9, %rdi
        movq    %r8, %rsi
.Lpa2:
        leaq    8(%rsi), %rdx
        VSUBARR %rdi, %rdx, -208(%rbp)      /* dst[k] -= src[k+1]  */
        leaq    8(%rdi), %rdx
        VSUBARR %rdx, %rsi, -208(%rbp)      /* dst[k+1] -= src[k]  */
        addq    %rbx, %rdi
        addq    %rbx, %rsi
        decq    %r10
        jnz     .Lpa2

        /* ---------------- 3) direction j ---------------------- */
.Lpa3:
        cmpq    $2, %r13
        jb      .Lpa4                       /* ny == 1 : nothing   */
        movq    %r12, %r10                  /* nx planes           */
        movq    %r9, %rdi
        movq    %r8, %rsi
.Lpa3l:
        leaq    (%rsi, %rbx), %rdx
        VSUBARR %rdi, %rdx, -216(%rbp)      /* row j   -= row j+1  */
        leaq    (%rdi, %rbx), %rdx
        VSUBARR %rdx, %rsi, -216(%rbp)      /* row j+1 -= row j    */
        addq    %r15, %rdi
        addq    %r15, %rsi
        decq    %r10
        jnz     .Lpa3l

        /* ---------------- 4) direction i ---------------------- */
.Lpa4:
        cmpq    $2, %r12
        jb      .Lpdone                     /* nx == 1 : nothing   */
        movq    %r9, %rdi
        movq    %r8, %rsi
        leaq    (%rsi, %r15), %rdx
        VSUBARR %rdi, %rdx, -224(%rbp)      /* planes 0..n-2 -= 1..n-1 */
        leaq    (%rdi, %r15), %rdx
        VSUBARR %rdx, %rsi, -224(%rbp)      /* planes 1..n-1 -= 0..n-2 */
.Lpdone:
        ret
