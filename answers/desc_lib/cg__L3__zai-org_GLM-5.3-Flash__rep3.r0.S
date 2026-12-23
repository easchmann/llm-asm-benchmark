/*
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * Unpreconditioned conjugate gradient for the 3D 7-point Laplacian
 * on an nx x ny x nz grid.  work is split into three n-element arrays
 * (n = nx*ny*nz):  r = work[0..n), p = work[n..2n), Ap = work[2n..3n).
 *
 * x, r, p, Ap pointers are walked continuously through memory; the
 * stencil is vectorized 4 doubles at a time along the k direction with
 * masked loads (VPMASKMOVQ) at the k==0 / k==nz-1 chunk edges.
 */
    .text
    .globl cg
    .type  cg,@function

/* -------------------------------------------------------------------
 * STENCIL macro: dst (rsi) = laplacian of src (rdi).
 * Clobbers: rax, rcx, rdx, r8, r9, r11, ymm0-ymm3, ymm6, ymm8, ymm9.
 * Requires: r10 = work base, r12 = n, r13 = nz, r14 = nx*ny,
 *           rbx/rbp/r12-r15 preserved.  Stack frame holds grid meta data.
 * ------------------------------------------------------------------- */
.macro STENCIL
    vbroadcastsd .LC6(%rip), %ymm6          /* 6.0 broadcast            */
    vmovapd      .LCll(%rip), %ymm8         /* {0,-1,-1,-1} lower mask  */
    vmovapd      .LCul(%rip), %ymm9         /* {-1,-1,-1,0} upper mask  */
    mov          %r13, %r11                 /* r11 = -8*nz  (bytes)     */
    shl          $3, %r11
    neg          %r11
    mov          %r14, %rdx                 /* rdx = -8*nx*ny (bytes)   */
    shl          $3, %rdx
    neg          %rdx
    xor          %r9d, %r9d                 /* i = 0                    */
1:
    xor          %r8d, %r8d                 /* j = 0                    */
2:
    mov          24(%rsp), %rcx             /* chunks = nz >> 2         */
    test         %rcx, %rcx
    je           9f                         /* no full chunks           */
3:  /* ---- one 4-wide chunk, k = rcx*4 .. rcx*4+3 ---- */
    vmovups      (%rdi), %ymm0              /* u                        */
    vmulpd       %ymm6, %ymm0, %ymm2        /* 6u                       */
    test         %rcx, %rcx
    je           4f                         /* first chunk: mask lane 0 */
    vmovups      -8(%rdi), %ymm1            /* u[k-1]                   */
    jmp          5f
4:
    vpmaskmovq   (%rdi), %ymm8, %ymm1       /* masked u[k-1]            */
5:
    vsubpd       %ymm1, %ymm2, %ymm2
    cmp          32(%rsp), %rcx             /* last chunk && nz%4==0 ?  */
    jne          6f
    vpmaskmovq   8(%rdi), %ymm9, %ymm1      /* masked u[k+1]            */
    jmp          7f
6:
    vmovups      8(%rdi), %ymm1             /* u[k+1]                   */
7:
    vsubpd       %ymm1, %ymm2, %ymm2
    test         %r8, %r8                   /* j > 0 ?                  */
    je           8f
    lea          (%rdi,%r11), %rax
    vmovups      (%rax), %ymm1
    vsubpd       %ymm1, %ymm2, %ymm2
8:
    cmp          16(%rsp), %r8              /* j < ny-1 ?               */
    je           10f
    lea          (%rdi,%r13,8), %rax
    vmovups      (%rax), %ymm1
    vsubpd       %ymm1, %ymm2, %ymm2
10:
    test         %r9, %r9                   /* i > 0 ?                  */
    je           11f
    lea          (%rdi,%rdx), %rax
    vmovups      (%rax), %ymm1
    vsubpd       %ymm1, %ymm2, %ymm2
11:
    cmp          48(%rsp), %r9              /* i < nx-1 ?               */
    je           12f
    lea          (%rdi,%r14,8), %rax
    vmovups      (%rax), %ymm1
    vsubpd       %ymm1, %ymm2, %ymm2
12:
    vmovups      %ymm2, (%rsi)
    add          $32, %rdi
    add          $32, %rsi
    inc          %rcx
    cmp          24(%rsp), %rcx
    jb           3b
9:
    /* ---- scalar tail, k = 4*(nz>>2) .. nz-1 ---- */
    mov          %r13, %rcx
    and          $3, %rcx
    je           17f
