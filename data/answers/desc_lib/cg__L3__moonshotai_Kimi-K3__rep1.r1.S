/* cg.S
 *
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * Unpreconditioned conjugate gradient for the 3D 7-point Laplacian
 * (neighbours outside the grid count as zero), AVX/AVX2 vectorized,
 * no external calls.
 *
 * work layout:  r = work, p = work + n, q = work + 2*n  (n = nx*ny*nz)
 *
 * Register use after the prologue:
 *   rbx = nx   rbp = ny   r12 = nz   r13 = iters   r14 = x   r15 = b
 *   xmm12 = rho (r.r of current residual)
 *   ymm13 = 6.0 broadcast
 *
 * Stack frame slots (rsp based):
 *    0(%rsp) = n              8(%rsp) = work
 *   16(%rsp) = nz*8          24(%rsp) = ny*nz*8
 *   32(%rsp) = r             40(%rsp) = p
 *   48(%rsp) = q             56(%rsp) = rows = nx*ny
 *   64(%rsp) = rows - ny
 */

    .text

/* ------------------------------------------------------------------ */
/* ROWSUB: subtract the nz doubles at %rax from the nz doubles at %r9. */
/* Clobbers %rax, %rcx, %rdx, %ymm0/%xmm0.  Preserves %r9, %r12.       */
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
    movq    56(%rsp), %r10      /* rows remaining     */
    xorl    %r11d, %r11d        /* j counter          */
    movq    64(%rsp), %rsi      /* rows - ny          */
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
    /* ---- interior k = 1 .. nz-2 ---- */
    movq    %r12, %rcx
    subq    $2, %rcx
    jle     .Laa_kl\@
    leaq    8(%r8), %rax
    leaq    8(%r9), %rdx
.Laa_kv\@:
    cmpq    $4, %rcx
    jl      .Laa_ks\@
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
    jmp     .Laa_kv\@
.Laa_ks\@:
    testq   %rcx, %rcx
    jle     .Laa_kl\@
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
    jmp     .Laa_ks\@
.Laa_kl\@:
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
    /* ---- j-1 neighbour ---- */
    testq   %r11, %r11
    jz      .Laa_jm\@
    movq    %r8, %rax
    subq    16(%rsp), %rax
    ROWSUB
.Laa_jm\@:
    /* ---- j+1 neighbour (j < ny-1) ---- */
    leaq    -1(%rbp), %rcx
    cmpq    %rcx, %r11
    jge     .Laa_jp\@
    movq    %r8, %rax
    addq    16(%rsp), %rax
    ROWSUB
.Laa_jp\@:
    /* ---- i-1 neighbour (m >= ny, i.e. r10 <= rows-ny) ---- */
    cmpq    %r10, %rsi
    jl      .Laa_im\@
    movq    %r8, %rax
    subq    24(%rsp), %rax
    ROWSUB
.Laa_im\@:
    /* ---- i+1 neighbour (m < rows-ny, i.e. r10 > ny) ---- */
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
    jne     .Laa_nj\@
    xorl    %r11d, %r11d
.Laa_nj\@:
    decq    %r10
    jne     .Laa_row\@
    .endm

/* ------------------------------------------------------------------ */
    .p2align 4
    .globl  cg
    .type   cg, @function
cg:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $80, %rsp

    movq    %rdi, %rbx          /* nx    */
    movq    %rsi, %rbp          /* ny    */
    movq    %rdx, %r12          /* nz    */
    movq    %rcx, %r13          /* iters */
    movq    %r8,  %r15          /* b     */
    movq    %r9,  %r14          /* x     */
    movq    136(%rsp), %rax     /* work (7th argument) */
    movq    %rax, 8(%rsp)

    /* sizes and pointers */
    movq    %rbx, %rax
    imulq   %rbp, %rax          /* rows = nx*ny */
    movq    %rax, 56(%rsp)
    movq    %rax, %rcx
    subq    %rbp, %rcx
    movq    %rcx, 64(%rsp)      /* rows - ny */
    imulq   %r12, %rax          /* n = rows*nz */
    movq    %rax, 0(%rsp)
    movq    %r12, %rcx
    shlq    $3, %rcx
    movq    %rcx, 16(%rsp)      /* nz*8 */
    movq    %rbp, %rcx
    imulq   %r12, %rcx
    shlq    $3, %rcx
    movq    %rcx, 24(%rsp)      /* ny*nz*8 */
    movq    8(%rsp), %rdx
    movq    %rax, %rcx
    shlq    $3, %rcx            /* n*8 */
    movq    %rdx, 32(%rsp)      /* r = work */
    leaq    (%rdx,%rcx), %rsi
    movq    %rsi, 40(%rsp)      /* p = work + n */
    leaq    (%rsi,%rcx), %rsi
    movq    %rsi, 48(%rsp)      /* q = work + 2n */

    vbroadcastsd .LC6(%rip), %ymm13

    /* ---- q = A x ---- */
    movq    %r14, %rsi
    movq    48(%rsp), %rdi
    APPLYA

    /* ---- r = b - q; p = r; rho = r.r ---- */
    movq    0(%rsp), %rcx
    movq    %r15, %rax          /* b */
    movq    32(%rsp), %rdx      /* r */
    movq    40(%rsp), %rsi      /* p */
    movq    48(%rsp), %rdi      /* q */
    vxorpd  %ymm8, %ymm8, %ymm8
    vxorpd  %ymm9, %ymm9, %ymm9
