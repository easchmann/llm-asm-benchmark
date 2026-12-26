```asm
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
 * Uses SSE2/AVX/AVX2 only.  No function calls.
 * ------------------------------------------------------------------ */

    .equ LCL_NX,     -48
    .equ LCL_NY,     -56
    .equ LCL_NZ,     -64
    .equ LCL_ITERS,  -72
    .equ LCL_B,      -80
    .equ LCL_X,      -88
    .equ LCL_WORK,   -96
    .equ LCL_NLINES, -104
    .equ LCL_P,      -112
    .equ LCL_T,      -120

/* SUBCORE:  for (i = 0; i < rcx; i++) rdi[i] -= rsi[i]
 * in:  rdi = dst, rsi = src, rcx = length (>= 0)
 * clobbers: rax, rcx, ymm0-ymm3                                          */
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

/* LAPLACIAN:  r10[0..N) = A * r9[0..N)
 * in:   r9 = src, r10 = dst  (different arrays)
 * uses: r12 = N, r13 = ny*nz, r14 = nz, ymm12 = broadcast(6.0),
 *       LCL_NX(%rbp) = nx, LCL_NLINES(%rbp) = nx*ny
 * clobbers: rax, rcx, rdx, rsi, rdi, r8, r11, ymm0-ymm3                  */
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
    sub  $88, %rsp

    /* save arguments */
    mov  %rdi, LCL_NX(%rbp)
    mov  %rsi, LCL_NY(%rbp)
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
   