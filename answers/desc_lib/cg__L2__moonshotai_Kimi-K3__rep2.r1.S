/* ------------------------------------------------------------------
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * Conjugate gradient for the 7-point Laplacian on an nx x ny x nz
 * grid with zero Dirichlet boundary conditions.
 *
 * work is split into three arrays of N = nx*ny*nz doubles:
 *      r = work,  p = work + N,  t = work + 2*N     (t holds A*u)
 *
 * System V ABI:  nx=rdi  ny=rsi  nz=rdx  iters=rcx  b=r8  x=r9
 *                work = 7th argument on the stack
 * Returns r_iters^T r_iters in xmm0.
 *
 * Register use inside the body:
 *   r12 = N,  r13 = ny*nz,  r14 = nz,  r15 = iteration counter
 *   ymm12 = broadcast(6.0)           (constant, whole function)
 *   xmm14 = current r^T r            (survives all helper macros)
 * Macros below only clobber rax, rcx, rdx, rsi, rdi, r8, r11 and
 * ymm0-ymm5 / ymm11.
 *
 * Uses SSE2/AVX/AVX2 only.  No function calls.
 * ------------------------------------------------------------------ */

    .equ LCL_NX,     -48
    .equ LCL_NZ,     -64
    .equ LCL_ITERS,  -72
    .equ LCL_B,      -80
    .equ LCL_X,      -88
    .equ LCL_WORK,   -96
    .equ LCL_NLINES, -104
    .equ LCL_P,      -112
    .equ LCL_T,      -120
    .equ LCL_R,      -128

/* ------------------------------------------------------------------
 * SUBCORE:  for (i = 0; i < rcx; i++) rdi[i] -= rsi[i]
 * in:  rdi = dst, rsi = src, rcx = length (>= 0)
 * clobbers: rax, rcx, ymm0-ymm3
 * ------------------------------------------------------------------ */
    .macro SUBCORE
    xor  %eax, %eax
    cmp  $16, %rcx
    jb   .Lsc_t4\@
    .p2align 4
.Lsc_16\@:
    vmovupd  (%rdi,%rax,8), %ymm0
    vsubpd   (%rsi,%rax,8), %ymm0, %ymm0
    vmovupd  %ymm0, (%rdi,%rax,8)
    vmovupd  32(%rdi,%rax,8), %ymm1
    vsubpd   32(%rsi,%rax,8), %ymm1, %ymm1
    vmovupd  %ymm1, 32(%rdi,%rax,8)
    vmovupd  64(%rdi,%rax,8), %ymm2
    vsubpd   64(%rsi,%rax,8), %ymm2, %ymm2
    vmovupd  %ymm2, 64(%rdi,%rax,8)
    vmovupd  96(%rdi,%rax,8), %ymm3
    vsubpd   96(%rsi,%rax,8), %ymm3, %ymm3
    vmovupd  %ymm3, 96(%rdi,%rax,8)
    add  $16, %rax
    sub  $16, %rcx
    cmp  $16, %rcx
    jae  .Lsc_16\@
.Lsc_t4\@:
    cmp  $4, %rcx
    jb   .Lsc_t1\@
.Lsc_4\@:
    vmovupd  (%rdi,%rax,8), %ymm0
    vsubpd   (%rsi,%rax,8), %ymm0, %ymm0
    vmovupd  %ymm0, (%rdi,%rax,8)
    add  $4, %rax
    sub  $4, %rcx
    cmp  $4, %rcx
    jae  .Lsc_4\@
.Lsc_t1\@:
    test %rcx, %rcx
    jz   .Lsc_done\@
.Lsc_1\@:
    vmovsd  (%rdi,%rax,8), %xmm0
    vsubsd  (%rsi,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rax,8)
    inc  %rax
    dec  %rcx
    jnz  .Lsc_1\@
.Lsc_done\@:
    .endm

/* ------------------------------------------------------------------
 * LAPLACIAN:  r10[0..N) = A * r9[0..N)   (src and dst differ)
 * in:   r9 = src, r10 = dst
 * uses: r12 = N, r13 = ny*nz, r14 = nz, ymm12 = broadcast(6.0),
 *       LCL_NX(%rbp) = nx, LCL_NLINES(%rbp) = nx*ny
 * clobbers: rax, rcx, rdx, rsi, rdi, r8, r11, ymm0-ymm3
 *
 * Strategy: dst = 6*src, then subtract every existing interior
 * neighbour once (missing neighbours are the zero boundary values).
 * ------------------------------------------------------------------ */
    .macro LAPLACIAN
    /* dst = 6 * src */
    xor  %eax, %eax
    mov  %r12, %rcx
    cmp  $16, %rcx
    jb   .Llp_t4\@
    .p2align 4