.Linit_v8:
    cmpq    $8, %rcx
    jl      .Linit_v4
    vmovupd (%rax), %ymm0
    vsubpd  (%rdi), %ymm0, %ymm0
    vmovupd 32(%rax), %ymm1
    vsubpd  32(%rdi), %ymm1, %ymm1
    vmovupd %ymm0, (%rdx)
    vmovupd %ymm1, 32(%rdx)
    vmovupd %ymm0, (%rsi)
    vmovupd %ymm1, 32(%rsi)
    vmulpd  %ymm0, %ymm0, %ymm2
    vaddpd  %ymm2, %ymm8, %ymm8
    vmulpd  %ymm1, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm9, %ymm9
    addq    $64, %rax
    addq    $64, %rdx
    addq    $64, %rsi
    addq    $64, %rdi
    subq    $8, %rcx
    jmp     .Linit_v8
.Linit_v4:
    cmpq    $4, %rcx
    jl      .Linit_sc
    vmovupd (%rax), %ymm0
    vsubpd  (%rdi), %ymm0, %ymm0
    vmovupd %ymm0, (%rdx)
    vmovupd %ymm0, (%rsi)
    vmulpd  %ymm0, %ymm0, %ymm2
    vaddpd  %ymm2, %ymm8, %ymm8
    addq    $32, %rax
    addq    $32, %rdx
    addq    $32, %rsi
    addq    $32, %rdi
    subq    $4, %rcx
    jmp     .Linit_v4
.Linit_sc:
    testq   %rcx, %rcx
    jle     .Linit_done
    vmovsd  (%rax), %xmm0
    vsubsd  (%rdi), %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx)
    vmovsd  %xmm0, (%rsi)
    vmulsd  %xmm0, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm8, %xmm8
    addq    $8, %rax
    addq    $8, %rdx
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rcx
    jmp     .Linit_sc
.Linit_done:
    vaddpd  %ymm9, %ymm8, %ymm8
    vextractf128 $1, %ymm8, %xmm9
    vaddpd  %xmm9, %xmm8, %xmm8
    vunpckhpd %xmm8, %xmm8, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm12    /* rho */

    /* ---- iterations ---- */
    testq   %r13, %r13
    jle     .Lret
    .p2align 4
.Liter:
    /* q = A p */
    movq    40(%rsp), %rsi
    movq    48(%rsp), %rdi
    APPLYA

    /* dot = p.q */
    movq    0(%rsp), %rcx
    movq    40(%rsp), %rax
    movq    48(%rsp), %rdx
    vxorpd  %ymm8, %ymm8, %ymm8
    vxorpd  %ymm9, %ymm9, %ymm9
.Ldot_v8:
    cmpq    $8, %rcx
    jl      .Ldot_v4
    vmovupd (%rax), %ymm0
    vmovupd 32(%rax), %ymm1
    vmulpd  (%rdx), %ymm0, %ymm2
    vmulpd  32(%rdx), %ymm1, %ymm3
    vaddpd  %ymm2, %ymm8, %ymm8
    vaddpd  %ymm3, %ymm9, %ymm9
    addq    $64, %rax
    addq    $64, %rdx
    subq    $8, %rcx
    jmp     .Ldot_v8
.Ldot_v4:
    cmpq    $4, %rcx
    jl      .Ldot_sc
    vmovupd (%rax), %ymm0
    vmulpd  (%rdx), %ymm0, %ymm2
    vaddpd  %ymm2, %ymm8, %ymm8
    addq    $32, %rax
    addq    $32, %rdx
    subq    $4, %rcx
    jmp     .Ldot_v4
