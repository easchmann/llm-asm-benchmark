/* call-id: 438534
 *
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * Unpreconditioned conjugate gradient for the 3D 7-point Laplacian.
 * work is split into r (first N doubles), p (next N), Ap (last N).
 */

        .text

/* ---------- stack frame slots (relative to %rbp) ---------- */
        .equ    S_NX,    -48
        .equ    S_NY,    -56
        .equ    S_NZ,    -64
        .equ    S_ITERS, -72
        .equ    S_B,     -80
        .equ    S_X,     -88
        .equ    S_R,     -96
        .equ    S_P,     -104
        .equ    S_AP,    -112
        .equ    S_N,     -120
        .equ    S_ROWB,  -128
        .equ    S_PLNB,  -136
        .equ    S_RR,    -144
        .equ    S_AU,    -152
        .equ    S_AV,    -160
        .equ    S_ALPHA, -168

/* ===========================================================
 *  DOT:  %rsi = a, %rdi = b, %r8 = count  ->  %xmm0 = a.b
 *  clobbers %rcx, %rdx, %ymm0-%ymm2
 * =========================================================== */
.macro DOT
        vxorpd  %xmm0, %xmm0, %xmm0
        vxorpd  %ymm0, %ymm0, %ymm0
        xorq    %rcx, %rcx
        movq    %r8, %rdx
        andq    $-4, %rdx
        shlq    $3, %rdx
.LdotV\@:
        cmpq    %rdx, %rcx
        jge     .LdotVE\@
        vmovupd (%rsi,%rcx), %ymm1
        vmovupd (%rdi,%rcx), %ymm2
        vmulpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    $32, %rcx
        jmp     .LdotV\@
.LdotVE\@:
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        movq    %r8, %rdx
        shlq    $3, %rdx
.LdotS\@:
        cmpq    %rdx, %rcx
        jge     .LdotSE\@
        vmovsd  (%rsi,%rcx), %xmm1
        vmulsd  (%rdi,%rcx), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $8, %rcx
        jmp     .LdotS\@
.LdotSE\@:
.endm

/* ===========================================================
 *  AXPY: y += a*x    %rsi = y, %rdi = x, %r8 = count,
 *                    %ymm15 = broadcast a
 * =========================================================== */
.macro AXPY
        xorq    %rcx, %rcx
        movq    %r8, %rdx
        andq    $-4, %rdx
        shlq    $3, %rdx
.LaxV\@:
        cmpq    %rdx, %rcx
        jge     .LaxVE\@
        vmovupd (%rdi,%rcx), %ymm1
        vmulpd  %ymm15, %ymm1, %ymm1
        vmovupd (%rsi,%rcx), %ymm2
        vaddpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%rsi,%rcx)
        addq    $32, %rcx
        jmp     .LaxV\@
.LaxVE\@:
        movq    %r8, %rdx
        shlq    $3, %rdx
.LaxS\@:
        cmpq    %rdx, %rcx
        jge     .LaxSE\@
        vmovsd  (%rdi,%rcx), %xmm1
        vmulsd  %xmm15, %xmm1, %xmm1
        vaddsd  (%rsi,%rcx), %xmm1, %xmm1
        vmovsd  %xmm1, (%rsi,%rcx)
        addq    $8, %rcx
        jmp     .LaxS\@
.LaxSE\@:
.endm

/* ===========================================================
 *  XPAY: p = r + beta*p   %rsi = p, %rdi = r, %r8 = count,
 *                         %ymm15 = broadcast beta
 * =========================================================== */
.macro XPAY
        xorq    %rcx, %rcx
        movq    %r8, %rdx
        andq    $-4, %rdx
        shlq    $3, %rdx
.LxpV\@:
        cmpq    %rdx, %rcx
        jge     .LxpVE\@
        vmovupd (%rsi,%rcx), %ymm1
        vmulpd  %ymm15, %ymm1, %ymm1
        vmovupd (%rdi,%rcx), %ymm2
        vaddpd  %ymm1, %ymm2, %ymm1
        vmovupd %ymm1, (%rsi,%rcx)
        addq    $32, %rcx
        jmp     .LxpV\@