.Llp_16\@:
    vmulpd  (%r9,%rax,8), %ymm12, %ymm0
    vmulpd  32(%r9,%rax,8), %ymm12, %ymm1
    vmulpd  64(%r9,%rax,8), %ymm12, %ymm2
    vmulpd  96(%r9,%rax,8), %ymm12, %ymm3
    vmovupd %ymm0, (%r10,%rax,8)
    vmovupd %ymm1, 32(%r10,%rax,8)
    vmovupd %ymm2, 64(%r10,%rax,8)
    vmovupd %ymm3, 96(%r10,%rax,8)
    add  $16, %rax
    sub  $16, %rcx
    cmp  $16, %rcx
    jae  .Llp_16\@
.Llp_t4\@:
    cmp  $4, %rcx
    jb   .Llp_t1\@
.Llp_4\@:
    vmulpd  (%r9,%rax,8), %ymm12, %ymm0
    vmovupd %ymm0, (%r10,%rax,8)
    add  $4, %rax
    sub  $4, %rcx
    cmp  $4, %rcx
    jae  .Llp_4\@
.Llp_t1\@:
    test %rcx, %rcx
    jz   .Llp_idir\@
.Llp_1\@:
    vmulsd  (%r9,%rax,8), %xmm12, %xmm0
    vmovsd  %xmm0, (%r10,%rax,8)
    inc  %rax
    dec  %rcx
    jnz  .Llp_1\@
.Llp_idir\@:
    /* i-direction neighbours (stride ny*nz), whole grid contiguous */
    mov  %r10, %rdx
    mov  %r9, %rsi
    lea  (%rdx,%r13,8), %rdi          /* dst + nynz */
    mov  %r12, %rcx
    sub  %r13, %rcx                   /* len = N - nynz */
    SUBCORE
    mov  %rdx, %rdi
    lea  (%rsi,%r13,8), %rsi          /* src + nynz */
    mov  %r12, %rcx
    sub  %r13, %rcx
    SUBCORE
    /* j-direction neighbours (stride nz), one i-slab at a time */
    xor  %r11d, %r11d                 /* i */
    xor  %r8d, %r8d                   /* slab base = i*nynz */
.Llp_j\@:
    lea  (%r10,%r8,8), %rdx
    lea  (%r9,%r8,8), %rsi
    lea  (%rdx,%r14,8), %rdi          /* dst + nz */
    mov  %r13, %rcx
    sub  %r14, %rcx                   /* len = nynz - nz */
    SUBCORE
    mov  %rdx, %rdi
    lea  (%rsi,%r14,8), %rsi          /* src + nz */
    mov  %r13, %rcx
    sub  %r14, %rcx
    SUBCORE
    add  %r13, %r8
    inc  %r11
    cmp  LCL_NX(%rbp), %r11
    jb   .Llp_j\@
    /* k-direction neighbours (stride 1), one (i,j) line at a time */
    xor  %r11d, %r11d                 /* line */
    xor  %r8d, %r8d                   /* line base = line*nz */
.Llp_k\@:
    lea  (%r10,%r8,8), %rdx
    lea  (%r9,%r8,8), %rsi
    lea  8(%rdx), %rdi                /* dst + 1 */
    lea  -1(%r14), %rcx               /* len = nz - 1 */
    SUBCORE
    mov  %rdx, %rdi
    lea  8(%rsi), %rsi                /* src + 1 */
    lea  -1(%r14), %rcx
    SUBCORE
    add  %r14, %r8
    inc  %r11
    cmp  LCL_NLINES(%rbp), %r11
    jb   .Llp_k\@
    .endm

/* ------------------------------------------------------------------
 * INITRP: r0 = b - t ; p0 = r0 ; return r0^T r0 in xmm0
 * in: rdi = r, rsi = b, rdx = t, r8 = p, rcx = N
 * clobbers: rax, rcx, ymm0-ymm5
 * ------------------------------------------------------------------ */
    .macro INITRP
    xor  %eax, %eax
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    cmp  $8, %rcx
    jb   .Lin_t4\@
    .p2align 4