.Ldot_sc:
    testq   %rcx, %rcx
    jle     .Ldot_done
    vmovsd  (%rax), %xmm0
    vmulsd  (%rdx), %xmm0, %xmm2
    vaddsd  %xmm2, %xmm8, %xmm8
    addq    $8, %rax
    addq    $8, %rdx
    decq    %rcx
    jmp     .Ldot_sc
.Ldot_done:
    vaddpd  %ymm9, %ymm8, %ymm8
    vextractf128 $1, %ymm8, %xmm9
    vaddpd  %xmm9, %xmm8, %xmm8
    vunpckhpd %xmm8, %xmm8, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm10    /* dot */

    /* alpha = rho / dot */
    vdivsd  %xmm10, %xmm12, %xmm15
    vbroadcastsd %xmm15, %ymm15

    /* x += alpha*p; r -= alpha*q; rr_new = r.r */
    movq    0(%rsp), %rcx
    movq    %r14, %rax          /* x */
    movq    32(%rsp), %rdx      /* r */
    movq    40(%rsp), %rsi      /* p */
    movq    48(%rsp), %rdi      /* q */
    vxorpd  %ymm8, %ymm8, %ymm8
.Lupd_v4:
    cmpq    $4, %rcx
    jl      .Lupd_sc
    vmovupd (%rsi), %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0    /* alpha*p */
    vaddpd  (%rax), %ymm0, %ymm2
    vmovupd %ymm2, (%rax)
    vmovupd (%rdi), %ymm1
    vmulpd  %ymm15, %ymm1, %ymm1    /* alpha*q */
    vmovupd (%rdx), %ymm3
    vsubpd  %ymm1, %ymm3, %ymm3
    vmovupd %ymm3, (%rdx)
    vmulpd  %ymm3, %ymm3, %ymm2
    vaddpd  %ymm2, %ymm8, %ymm8
    addq    $32, %rax
    addq    $32, %rdx
    addq    $32, %rsi
    addq    $32, %rdi
    subq    $4, %rcx
    jmp     .Lupd_v4
.Lupd_sc:
    testq   %rcx, %rcx
    jle     .Lupd_done
    vmovsd  (%rsi), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vaddsd  (%rax), %xmm0, %xmm2
    vmovsd  %xmm2, (%rax)
    vmovsd  (%rdi), %xmm1
    vmulsd  %xmm15, %xmm1, %xmm1
    vmovsd  (%rdx), %xmm3
    vsubsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%rdx)
    vmulsd  %xmm3, %xmm3, %xmm2
    vaddsd  %xmm2, %xmm8, %xmm8
    addq    $8, %rax
    addq    $8, %rdx
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rcx
    jmp     .Lupd_sc
.Lupd_done:
    vextractf128 $1, %ymm8, %xmm9
    vaddpd  %xmm9, %xmm8, %xmm8
    vunpckhpd %xmm8, %xmm8, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm10    /* rr_new */

    /* beta = rr_new / rho; rho = rr_new */
    vdivsd  %xmm12, %xmm10, %xmm11
    vmovaps %xmm10, %xmm12
    vbroadcastsd %xmm11, %ymm15

    /* p = r + beta*p */
    movq    0(%rsp), %rcx
    movq    32(%rsp), %rax      /* r */
    movq    40(%rsp), %rdx      /* p */
.Lp_v4:
    cmpq    $4, %rcx
    jl      .Lp_sc
    vmovupd (%rdx), %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vaddpd  (%rax), %ymm0, %ymm0
    vmovupd %ymm0, (%rdx)
    addq    $32, %rax
    addq    $32, %rdx
    subq    $4, %rcx
    jmp     .Lp_v4
.Lp_sc:
    testq   %rcx, %rcx
    jle     .Lp_done
    vmovsd  (%rdx), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vaddsd  (%rax), %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx)
    addq    $8, %rax
    addq    $8, %rdx
    decq    %rcx
    jmp     .Lp_sc
.Lp_done:
    decq    %r13
    jne     .Liter

.Lret:
    vmovaps %xmm12, %xmm0       /* return final r.r */
    vzeroupper
    addq    $80, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   cg, .-cg

    .section .rodata
    .p2align 3
.LC6:
    .double 6.0

    .section .note.GNU-stack,"",@progbits