13:
    vmovsd       (%rdi), %xmm0              /* u                        */
    vmulsd       %xmm6, %xmm0, %xmm0        /* 6u                       */
    cmp          40(%rsp), %rcx             /* k == 0 ?                 */
    je           14f
    vmovsd       -8(%rdi), %xmm1
    vsubsd       %xmm1, %xmm0, %xmm0
14:
    cmp          $1, %rcx                   /* k == nz-1 ?              */
    je           15f
    vmovsd       8(%rdi), %xmm1
    vsubsd       %xmm1, %xmm0, %xmm0
15:
    test         %r8, %r8                   /* j > 0 ?                  */
    je           16f
    lea          (%rdi,%r11), %rax
    vmovsd       (%rax), %xmm1
    vsubsd       %xmm1, %xmm0, %xmm0
16:
    cmp          16(%rsp), %r8              /* j < ny-1 ?               */
    je           18f
    lea          (%rdi,%r13,8), %rax
    vmovsd       (%rax), %xmm1
    vsubsd       %xmm1, %xmm0, %xmm0
18:
    test         %r9, %r9                   /* i > 0 ?                  */
    je           19f
    lea          (%rdi,%rdx), %rax
    vmovsd       (%rax), %xmm1
    vsubsd       %xmm1, %xmm0, %xmm0
19:
    cmp          48(%rsp), %r9              /* i < nx-1 ?               */
    je           20f
    lea          (%rdi,%r14,8), %rax
    vmovsd       (%rax), %xmm1
    vsubsd       %xmm1, %xmm0, %xmm0
20:
    vmovsd       %xmm0, (%rsi)
    add          $8, %rdi
    add          $8, %rsi
    dec          %rcx
    jne          13b
17:
    inc          %r8
    cmp          8(%rsp), %r8               /* j < ny ?                 */
    jb           2b
    inc          %r9
    cmp          0(%rsp), %r9               /* i < nx ?                 */
    jb           1b
.endm

/* DOT1: xmm0 = sum of squares of array at rdi.  Clobbers rcx, rdi, ymm0/1. */
.macro DOT1
    vxorpd       %ymm0, %ymm0, %ymm0
    mov          %r12, %rcx
    shr          $2, %rcx
    je           2f
1:
    vmovupd      (%rdi), %ymm1
    vmulpd       %ymm1, %ymm1, %ymm1
    vaddpd       %ymm1, %ymm0, %ymm0
    add          $32, %rdi
    dec          %rcx
    jne          1b
2:
    mov          %r12, %rcx
    and          $3, %rcx
    je           4f
3:
    vmovsd       (%rdi), %xmm1
    vmulsd       %xmm1, %xmm1, %xmm1
    vaddsd       %xmm1, %xmm0, %xmm0
    add          $8, %rdi
    dec          %rcx
    jne          3b
4:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd       %xmm1, %xmm0, %xmm0
    vunpckhpd    %xmm0, %xmm0, %xmm1
    vaddsd       %xmm1, %xmm0, %xmm0
.endm

/* DOT2: xmm0 = sum of a[i]*b[i], a at rdi, b at rsi.  Clobbers rcx/rdi/rsi/ymm0/1. */
.macro DOT2
    vxorpd       %ymm0, %ymm0, %ymm0
    mov          %r12, %rcx
    shr          $2, %rcx
    je           2f
1:
    vmovupd      (%rdi), %ymm1
    vmulpd       (%rsi), %ymm1, %ymm1
    vaddpd       %ymm1, %ymm0, %ymm0
    add          $32, %rdi
    add          $32, %rsi
    dec          %rcx
    jne          1b
2:
    mov          %r12, %rcx
    and          $3, %rcx
    je           4f
3:
    vmovsd       (%rdi), %xmm1
    vmulsd       (%rsi), %xmm1, %xmm1
    vaddsd       %xmm1, %xmm0, %xmm0
    add          $8, %rdi
    add          $8, %rsi
    dec          %rcx
    jne          3b
4:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd       %xmm1, %xmm0, %xmm0
    vunpckhpd    %xmm0, %xmm0, %xmm1
    vaddsd       %xmm1, %xmm0, %xmm0
.endm

    .p2align 4