.Lin_8\@:
    vmovupd  (%rsi,%rax,8), %ymm2
    vsubpd   (%rdx,%rax,8), %ymm2, %ymm2
    vmovupd  %ymm2, (%rdi,%rax,8)
    vmovupd  %ymm2, (%r8,%rax,8)
    vmulpd   %ymm2, %ymm2, %ymm4
    vaddpd   %ymm4, %ymm0, %ymm0
    vmovupd  32(%rsi,%rax,8), %ymm3
    vsubpd   32(%rdx,%rax,8), %ymm3, %ymm3
    vmovupd  %ymm3, 32(%rdi,%rax,8)
    vmovupd  %ymm3, 32(%r8,%rax,8)
    vmulpd   %ymm3, %ymm3, %ymm5
    vaddpd   %ymm5, %ymm1, %ymm1
    add  $8, %rax
    sub  $8, %rcx
    cmp  $8, %rcx
    jae  .Lin_8\@
.Lin_t4\@:
    cmp  $4, %rcx
    jb   .Lin_t1\@
    vmovupd  (%rsi,%rax,8), %ymm2
    vsubpd   (%rdx,%rax,8), %ymm2, %ymm2
    vmovupd  %ymm2, (%rdi,%rax,8)
    vmovupd  %ymm2, (%r8,%rax,8)
    vmulpd   %ymm2, %ymm2, %ymm4
    vaddpd   %ymm4, %ymm0, %ymm0
    add  $4, %rax
    sub  $4, %rcx
.Lin_t1\@:
    vaddpd %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    test %rcx, %rcx
    jz   .Lin_done\@
.Lin_1\@:
    vmovsd  (%rsi,%rax,8), %xmm2
    vsubsd  (%rdx,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rdi,%rax,8)
    vmovsd  %xmm2, (%r8,%rax,8)
    vmulsd  %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    inc  %rax
    dec  %rcx
    jnz  .Lin_1\@
.Lin_done\@:
    .endm

/* ------------------------------------------------------------------
 * DOTPROD: returns rdi[0..rcx) . rsi[0..rcx) in xmm0
 * clobbers: rax, rcx, ymm0-ymm3
 * ------------------------------------------------------------------ */
    .macro DOTPROD
    xor  %eax, %eax
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    cmp  $8, %rcx
    jb   .Ldp_t4\@
    .p2align 4
.Ldp_8\@:
    vmovupd  (%rdi,%rax,8), %ymm2
    vmulpd   (%rsi,%rax,8), %ymm2, %ymm2
    vaddpd   %ymm2, %ymm0, %ymm0
    vmovupd  32(%rdi,%rax,8), %ymm3
    vmulpd   32(%rsi,%rax,8), %ymm3, %ymm3
    vaddpd   %ymm3, %ymm1, %ymm1
    add  $8, %rax
    sub  $8, %rcx
    cmp  $8, %rcx
    jae  .Ldp_8\@
.Ldp_t4\@:
    cmp  $4, %rcx
    jb   .Ldp_t1\@
    vmovupd  (%rdi,%rax,8), %ymm2
    vmulpd   (%rsi,%rax,8), %ymm2, %ymm2
    vaddpd   %ymm2, %ymm0, %ymm0
    add  $4, %rax
    sub  $4, %rcx
.Ldp_t1\@:
    vaddpd %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    test %rcx, %rcx
    jz   .Ldp_done\@
