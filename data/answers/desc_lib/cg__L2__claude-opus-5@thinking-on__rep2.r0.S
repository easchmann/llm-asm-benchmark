/* call-id: 755482
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * Conjugate gradient for the 7-point Laplacian with zero Dirichlet BC.
 *
 * Stack frame layout (relative to %rbp):
 *   -8   nx
 *   -16  ny
 *   -24  nz
 *   -32  remaining iterations
 *   -40  b
 *   -48  x
 *   -56  r   (= work)
 *   -64  p   (= work + n)
 *   -72  ap  (= work + 2n)
 *   -80  n   = nx*ny*nz
 *   -88  ny*nz
 *   -96  rr        (double)
 *   -104 alpha     (double)
 *   -112 beta      (double)
 *   -128 byte offset of the i-1 neighbour line (0 if absent)
 *   -136 byte offset of the i+1 neighbour line (0 if absent)
 */

    .text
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
    subq    $200, %rsp

    movq    %rdi, -8(%rbp)          /* nx    */
    movq    %rsi, -16(%rbp)         /* ny    */
    movq    %rdx, -24(%rbp)         /* nz    */
    movq    %rcx, -32(%rbp)         /* iters */
    movq    %r8,  -40(%rbp)         /* b     */
    movq    %r9,  -48(%rbp)         /* x     */
    movq    16(%rbp), %r10          /* work  */

    movq    %rsi, %rax
    imulq   %rdx, %rax
    movq    %rax, -88(%rbp)         /* ny*nz */
    imulq   %rdi, %rax
    movq    %rax, -80(%rbp)         /* n     */

    movq    %r10, -56(%rbp)         /* r  = work      */
    leaq    (%r10,%rax,8), %r11
    movq    %r11, -64(%rbp)         /* p  = work + n  */
    leaq    (%r11,%rax,8), %r11
    movq    %r11, -72(%rbp)         /* ap = work + 2n */

/* ---------------- ap = A*x ---------------- */
    movq    -48(%rbp), %r14         /* in  = x  */
    movq    -72(%rbp), %r15         /* out = ap */
    call    .Lstencil

/* ------- r = b - ap ; p = r ; rr = r.r ------- */
    movq    -40(%rbp), %rsi         /* b  */
    movq    -72(%rbp), %rdx         /* ap */
    movq    -56(%rbp), %rdi         /* r  */
    movq    -64(%rbp), %rcx         /* p  */
    movq    -80(%rbp), %rax
    xorq    %r8, %r8
    movq    %rax, %r9
    andq    $-4, %r9
    shlq    $3, %r9                 /* vector part, bytes */
    shlq    $3, %rax                /* total, bytes       */
    vxorpd  %ymm2, %ymm2, %ymm2
.LA1:
    cmpq    %r9, %r8
    jge     .LA2
    vmovupd (%rsi,%r8), %ymm0
    vsubpd  (%rdx,%r8), %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%r8)
    vmovupd %ymm0, (%rcx,%r8)
    vmulpd  %ymm0, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    addq    $32, %r8
    jmp     .LA1
.LA2:
    vextractf128 $1, %ymm2, %xmm1
    vaddpd  %xmm1, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
.LA3:
    cmpq    %rax, %r8
    jge     .LA4
    vmovsd  (%rsi,%r8), %xmm0
    vsubsd  (%rdx,%r8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%r8)
    vmovsd  %xmm0, (%rcx,%r8)
    vmulsd  %xmm0, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2
    addq    $8, %r8
    jmp     .LA3
.LA4:
    vmovsd  %xmm2, -96(%rbp)        /* rr */

/* ---------------- main loop ---------------- */
.Lmain:
    cmpq    $0, -32(%rbp)
    jle     .Ldone

    /* ap = A*p */
    movq    -64(%rbp), %r14
    movq    -72(%rbp), %r15
    call    .Lstencil

    /* pap = p . ap */
    movq    -64(%rbp), %rsi
    movq    -72(%rbp), %rdx
    movq    -80(%rbp), %rax
    xorq    %r8, %r8
    movq    %rax, %r9
    andq    $-4, %r9
    shlq    $3, %r9
    shlq    $3, %rax
    vxorpd  %ymm2, %ymm2, %ymm2
.LD1:
    cmpq    %r9, %r8
    jge     .LD2
    vmovupd (%rsi,%r8), %ymm0
    vmulpd  (%rdx,%r8), %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2
    addq    $32, %r8
    jmp     .LD1
.LD2:
    vextractf128 $1, %ymm2, %xmm1
    vaddpd  %xmm1, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
.LD3:
    cmpq    %rax, %r8
    jge     .LD4
    vmovsd  (%rsi,%r8), %xmm0
    vmulsd  (%rdx,%r8), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2
    addq    $8, %r8
    jmp     .LD3