cg:
    push         %rbx
    push         %rbp
    push         %r12
    push         %r13
    push         %r14
    push         %r15
    sub          $56, %rsp                  /* keeps rsp 16-byte aligned */

    /* -------- save scalars and compute sizes -------- */
    mov          %rcx, %r15                 /* r15 = iterations left     */
    mov          %rdi, %rax
    imul         %rsi, %rax
    mov          %rax, %r14                 /* r14 = nx*ny               */
    imul         %rdx, %rax
    mov          %rax, %r12                 /* r12 = n                   */
    mov          %rdx, %r13                 /* r13 = nz                  */

    /* stack slots: 0:nx  8:ny  16:ny-1  24:chunks  32:T  40:tail-first  48:nx-1 */
    mov          %rdi, 0(%rsp)              /* nx                        */
    mov          %rsi, 8(%rsp)              /* ny                        */
    lea          -1(%rsi), %rax
    mov          %rax, 16(%rsp)             /* ny-1                      */
    mov          %rdx, %rax
    shr          $2, %rax
    mov          %rax, 24(%rsp)             /* chunks = nz>>2            */
    test         $3, %rdx                   /* nz%4 == 0 ?               */
    je           .Ltm1
    mov          %rax, 32(%rsp)             /* T = chunks (never hit)    */
    jmp          .Ltdone
.Ltm1:
    lea          -1(%rax), %rax
    mov          %rax, 32(%rsp)             /* T = chunks-1 (masked top) */
.Ltdone:
    mov          %rdx, %rax
    and          $3, %rax                   /* tail count = nz & 3       */
    cmpq         $0, 24(%rsp)
    jne          .Ltf_zero
    mov          %rax, 40(%rsp)             /* k==0 handled by tail      */
    jmp          .Ltfdone
.Ltf_zero:
    movq         $0, 40(%rsp)               /* k==0 handled by chunks    */
.Ltfdone:
    lea          -1(%rdi), %rax
    mov          %rax, 48(%rsp)             /* nx-1                      */

    mov          %r9, %rbx                  /* rbx = x base              */
    mov          %r8, %rbp                  /* rbp = b base              */
    mov          112(%rsp), %r10            /* r10 = work base           */

    /* -------- r = b - A x   (first compute A x into work[0..n)) -------- */
    mov          %rbx, %rdi                 /* src = x                   */
    mov          %r10, %rsi                 /* dst = work                */
    STENCIL

    mov          %rbp, %rdi                 /* b                         */
    mov          %r10, %rsi                 /* tmp = A x                 */
    mov          %r12, %rcx
    shr          $2, %rcx
    je           .Lsb1
.Lsb0:
    vmovupd      (%rdi), %ymm0
    vsubpd       (%rsi), %ymm0, %ymm0       /* b - A x                   */
    vmovupd      %ymm0, (%rsi)
    add          $32, %rdi
    add          $32, %rsi
    dec          %rcx
    jne          .Lsb0
.Lsb1:
    mov          %r12, %rcx
    and          $3, %rcx
    je           .Lsb2
.Lsb1b:
    vmovsd       (%rdi), %xmm0
    vsubsd       (%rsi), %xmm0, %xmm0
    vmovsd       %xmm0, (%rsi)
    add          $8, %rdi
    add          $8, %rsi
    dec          %rcx
    jne          .Lsb1b
.Lsb2:
    /* -------- p = r (copy r = work[0..n) to p = work[n..2n)) -------- */
    lea          (%r10,%r12,8), %rdi
    mov          %r10, %rsi
    mov          %r12, %rcx
    rep movsq

    /* -------- rr = r.r ; handle iters == 0 -------- */
    mov          %r10, %rdi
    DOT1
    vmovapd      %xmm0, %xmm5               /* xmm5 = current rr         */
    test         %r15, %r15
    je           .Lfin                      /* return initial rr         */

    /* ================= CG iteration loop ================= */
.Lloop:
    /* converged exactly?  avoid 0/0 */
    vxorpd       %xmm0, %xmm0, %xmm0
    vucomisd     %xmm0, %xmm5
    je           .Lfin                      /* final residual is 0       */

    /* Ap = A p */
    lea          (%r10,%r12,8), %rdi        /* src = p                   */
    lea          (%r10,%r12,8), %rax
    lea          (%rax,%r12,8), %rsi        /* dst = Ap                  */
    STENCIL

    /* pAp = p . Ap ; guard against breakdown */
    lea          (%r10,%r12,8), %rdi
    lea          (%r10,%r12,8), %rax
    lea          (%rax,%r12,8), %rsi
    DOT2
    vxorpd       %xmm1, %xmm1, %xmm1
    vucomisd     %xmm1, %xmm0
    je           .Learly                    /* pAp == 0: stop            */

    /* alpha = rr / pAp */
    vdivsd       %xmm0, %xmm5, %xmm0
    vbroadcastsd %xmm0, %ymm0               /* ymm0 = alpha              */

    /* x += alpha*p ;  r -= alpha*Ap  (fused sweep) */
    mov          %rbx, %rdi                 /* x                         */
    lea          (%r10,%r12,8), %rsi        /* p                         */
    mov          %r10, %r8                  /* r                         */
    lea          (%r10,%r12,8), %rax
    lea          (%rax,%r12,8), %r11        /* Ap                        */
    mov          %r12, %rcx
    shr          $2, %rcx
    je           .Lax_s0
