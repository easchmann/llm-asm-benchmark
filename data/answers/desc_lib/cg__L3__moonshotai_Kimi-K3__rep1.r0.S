```asm
/* cg.S
 *
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * Unpreconditioned conjugate gradient for the 3D 7-point Laplacian
 * (zero boundary conditions), AVX/AVX2 vectorized, no external calls.
 *
 * work layout:  r = work, p = work + n, q = work + 2*n   (n = nx*ny*nz)
 *
 * Register use after the prologue:
 *   rbx = nx        rbp = ny        r12 = nz        r13 = iters
 *   r14 = x         r15 = b
 *   xmm12 = rho (r.r of current residual)
 *   ymm13 = 6.0 broadcast
 *   ymm15 = alpha / beta broadcast (inside the iteration)
 *
 * Stack frame slots (rsp based, valid while macros run):
 *    0(%rsp) = n              8(%rsp) = work
 *   16(%rsp) = nz*8          24(%rsp) = ny*nz*8
 *   32(%rsp) = r             40(%rsp) = p
 *   48(%rsp) = q             56(%rsp) = rows = nx*ny
 *   64(%rsp) = rows - ny
 */

    .text
    .p2align 4
    .globl  cg
    .type   cg, @function

/* ------------------------------------------------------------------ */
/* ROWSUB: subtract the nz doubles at %rax from the nz doubles at %r9. */
/* Clobbers %rax, %rcx, %rdx, %ymm0/%xmm0.                             */
/* ------------------------------------------------------------------ */
    .macro ROWSUB
    movq    %r9, %rdx
    movq    %r12, %rcx
.Lrs_vec\@:
    cmpq    $4, %rcx
    jl      .Lrs_sc\@
    vmovupd (%rdx), %ymm0
    vsubpd  (%rax), %ymm0, %ymm0
    vmovupd %ymm0, (%rdx)
    addq    $32, %rax
    addq    $32, %rdx
    subq    $4, %rcx
    jmp     .Lrs_vec\@
.Lrs_sc\@:
    testq   %rcx, %rcx
    jle     .Lrs_done\@
    vmovsd  (%rdx), %xmm0
    vsubsd  (%rax), %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx)
    addq    $8, %rax
    addq    $8, %rdx
    decq    %rcx
    jmp     .Lrs_sc\@
.Lrs_done\@:
    .endm

/* ------------------------------------------------------------------ */
/* APPLYA: compute dest = A * src for the 7-point Laplacian.           */
/*   in:  %rsi = src, %rdi = dest                                      */
/* Clobbers %rax, %rcx, %rdx, %rsi, %r8-%r11, %ymm0-%ymm2.             */
/* Preserves rbx, rbp, r12-r15, xmm12, ymm13.                          */
/* ------------------------------------------------------------------ */
    .macro APPLYA
    movq    %rsi, %r8           /* current source row */
    movq    %rdi, %r9           /* current dest row   */
    movq    56(%rsp), %r10      /* rows remaining (rows - m) */
    xorl    %r11d, %r11d        /* j counter */
    movq    64(%rsp), %rsi      /* rows - ny */
.Laa_row\@:
    /* ---- k = 0: 6*u[0] - (nz > 1 ? u[1] : 0) ---- */
    vmovsd  (%r8), %xmm0
    vmulsd  %xmm13, %xmm0, %xmm0
    cmpq    $1, %r12
    jbe     .Laa_k0\@
    vmovsd  8(%r8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.Laa_k0\@:
    vmovsd  %xmm0, (%r9)
    /* ---- interior k = 1 .. nz-2: 6*u[k] - u[k-1] - u[k+1] ---- */
    movq    %r12, %rcx
    subq    $2, %rcx
    jle     .Laa_klast\@
    leaq    8(%r8), %rax
    leaq    8(%r9), %rdx
.Laa_kvec\@:
    cmpq    $4, %rcx
    jl      .Laa_ksc\@
    vmovupd (%rax), %ymm0
    vmovupd -8(%rax), %ymm1
    vmovupd 8(%rax), %ymm2
    vmulpd  %ymm13, %ymm0, %ymm0
    vsubpd  %ymm1, %ymm0, %ymm0
    vsubpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx)
    addq    $32, %rax
    addq    $32, %rdx
    subq    $4, %rcx
    jmp     .Laa_kvec\@
.Laa_ksc\@:
    testq   %rcx, %rcx
    jle     .Laa_klast\@
    vmovsd  (%rax), %xmm0
    vmulsd  %xmm13, %xmm0, %xmm0
    vmovsd  -8(%rax), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  8(%rax), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx)
    addq    $8, %rax
    addq    $8, %rdx
    decq    %rcx
    jmp     .Laa_ksc\@
.Laa_klast\@:
    /* ---- k = nz-1: 6*u[nz-1] - u[nz-2] (only if nz >= 2) ---- */
    cmpq    $1, %r12
    jbe     .Laa_kd\@
    leaq    -1(%r12), %rax
    vmovsd  (%r8,%rax,8), %xmm0
    vmulsd  %xmm13, %xmm0, %xmm0
    vmovsd  -8(%r8,%rax,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%rax,8)
.Laa_kd\@:
    /* ---- j-1 neighbour (same i-plane, previous row) ---- */
    testq   %r11, %r11
    jz      .Laa_jm\@
    movq    %r8, %rax
    subq    16(%rsp), %rax
    ROWSUB
.Laa_jm\@:
    /* ---- j+1 neighbour: apply when jcnt < ny-1 ---- */
    leaq    -1(%rbp), %rcx
    cmpq    %rcx, %r11
    jge     .Laa_jp\@
    movq    %r8, %rax
    addq    16(%rsp), %rax
    ROWSUB
.Laa_jp\@:
    /* ---- i-1 neighbour: apply when m >= ny, i.e. r10 <= rows-ny ---- */
    cmpq    %r10, %rsi
    jl      .Laa_im\@
    movq    %r8, %rax
    subq    24(%rsp), %rax
    ROWSUB
.Laa_im\@:
    /* ---- i+1 neighbour: apply when m < rows-ny, i.e. r10 > ny ---- */
    cmpq    %rbp, %r10
    jle     .Laa_ip\@
    movq    %r8, %rax
    addq    24(%rsp), %rax
    ROWSUB
.Laa_ip\@:
    addq    16(%rsp), %r8
    addq    16(%rsp), %r9
    incq    %r11
    cmpq    %rbp, %r11
    jne     .Laa_nc\@