.LxpVE\@:
        movq    %r8, %rdx
        shlq    $3, %rdx
.LxpS\@:
        cmpq    %rdx, %rcx
        jge     .LxpSE\@
        vmovsd  (%rsi,%rcx), %xmm1
        vmulsd  %xmm15, %xmm1, %xmm1
        vaddsd  (%rdi,%rcx), %xmm1, %xmm1
        vmovsd  %xmm1, (%rsi,%rcx)
        addq    $8, %rcx
        jmp     .LxpS\@
.LxpSE\@:
.endm

/* ===========================================================
 *  APPLY_A:  v = A*u,  u pointer in S_AU, v pointer in S_AV
 *  clobbers most GPRs and %ymm0-%ymm10
 * =========================================================== */
.macro APPLY_A
        movq    $0x4018000000000000, %rax       /* 6.0 */
        movq    %rax, %xmm8
        vbroadcastsd %xmm8, %ymm8
        movq    $0x3ff0000000000000, %rax       /* 1.0 */
        movq    %rax, %xmm9
        vbroadcastsd %xmm9, %ymm9
        vxorpd  %ymm10, %ymm10, %ymm10          /* 0.0 */

        movq    S_AU(%rbp), %r14                /* u row pointer */
        movq    S_AV(%rbp), %r15                /* v row pointer */
        xorq    %rbx, %rbx                      /* i = 0 */
.LiL\@:
        cmpq    S_NX(%rbp), %rbx
        jge     .LiE\@
        xorq    %r11, %r11                      /* j = 0 */
.LjL\@:
        cmpq    S_NY(%rbp), %r11
        jge     .LjE\@

        /* ---- neighbour pointers / coefficients ---- */
        movq    %r14, %rsi                      /* j-1 */
        vmovapd %ymm10, %ymm4
        testq   %r11, %r11
        jz      .Lnjm\@
        subq    S_ROWB(%rbp), %rsi
        vmovapd %ymm9, %ymm4
.Lnjm\@:
        movq    %r14, %rdi                      /* j+1 */
        vmovapd %ymm10, %ymm5
        movq    S_NY(%rbp), %r10
        decq    %r10
        cmpq    %r10, %r11
        jge     .Lnjp\@
        addq    S_ROWB(%rbp), %rdi
        vmovapd %ymm9, %ymm5
.Lnjp\@:
        movq    %r14, %r8                       /* i-1 */
        vmovapd %ymm10, %ymm6
        testq   %rbx, %rbx
        jz      .Lnim\@
        subq    S_PLNB(%rbp), %r8
        vmovapd %ymm9, %ymm6
.Lnim\@:
        movq    %r14, %r9                       /* i+1 */
        vmovapd %ymm10, %ymm7
        movq    S_NX(%rbp), %r10
        decq    %r10
        cmpq    %r10, %rbx
        jge     .Lnip\@
        addq    S_PLNB(%rbp), %r9
        vmovapd %ymm9, %ymm7
.Lnip\@:

        /* ---- pass 1: v = 6*u - (j-,j+,i-,i+) ---- */
        xorq    %r12, %r12
        movq    S_NZ(%rbp), %r13
        andq    $-4, %r13
        shlq    $3, %r13
.LkV\@:
        cmpq    %r13, %r12
        jge     .LkVE\@
        vmovupd (%r14,%r12), %ymm0
        vmulpd  %ymm8, %ymm0, %ymm0
        vmovupd (%rsi,%r12), %ymm1
        vmulpd  %ymm4, %ymm1, %ymm1
        vsubpd  %ymm1, %ymm0, %ymm0
        vmovupd (%rdi,%r12), %ymm1
        vmulpd  %ymm5, %ymm1, %ymm1
        vsubpd  %ymm1, %ymm0, %ymm0
        vmovupd (%r8,%r12), %ymm1
        vmulpd  %ymm6, %ymm1, %ymm1
        vsubpd  %ymm1, %ymm0, %ymm0
        vmovupd (%r9,%r12), %ymm1
        vmulpd  %ymm7, %ymm1, %ymm1
        vsubpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%r15,%r12)
        addq    $32, %r12
        jmp     .LkV\@