.LD4:
    /* alpha = rr / pap */
    vmovsd  -96(%rbp), %xmm0
    vdivsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, -104(%rbp)
    vbroadcastsd -104(%rbp), %ymm3

    /* x += alpha*p ; r -= alpha*ap ; rrnew = r.r */
    movq    -48(%rbp), %rdi         /* x  */
    movq    -64(%rbp), %rsi         /* p  */
    movq    -56(%rbp), %rcx         /* r  */
    movq    -72(%rbp), %rdx         /* ap */
    movq    -80(%rbp), %rax
    xorq    %r8, %r8
    movq    %rax, %r9
    andq    $-4, %r9
    shlq    $3, %r9
    shlq    $3, %rax
    vxorpd  %ymm2, %ymm2, %ymm2
.LB1:
    cmpq    %r9, %r8
    jge     .LB2
    vmovupd (%rsi,%r8), %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vaddpd  (%rdi,%r8), %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%r8)
    vmovupd (%rdx,%r8), %ymm1
    vmulpd  %ymm3, %ymm1, %ymm1
    vmovupd (%rcx,%r8), %ymm0
    vsubpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%r8)
    vmulpd  %ymm0, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2
    addq    $32, %r8
    jmp     .LB1
.LB2:
    vextractf128 $1, %ymm2, %xmm1
    vaddpd  %xmm1, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
.LB3:
    cmpq    %rax, %r8
    jge     .LB4
    vmovsd  (%rsi,%r8), %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    vaddsd  (%rdi,%r8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%r8)
    vmovsd  (%rdx,%r8), %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1
    vmovsd  (%rcx,%r8), %xmm0
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%r8)
    vmulsd  %xmm0, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2
    addq    $8, %r8
    jmp     .LB3
.LB4:
    /* beta = rrnew / rr ; rr = rrnew */
    vmovsd  -96(%rbp), %xmm1
    vmovsd  %xmm2, -96(%rbp)
    vdivsd  %xmm1, %xmm2, %xmm0
    vmovsd  %xmm0, -112(%rbp)
    vbroadcastsd -112(%rbp), %ymm3

    /* p = r + beta*p */
    movq    -56(%rbp), %rsi         /* r */
    movq    -64(%rbp), %rdi         /* p */
    movq    -80(%rbp), %rax
    xorq    %r8, %r8
    movq    %rax, %r9
    andq    $-4, %r9
    shlq    $3, %r9
    shlq    $3, %rax
.LC1:
    cmpq    %r9, %r8
    jge     .LC2
    vmovupd (%rdi,%r8), %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vaddpd  (%rsi,%r8), %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%r8)
    addq    $32, %r8
    jmp     .LC1
.LC2:
    cmpq    %rax, %r8
    jge     .LC3
    vmovsd  (%rdi,%r8), %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    vaddsd  (%rsi,%r8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%r8)
    addq    $8, %r8
    jmp     .LC2
.LC3:
    decq    -32(%rbp)
    jmp     .Lmain

.Ldone:
    vmovsd  -96(%rbp), %xmm0
    addq    $200, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    vzeroupper
    ret

/* ------------------------------------------------------------------
 * Local helper: out = A * in
 *   %r14 = in, %r15 = out   (both clobbered)
 * Clobbers all GPRs except %rbp/%rsp, and ymm0-ymm8.
 * ------------------------------------------------------------------ */
.Lstencil:
    vbroadcastsd .LC6(%rip), %ymm8      /* 6.0 */
    movq    -88(%rbp), %rax
    shlq    $3, %rax
    movq    %rax, %r8                   /* ny*nz*8  (i stride)  */
    movq    -24(%rbp), %r11             /* nz                    */
    movq    %r11, %r9
    shlq    $3, %r9                     /* nz*8     (j stride)  */
    movq    %r14, %rax                  /* centre line pointer  */
    movq    %r15, %rdi                  /* output line pointer  */
    xorq    %r12, %r12                  /* i = 0 */
.Lsi:
    cmpq    -8(%rbp), %r12
    jge     .Lsdone
    /* masks / offsets for the i-direction neighbours */
    testq   %r12, %r12
    jz      .Lxmz
    vpcmpeqd %ymm4, %ymm4, %ymm4
    movq    %r8, %r14
    negq    %r14
    movq    %r14, -128(%rbp)
    jmp     .Lxmd
.Lxmz:
    vxorpd  %ymm4, %ymm4, %ymm4
    movq    $0, -128(%rbp)
.Lxmd:
    leaq    1(%r12), %r14
    cmpq    -8(%rbp), %r14
    jge     .Lxpz
    vpcmpeqd %ymm5, %ymm5, %ymm5
    movq    %r8, -136(%rbp)
    jmp     .Lxpd
.Lxpz:
    vxorpd  %ymm5, %ymm5, %ymm5
    movq    $0, -136(%rbp)