.Ldp_1\@:
    vmovsd  (%rdi,%rax,8), %xmm2
    vmulsd  (%rsi,%rax,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    inc  %rax
    dec  %rcx
    jnz  .Ldp_1\@
.Ldp_done\@:
    .endm

/* ------------------------------------------------------------------
 * AXPY: rdi[0..rcx) += ymm11(scalar) * rsi[0..rcx)
 * clobbers: rax, rcx, ymm0-ymm1
 * ------------------------------------------------------------------ */
    .macro AXPY
    xor  %eax, %eax
    cmp  $8, %rcx
    jb   .Lax_t4\@
    .p2align 4
.Lax_8\@:
    vmovupd  (%rdi,%rax,8), %ymm0
    vmulpd   (%rsi,%rax,8), %ymm11, %ymm1
    vaddpd   %ymm1, %ymm0, %ymm0
    vmovupd  %ymm0, (%rdi,%rax,8)
    vmovupd  32(%rdi,%rax,8), %ymm0
    vmulpd   32(%rsi,%rax,8), %ymm11, %ymm1
    vaddpd   %ymm1, %ymm0, %ymm0
    vmovupd  %ymm0, 32(%rdi,%rax,8)
    add  $8, %rax
    sub  $8, %rcx
    cmp  $8, %rcx
    jae  .Lax_8\@
.Lax_t4\@:
    cmp  $4, %rcx
    jb   .Lax_t1\@
    vmovupd  (%rdi,%rax,8), %ymm0
    vmulpd   (%rsi,%rax,8), %ymm11, %ymm1
    vaddpd   %ymm1, %ymm0, %ymm0
    vmovupd  %ymm0, (%rdi,%rax,8)
    add  $4, %rax
    sub  $4, %rcx
.Lax_t1\@:
    test %rcx, %rcx
    jz   .Lax_done\@
.Lax_1\@:
    vmulsd  (%rsi,%rax,8), %xmm11, %xmm1
    vaddsd  (%rdi,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi,%rax,8)
    inc  %rax
    dec  %rcx
    jnz  .Lax_1\@
.Lax_done\@:
    .endm

/* ------------------------------------------------------------------
 * RUPDATE: r -= ymm11(scalar) * t ; returns new r^T r in xmm0
 * in: rdi = r, rsi = t, rcx = N
 * clobbers: rax, rcx, ymm0-ymm5
 * ------------------------------------------------------------------ */
    .macro RUPDATE
    xor  %eax, %eax
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    cmp  $8, %rcx
    jb   .Lru_t4\@
    .p2align 4
.Lru_8\@:
    vmovupd  (%rdi,%rax,8), %ymm2
    vmulpd   (%rsi,%rax,8), %ymm11, %ymm3
    vsubpd   %ymm3, %ymm2, %ymm2
    vmovupd  %ymm2, (%rdi,%rax,8)
    vmulpd   %ymm2, %ymm2, %ymm4
    vaddpd   %ymm4, %ymm0, %ymm0
    vmovupd  32(%rdi,%rax,8), %ymm3
    vmulpd   32(%rsi,%rax,8), %ymm11, %ymm5
    vsubpd   %ymm5, %ymm3, %ymm3
    vmovupd  %ymm3, 32(%rdi,%rax,8)
    vmulpd   %ymm3, %ymm3, %ymm4
    vaddpd   %ymm4, %ymm1, %ymm1
    add  $8, %rax
    sub  $8, %rcx
    cmp  $8, %rcx
    jae  .Lru_8\@
.Lru_t4\@:
    cmp  $4, %rcx
    jb   .Lru_t1\@
    vmovupd  (%rdi,%rax,8), %ymm2
    vmulpd   (%rsi,%rax,8), %ymm11, %ymm3
    vsubpd   %ymm3, %ymm2, %ymm2
    vmovupd  %ymm2, (%rdi,%rax,8)
    vmulpd   %ymm2, %ymm2, %ymm4
    vaddpd   %ymm4, %ymm0, %ymm0
    add  $4, %rax
    sub  $4, %rcx
.Lru_t1\@:
    vaddpd %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    test %rcx, %rcx
    jz   .Lru_done\@
.Lru_1\@:
    vmovsd  (%rdi,%rax,8), %xmm2
    vmulsd  (%rsi,%rax,8), %xmm11, %xmm3
    vsubsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdi,%rax,8)
    vmulsd  %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    inc  %rax
    dec  %rcx
    jnz  .Lru_1\@
.Lru_done\@:
    .endm

/* ------------------------------------------------------------------
 * PUPDATE: p = r + ymm11(scalar) * p
 * in: rdi = p, rsi = r, rcx = N
 * clobbers: rax, rcx, ymm0-ymm1
 * ------------------------------------------------------------------ */
    .macro PUPDATE
    xor  %eax, %eax
    cmp  $8, %rcx
    jb   .Lpu_t4\@
    .p2align 4
.Lpu_8\@:
    vmulpd   (%rdi,%rax,8), %ymm11, %ymm0
    vaddpd   (%rsi,%rax,8), %ymm0, %ymm0
    vmovupd  %ymm0, (%rdi,%rax,8)
    vmulpd   32(%rdi,%rax,8), %ymm11, %ymm1
    vaddpd   32(%rsi,%rax,8), %ymm1, %ymm1
    vmovupd  %ymm1, 32(%rdi,%rax,8)
    add  $8, %rax
    sub  $8, %rcx
    cmp  $8, %rcx
    jae  .Lpu_8\@
.Lpu_t4\@:
    cmp  $4, %rcx
    jb   .Lpu_t1\@
    vmulpd   (%rdi,%rax,8), %ymm11, %ymm0
    vaddpd   (%rsi,%rax,8), %ymm0, %ymm0
    vmovupd  %ymm0, (%rdi,%rax,8)
    add  $4, %rax
    sub  $4, %rcx