.LkVE\@:
        movq    S_NZ(%rbp), %r13
        shlq    $3, %r13
.LkS\@:
        cmpq    %r13, %r12
        jge     .LkSE\@
        vmovsd  (%r14,%r12), %xmm0
        vmulsd  %xmm8, %xmm0, %xmm0
        vmovsd  (%rsi,%r12), %xmm1
        vmulsd  %xmm4, %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  (%rdi,%r12), %xmm1
        vmulsd  %xmm5, %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  (%r8,%r12), %xmm1
        vmulsd  %xmm6, %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  (%r9,%r12), %xmm1
        vmulsd  %xmm7, %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%r15,%r12)
        addq    $8, %r12
        jmp     .LkS\@
.LkSE\@:

        /* ---- pass 2: k-direction neighbours ---- */
        movq    S_NZ(%rbp), %r10
        cmpq    $2, %r10
        jl      .LkdE\@
        /* v[0] -= u[1] */
        vmovsd  (%r15), %xmm0
        vsubsd  8(%r14), %xmm0, %xmm0
        vmovsd  %xmm0, (%r15)
        /* v[nz-1] -= u[nz-2] */
        leaq    -8(,%r10,8), %rax
        vmovsd  (%r15,%rax), %xmm0
        vsubsd  -8(%r14,%rax), %xmm0, %xmm0
        vmovsd  %xmm0, (%r15,%rax)
        /* interior k = 1 .. nz-2 */
        movq    %r10, %rcx
        subq    $2, %rcx
        jle     .LkdE\@
        movq    $8, %r12
        movq    %rcx, %r13
        andq    $-4, %r13
        shlq    $3, %r13
        addq    $8, %r13
.LkdV\@:
        cmpq    %r13, %r12
        jge     .LkdVE\@
        vmovupd -8(%r14,%r12), %ymm1
        vmovupd 8(%r14,%r12), %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1
        vmovupd (%r15,%r12), %ymm0
        vsubpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%r15,%r12)
        addq    $32, %r12
        jmp     .LkdV\@
.LkdVE\@:
        leaq    -8(,%r10,8), %r13
.LkdS\@:
        cmpq    %r13, %r12
        jge     .LkdE\@
        vmovsd  -8(%r14,%r12), %xmm1
        vaddsd  8(%r14,%r12), %xmm1, %xmm1
        vmovsd  (%r15,%r12), %xmm0
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%r15,%r12)
        addq    $8, %r12
        jmp     .LkdS\@
.LkdE\@:

        /* next row */
        addq    S_ROWB(%rbp), %r14
        addq    S_ROWB(%rbp), %r15
        incq    %r11
        jmp     .LjL\@
.LjE\@:
        incq    %rbx
        jmp     .LiL\@
.LiE\@:
.endm

/* =========================== cg =========================== */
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
        subq    $168, %rsp

        movq    %rdi, S_NX(%rbp)
        movq    %rsi, S_NY(%rbp)
        movq    %rdx, S_NZ(%rbp)
        movq    %rcx, S_ITERS(%rbp)
        movq    %r8,  S_B(%rbp)
        movq    %r9,  S_X(%rbp)
        movq    16(%rbp), %rax                  /* work */
        movq    %rax, S_R(%rbp)

        /* sizes */
        movq    S_NY(%rbp), %rax
        imulq   S_NZ(%rbp), %rax                /* ny*nz */
        movq    %rax, %rcx
        shlq    $3, %rcx
        movq    %rcx, S_PLNB(%rbp)
        imulq   S_NX(%rbp), %rax                /* N */
        movq    %rax, S_N(%rbp)
        movq    S_NZ(%rbp), %rcx
        shlq    $3, %rcx
        movq    %rcx, S_ROWB(%rbp)

        movq    S_R(%rbp), %rcx
        leaq    (%rcx,%rax,8), %rdx
        movq    %rdx, S_P(%rbp)
        leaq    (%rdx,%rax,8), %rdx
        movq    %rdx, S_AP(%rbp)

        /* Ap = A*x */
        movq    S_X(%rbp), %rax
        movq    %rax, S_AU(%rbp)
        movq    S_AP(%rbp), %rax
        movq    %rax, S_AV(%rbp)
        APPLY_A

        /* r = b - A*x ; p = r */
        movq    S_B(%rbp), %rsi
        movq    S_AP(%rbp), %rdi
        movq    S_R(%rbp), %r9
        movq    S_P(%rbp), %r10
        movq    S_N(%rbp), %r8
        xorq    %rcx, %rcx
        movq    %r8, %rdx
        andq    $-4, %rdx
        shlq    $3, %rdx