.Lax_v:
    vmovupd      (%rsi), %ymm1
    vmulpd       %ymm0, %ymm1, %ymm1        /* alpha*p                   */
    vmovupd      (%rdi), %ymm2
    vaddpd       %ymm1, %ymm2, %ymm2        /* x + alpha*p               */
    vmovupd      %ymm2, (%rdi)
    vmovupd      (%r11), %ymm3
    vmulpd       %ymm0, %ymm3, %ymm3        /* alpha*Ap                  */
    vmovupd      (%r8), %ymm2
    vsubpd       %ymm3, %ymm2, %ymm2        /* r - alpha*Ap              */
    vmovupd      %ymm2, (%r8)
    add          $32, %rdi
    add          $32, %rsi
    add          $32, %r8
    add          $32, %r11
    dec          %rcx
    jne          .Lax_v
.Lax_s0:
    mov          %r12, %rcx
    and          $3, %rcx
    je           .Lax_end
.Lax_s:
    vmovsd       (%rsi), %xmm1
    vmulsd       %xmm0, %xmm1, %xmm1
    vmovsd       (%rdi), %xmm2
    vaddsd       %xmm1, %xmm2, %xmm2
    vmovsd       %xmm2, (%rdi)
    vmovsd       (%r11), %xmm3
    vmulsd       %xmm0, %xmm3, %xmm3
    vmovsd       (%r8), %xmm2
    vsubsd       %xmm3, %xmm2, %xmm2
    vmovsd       %xmm2, (%r8)
    add          $8, %rdi
    add          $8, %rsi
    add          $8, %r8
    add          $8, %r11
    dec          %rcx
    jne          .Lax_s
.Lax_end:

    /* rrNew = r . r */
    mov          %r10, %rdi
    DOT1

    /* last iteration?  (result = rrNew, p update unnecessary) */
    dec          %r15
    je           .Lfin

    /* beta = rrNew / rr ;  rr = rrNew */
    vdivsd       %xmm5, %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm0               /* ymm0 = beta               */
    vmovapd      %xmm0, %xmm5

    /* p = r + beta*p */
    lea          (%r10,%r12,8), %rdi        /* p (dst)                   */
    mov          %r10, %rsi                 /* r (src)                   */
    mov          %r12, %rcx
    shr          $2, %rcx
    je           .Lpu_s0
.Lpu_v:
    vmovupd      (%rsi), %ymm1
    vmovupd      (%rdi), %ymm2
    vmulpd       %ymm0, %ymm2, %ymm2        /* beta*p                    */
    vaddpd       %ymm1, %ymm2, %ymm2        /* r + beta*p                */
    vmovupd      %ymm2, (%rdi)
    add          $32, %rdi
    add          $32, %rsi
    dec          %rcx
    jne          .Lpu_v
.Lpu_s0:
    mov          %r12, %rcx
    and          $3, %rcx
    je           .Lpu_end
.Lpu_s:
    vmovsd       (%rsi), %xmm1
    vmovsd       (%rdi), %xmm2
    vmulsd       %xmm0, %xmm2, %xmm2
    vaddsd       %xmm1, %xmm2, %xmm2
    vmovsd       %xmm2, (%rdi)
    add          $8, %rdi
    add          $8, %rsi
    dec          %rcx
    jne          .Lpu_s
.Lpu_end:
    jmp          .Lloop

.Learly:
    vmovapd      %xmm5, %xmm0               /* return current rr         */
.Lfin:
    vzeroupper
    add          $56, %rsp
    pop          %r15
    pop          %r14
    pop          %r13
    pop          %r12
    pop          %rbp
    pop          %rbx
    ret
    .size cg, .-cg

/* ---------------- constants ---------------- */
    .section .rodata
    .balign 32
.LC6:
    .double 6.0
    .balign 32
.LCll:                                     /* lower-k mask: lane0 off */
    .double 0.0, -1.0, -1.0, -1.0
    .balign 32
.LCul:                                     /* upper-k mask: lane3 off */
    .double -1.0, -1.0, -1.0, 0.0

    .section .note.GNU-stack,"",@progbits