.Lxpd:
    xorq    %r13, %r13                  /* j = 0 */
.Lsj:
    cmpq    -16(%rbp), %r13
    jge     .Lsjend
    /* masks / pointers for the j-direction neighbours */
    testq   %r13, %r13
    jz      .Lymz
    vpcmpeqd %ymm6, %ymm6, %ymm6
    movq    %rax, %rcx
    subq    %r9, %rcx
    jmp     .Lymd
.Lymz:
    vxorpd  %ymm6, %ymm6, %ymm6
    movq    %rax, %rcx
.Lymd:
    leaq    1(%r13), %r14
    cmpq    -16(%rbp), %r14
    jge     .Lypz
    vpcmpeqd %ymm7, %ymm7, %ymm7
    leaq    (%rax,%r9), %rdx
    jmp     .Lypd
.Lypz:
    vxorpd  %ymm7, %ymm7, %ymm7
    movq    %rax, %rdx
.Lypd:
    movq    -128(%rbp), %r14
    leaq    (%rax,%r14), %rsi           /* i-1 line */
    movq    -136(%rbp), %r14
    leaq    (%rax,%r14), %rbx           /* i+1 line */

    /* ---- pass 1: out = 6*c - xm - xp - ym - yp ---- */
    movq    %r11, %r14
    andq    $-4, %r14
    shlq    $3, %r14
    xorq    %r15, %r15
.Lp1v:
    cmpq    %r14, %r15
    jge     .Lp1t
    vmovupd (%rax,%r15), %ymm0
    vmulpd  %ymm8, %ymm0, %ymm0
    vmovupd (%rsi,%r15), %ymm1
    vandpd  %ymm4, %ymm1, %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
    vmovupd (%rbx,%r15), %ymm1
    vandpd  %ymm5, %ymm1, %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
    vmovupd (%rcx,%r15), %ymm1
    vandpd  %ymm6, %ymm1, %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
    vmovupd (%rdx,%r15), %ymm1
    vandpd  %ymm7, %ymm1, %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%r15)
    addq    $32, %r15
    jmp     .Lp1v
.Lp1t:
    movq    %r11, %r14
    shlq    $3, %r14
.Lp1s:
    cmpq    %r14, %r15
    jge     .Lp2
    vmovsd  (%rax,%r15), %xmm0
    vmulsd  %xmm8, %xmm0, %xmm0
    vmovsd  (%rsi,%r15), %xmm1
    vandpd  %xmm4, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%rbx,%r15), %xmm1
    vandpd  %xmm5, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%rcx,%r15), %xmm1
    vandpd  %xmm6, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%rdx,%r15), %xmm1
    vandpd  %xmm7, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%r15)
    addq    $8, %r15
    jmp     .Lp1s

    /* ---- pass 2: subtract the k-direction neighbours ---- */
.Lp2:
    cmpq    $1, %r11
    jle     .Lp2d
    /* k = 0 : only c[1] */
    vmovsd  (%rdi), %xmm1
    vmovsd  8(%rax), %xmm0
    vsubsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi)
    /* k = nz-1 : only c[nz-2] */
    movq    %r11, %r14
    decq    %r14
    shlq    $3, %r14
    vmovsd  (%rdi,%r14), %xmm1
    vmovsd  -8(%rax,%r14), %xmm0
    vsubsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi,%r14)
    /* interior k = 1 .. nz-2 */
    movq    %r11, %r15
    subq    $2, %r15
    jle     .Lp2d
    andq    $-4, %r15
    shlq    $3, %r15
    addq    $8, %r15                    /* end offset of vector part */
    movq    $8, %r10
.Lp2v:
    cmpq    %r15, %r10
    jge     .Lp2s
    vmovupd (%rdi,%r10), %ymm2
    vmovupd -8(%rax,%r10), %ymm0
    vsubpd  %ymm0, %ymm2, %ymm2
    vmovupd 8(%rax,%r10), %ymm0
    vsubpd  %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi,%r10)
    addq    $32, %r10
    jmp     .Lp2v
.Lp2s:
    movq    %r11, %r15
    decq    %r15
    shlq    $3, %r15
.Lp2s1:
    cmpq    %r15, %r10
    jge     .Lp2d
    vmovsd  (%rdi,%r10), %xmm2
    vmovsd  -8(%rax,%r10), %xmm0
    vsubsd  %xmm0, %xmm2, %xmm2
    vmovsd  8(%rax,%r10), %xmm0
    vsubsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdi,%r10)
    addq    $8, %r10
    jmp     .Lp2s1

.Lp2d:
    addq    %r9, %rax
    addq    %r9, %rdi
    incq    %r13
    jmp     .Lsj
.Lsjend:
    incq    %r12
    jmp     .Lsi
.Lsdone:
    ret

    .size   cg, .-cg

    .section .rodata
    .p2align 3
.LC6:
    .double 6.0