.Linit4:
        cmpq    %rdx, %rcx
        jge     .Linit4e
        vmovupd (%rsi,%rcx), %ymm0
        vmovupd (%rdi,%rcx), %ymm1
        vsubpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%r9,%rcx)
        vmovupd %ymm0, (%r10,%rcx)
        addq    $32, %rcx
        jmp     .Linit4
.Linit4e:
        movq    %r8, %rdx
        shlq    $3, %rdx
.Linit1:
        cmpq    %rdx, %rcx
        jge     .Linit1e
        vmovsd  (%rsi,%rcx), %xmm0
        vsubsd  (%rdi,%rcx), %xmm0, %xmm0
        vmovsd  %xmm0, (%r9,%rcx)
        vmovsd  %xmm0, (%r10,%rcx)
        addq    $8, %rcx
        jmp     .Linit1
.Linit1e:

        /* rr = r.r */
        movq    S_R(%rbp), %rsi
        movq    %rsi, %rdi
        movq    S_N(%rbp), %r8
        DOT
        vmovsd  %xmm0, S_RR(%rbp)

/* ------------------------- main loop ------------------------- */
.Lmain:
        movq    S_ITERS(%rbp), %rax
        testq   %rax, %rax
        jle     .Ldone

        /* Ap = A*p */
        movq    S_P(%rbp), %rax
        movq    %rax, S_AU(%rbp)
        movq    S_AP(%rbp), %rax
        movq    %rax, S_AV(%rbp)
        APPLY_A

        /* pAp = p.Ap */
        movq    S_P(%rbp), %rsi
        movq    S_AP(%rbp), %rdi
        movq    S_N(%rbp), %r8
        DOT

        /* alpha = rr / pAp */
        vmovsd  S_RR(%rbp), %xmm1
        vdivsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, S_ALPHA(%rbp)
        vbroadcastsd %xmm1, %ymm15

        /* x += alpha*p */
        movq    S_X(%rbp), %rsi
        movq    S_P(%rbp), %rdi
        movq    S_N(%rbp), %r8
        AXPY

        /* r += (-alpha)*Ap */
        movq    $0x8000000000000000, %rax
        movq    %rax, %xmm2
        vmovsd  S_ALPHA(%rbp), %xmm1
        vxorpd  %xmm2, %xmm1, %xmm1
        vbroadcastsd %xmm1, %ymm15
        movq    S_R(%rbp), %rsi
        movq    S_AP(%rbp), %rdi
        movq    S_N(%rbp), %r8
        AXPY

        /* rr_new = r.r */
        movq    S_R(%rbp), %rsi
        movq    %rsi, %rdi
        movq    S_N(%rbp), %r8
        DOT
        vmovsd  S_RR(%rbp), %xmm1
        vmovsd  %xmm0, S_RR(%rbp)
        vdivsd  %xmm1, %xmm0, %xmm2             /* beta */
        vbroadcastsd %xmm2, %ymm15

        /* p = r + beta*p */
        movq    S_P(%rbp), %rsi
        movq    S_R(%rbp), %rdi
        movq    S_N(%rbp), %r8
        XPAY

        decq    S_ITERS(%rbp)
        jmp     .Lmain

.Ldone:
        vmovsd  S_RR(%rbp), %xmm0
        vzeroupper
        addq    $168, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   cg, .-cg
        .section .note.GNU-stack,"",@progbits