.Lpu_t1\@:
    test %rcx, %rcx
    jz   .Lpu_done\@
.Lpu_1\@:
    vmulsd  (%rdi,%rax,8), %xmm11, %xmm0
    vaddsd  (%rsi,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rax,8)
    inc  %rax
    dec  %rcx
    jnz  .Lpu_1\@
.Lpu_done\@:
    .endm

    .section .rodata
    .p2align 3
.LCsix:
    .double 6.0

    .text
    .p2align 4
    .globl cg
    .type cg, @function
cg:
    push %rbp
    mov  %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $112, %rsp

    /* save arguments */
    mov  %rdi, LCL_NX(%rbp)
    mov  %rdx, LCL_NZ(%rbp)
    mov  %rcx, LCL_ITERS(%rbp)
    mov  %r8,  LCL_B(%rbp)
    mov  %r9,  LCL_X(%rbp)
    mov  16(%rbp), %rax               /* 7th argument: work */
    mov  %rax, LCL_WORK(%rbp)

    /* derived sizes */
    mov  %rdx, %r14                   /* r14 = nz */
    imul %rsi, %rdx                   /* ny*nz */
    mov  %rdx, %r13                   /* r13 = nynz */
    mov  %rdi, %rax
    imul %rsi, %rax                   /* nx*ny */
    mov  %rax, LCL_NLINES(%rbp)
    imul %r14, %rax                   /* nx*ny*nz */
    mov  %rax, %r12                   /* r12 = N */

    /* constant 6.0 in all lanes of ymm12 */
    vbroadcastsd .LCsix(%rip), %ymm12

    /* partition work: r, p, t */
    mov  LCL_WORK(%rbp), %rax
    mov  %rax, LCL_R(%rbp)
    lea  (%rax,%r12,8), %rbx
    mov  %rbx, LCL_P(%rbp)
    lea  (%rbx,%r12,8), %rax
    mov  %rax, LCL_T(%rbp)

    /* t = A * x */
    mov  LCL_X(%rbp), %r9
    mov  LCL_T(%rbp), %r10
    LAPLACIAN

    /* r = b - t ; p = r ; xmm0 = r^T r */
    mov  LCL_R(%rbp), %rdi
    mov  LCL_B(%rbp), %rsi
    mov  LCL_T(%rbp), %rdx
    mov  LCL_P(%rbp), %r8
    mov  %r12, %rcx
    INITRP
    vmovapd %xmm0, %xmm14             /* xmm14 = rr (kept live) */

    xor  %r15d, %r15d                 /* m = 0 */
    cmp  LCL_ITERS(%rbp), %r15
    jge  .Lcg_done

    .p2align 4
.Lcg_iter:
    /* t = A * p */
    mov  LCL_P(%rbp), %r9
    mov  LCL_T(%rbp), %r10
    LAPLACIAN

    /* xmm0 = p^T (A p) */
    mov  LCL_P(%rbp), %rdi
    mov  LCL_T(%rbp), %rsi
    mov  %r12, %rcx
    DOTPROD

    /* alpha = rr / (p^T A p), broadcast to ymm11 */
    vdivsd %xmm0, %xmm14, %xmm13
    vbroadcastsd %xmm13, %ymm11

    /* x += alpha * p */
    mov  LCL_X(%rbp), %rdi
    mov  LCL_P(%rbp), %rsi
    mov  %r12, %rcx
    AXPY

    /* r -= alpha * (A p) ; xmm0 = new r^T r */
    mov  LCL_R(%rbp), %rdi
    mov  LCL_T(%rbp), %rsi
    mov  %r12, %rcx
    RUPDATE

    /* beta = rr_new / rr_old ; rr = rr_new */
    vdivsd %xmm14, %xmm0, %xmm15
    vmovapd %xmm0, %xmm14
    vbroadcastsd %xmm15, %ymm11

    /* p = r + beta * p */
    mov  LCL_P(%rbp), %rdi
    mov  LCL_R(%rbp), %rsi
    mov  %r12, %rcx
    PUPDATE

    inc  %r15
    cmp  LCL_ITERS(%rbp), %r15
    jl   .Lcg_iter

.Lcg_done:
    vmovapd %xmm14, %xmm0             /* return r_iters^T r_iters */
    vzeroupper
    add  $112, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret
    .size cg, .-cg

    .section .note.GNU-stack,"",@progbits
