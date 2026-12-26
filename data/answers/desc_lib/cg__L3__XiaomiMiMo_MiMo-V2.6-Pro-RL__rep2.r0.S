/*
 *  double cg(long nx, long ny, long nz, long iters,
 *            const double *b, double *x, double *work);
 *
 *  Unpreconditioned CT for the 3D 7-point Laplacian
 *      (A u)(i,j,k) = 6 u(i,j,k) - sum of the six neighbours
 *  (missing neighbours outside the grid are zero).
 *
 *  work layout:  [0, n)     = r
 *                [n, 2n)    = p
 *                [2n, 3n)   = Ap
 *
 *  Registers used throughout:
 *      r14 = n            r15 = iters
 *      r13 = x            rbp = r            r12 = p            rbx = Ap
 *      xmm8 = r.r
 *
 *  Stack frame (after the pushes):
 *      0  -> nx     8 -> ny    16 -> nz   24 -> bi=ny*nz
 *      32 -> n     40 -> iters 48 -> b    56,64 -> scratch
 *      0x80 -> work  (argument, above the saved registers)
 */

        .text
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
        subq    $0x48, %rsp

        movq    %rdi, 0(%rsp)           /* nx  */
        movq    %rsi, 8(%rsp)           /* ny  */
        movq    %rdx, 16(%rsp)          /* nz  */
        movq    %rcx, 40(%rsp)          /* iters */
        movq    %r8,  48(%rsp)          /* b   */
        movq    %r9,  %r13              /* x   */

        movq    %rsi, %rax
        imulq   %rdx, %rax              /* ny*nz  */
        movq    %rax, 24(%rsp)          /* bi     */
        imulq   %rdi, %rax              /* nx*ny*nz */
        movq    %rax, 32(%rsp)          /* n      */
        movq    %rax, %r14              /* n      */

        movq    0x80(%rsp), %rbx        /* work -> Ap */
        leaq    (%rbx,%r14,8), %rbp     /* r        */
        leaq    (%rbp,%r14,8), %r12     /* p        */

        /* ------------------------------------------------------ */
        /*  Ap = A x                                                 */
        /* ------------------------------------------------------ */
        movq    %r13, %r8
        movq    %rbx, %r9
        MATVEC

        /* ------------------------------------------------------ */
        /*  r = b - Ap                                              */
        /* ------------------------------------------------------ */
        movq    48(%rsp), %rdi          /* b */
        xorq    %rax, %rax
1:      leaq    4(%rax), %rcx
        cmpq    %r14, %rcx
        jg      2f
        vmovupd (%rdi,%rax,8), %ymm0
        vsubpd  (%rbx,%rax,8), %ymm0, %ymm0
        vmovupd %ymm0, (%rbp,%rax,8)
        movq    %rcx, %rax
        jmp     1b
2:      cmpq    %r14, %rax
        jge     3f
        vmovsd  (%rdi,%rax,8), %xmm0
        vsubsd  (%rbx,%rax,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%rbp,%rax,8)
        incq    %rax
        jmp     2b
3:
        /* ------------------------------------------------------ */
        /*  p = r                                                   */
        /* ------------------------------------------------------ */
        xorq    %rax, %rax
1:      leaq    4(%rax), %rcx
        cmpq    %r14, %rcx
        jg      2f
        vmovupd (%rbp,%rax,8), %ymm0
        vmovupd %ymm0, (%r12,%rax,8)
        movq    %rcx, %rax
        jmp     1b
2:      cmpq    %r14, %rax
        jge     3f
        vmovsd  (%rbp,%rax,8), %xmm0
        vmovsd  %xmm0, (%r12,%rax,8)
        incq    %rax
        jmp     2b
3:
        /* ------------------------------------------------------ */
        /*  rr = r.r                                                */
        /* ------------------------------------------------------ */
        movq    %rbp, %r8
        movq    %rbp, %r9
        DOT
        vmovsd  %xmm0, %xmm8, %xmm8

        movq    40(%rsp), %r15
.Lloop:
        testq   %r15, %r15
        jle     .Ldone

        /* ---------- Ap = A p ---------- */
        movq    %r12, %r8
        movq    %rbx, %r9
        MATVEC

        /* ---------- pAp = p.Ap ---------- */
        movq    %r12, %r8
        movq    %rbx, %r9
        DOT

        vdivsd  %xmm0, %xmm8, %xmm10            /* alpha = rr / pAp */
        vmovsd  %xmm10, 56(%rsp)

        /* ---------- x += alpha p ---------- */
        vbroadcastsd 56(%rsp), %ymm4
        xorq    %rax, %rax
1:      leaq    4(%rax), %rcx
        cmpq    %r14, %rcx
        jg      2f
        vmovupd (%r12,%rax,8), %ymm0
        vmulpd  %ymm4, %ymm0, %ymm0
        vaddpd  (%r13,%rax,8), %ymm0, %ymm0
        vmovupd %ymm0, (%r13,%rax,8)
        movq    %rcx, %rax
        jmp     1b
2:      cmpq    %r14, %rax
        jge     3f
        vmovsd  (%r12,%rax,8), %xmm0
        vmulsd  %xmm10, %xmm0, %xmm0
        vaddsd  (%r13,%rax,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%r13,%rax,8)
        incq    %rax
        jmp     2b
3:
        /* ---------- r -= alpha Ap ---------- */
        vbroadcastsd 56(%rsp), %ymm4
        xorq    %rax, %rax
1:      leaq    4(%rax), %rcx
        cmpq    %r14, %rcx
        jg      2f
        vmovupd (%rbx,%rax,8), %ymm0
        vmulpd  %ymm4, %ymm0, %ymm0
        vsubpd  %ymm0, (%rbp,%rax,8), %ymm1
        vmovupd %ymm1, (%rbp,%rax,8)
        movq    %rcx, %rax
        jmp     1b
2:      cmpq    %r14, %rax
        jge     3f
        vmovsd  (%rbx,%rax,8), %xmm0
        vmulsd  56(%rsp), %xmm0, %xmm0
        vsubsd  %xmm0, (%rbp,%rax,8), %xmm1
        vmovsd  %xmm1, (%rbp,%rax,8)
        incq    %rax
        jmp     2b
3:
        /* ---------- rr_new = r.r , beta = rr_new / rr ---------- */
        movq    %rbp, %r8
        movq    %rbp, %r9
        DOT
        vdivsd  %xmm8, %xmm0, %xmm11             /* beta */
        vmovsd  %xmm0, %xmm8, %xmm8              /* rr   */
        vmovsd  %xmm11, 56(%rsp)

        /* ---------- p = r + beta p ---------- */
        vbroadcastsd 56(%rsp), %ymm4
        xorq    %rax, %rax
1:      leaq    4(%rax), %rcx
        cmpq    %r14, %rcx
        jg      2f
        vmovupd (%r12,%rax,8), %ymm0
        vmulpd  %ymm4, %ymm0, %ymm0
        vaddpd  (%rbp,%rax,8), %ymm0, %ymm0
        vmovupd %ymm0, (%r12,%rax,8)
        movq    %rcx, %rax
        jmp     1b
2:      cmpq    %r14, %rax
        jge     3f
        vmovsd  (%r12,%rax,8), %xmm0
        vmulsd  %xmm11, %xmm0, %xmm0
        vaddsd  (%rbp,%rax,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%r12,%rax,8)
        incq    %rax
        jmp     2b
3:
        decq    %r15
        jmp     .Lloop

.Ldone:
        vmovsd  %xmm8, %xmm0, %xmm0
        addq    $0x48, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   cg, .-cg


/* ==================================================================
   Small kernels
   ------------------------------------------------------------------
   Side plan of all kernels:
       r8 = source vector u,  r9 = destination w,  rdx = stride (elems)
       r10 = first index, r11 = end index (exclusive)
   ================================================================== */

        /* w[i] -= u[i-sd] + u[i+sd]   for i = r10 .. r11-1           */
        .macro  TWO_SIDE
        leaq    (%r9,%r11,8), %rax              /* w end             */
        leaq    (%r9,%r10,8), %rdi              /* w ptr             */
        movq    %r10, %rcx
        addq    %rdx, %rcx
        leaq    (%r8,%rcx,8), %r11              /* &u[st+sd]         */
        movq    %r10, %rcx
        subq    %rdx, %rcx
        leaq    (%r8,%rcx,8), %r10              /* &u[st-sd]         */
.Ltw1\@: leaq   32(%rdi), %rcx
        cmpq    %rax, %rcx
        jg      .Ltw2\@
        vmovupd (%r10), %ymm0
        vaddpd  (%r11), %ymm0, %ymm0
        vsubpd  %ymm0, (%rdi), %ymm1
        vmovupd %ymm1, (%rdi)
        movq    %rcx, %rdi
        addq    $32, %r10
        addq    $32, %r11
        jmp     .Ltw1\@
.Ltw2\@: cmpq   %rax, %rdi
        jge     .Ltw3\@
        vmovsd  (%rdi), %xmm0
        vsubsd  (%r10), %xmm0, %xmm0
        vsubsd  (%r11), %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rdi
        addq    $8, %r10
        addq    $8, %r11
        jmp     .Ltw2\@
.Ltw3\@:
        .endm

        /* w[i] -= u[i+sd]   for i = r10 .. r11-1                     */
        .macro  SIDE_UP
        leaq    (%r9,%r11,8), %rax
        leaq    (%r9,%r10,8), %rdi
        movq    %r10, %rcx
        addq    %rdx, %rcx
        leaq    (%r8,%rcx,8), %r10
.Lsu1\@: leaq   32(%rdi), %rcx
        cmpq    %rax, %rcx
        jg      .Lsu2\@
        vmovupd (%r10), %ymm0
        vsubpd  %ymm0, (%rdi), %ymm1
        vmovupd %ymm1, (%rdi)
        movq    %rcx, %rdi
        addq    $32, %r10
        jmp     .Lsu1\@
.Lsu2\@: cmpq   %rax, %rdi
        jge     .Lsu3\@
        vmovsd  (%rdi), %xmm0
        vsubsd  (%r10), %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rdi
        addq    $8, %r10
        jmp     .Lsu2\@
.Lsu3\@:
        .endm

        /* w[i] -= u[i-sd]   for i = r10 .. r11-1                     */
        .macro  SIDE_DOWN
        leaq    (%r9,%r11,8), %rax
        leaq    (%r9,%r10,8), %rdi
        movq    %r10, %rcx
        subq    %rdx, %rcx
        leaq    (%r8,%rcx,8), %r10
.Lsd1\@: leaq   32(%rdi), %rcx
        cmpq    %rax, %rcx
        jg      .Lsd2\@
        vmovupd (%r10), %ymm0
        vsubpd  %ymm0, (%rdi), %ymm1
        vmovupd %ymm1, (%rdi)
        movq    %rcx, %rdi
        addq    $32, %r10
        jmp     .Lsd1\@
.Lsd2\@: cmpq   %rax, %rdi
        jge     .Lsd3\@
        vmovsd  (%rdi), %xmm0
        vsubsd  (%r10), %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rdi
        addq    $8, %r10
        jmp     .Lsd2\@
.Lsd3\@:
        .endm

        /* ---------------------------------------------------------- */
        /*  w = A u    (7 point Laplacian)                             */
        /*  r8 = u, r9 = w                                             */
        /* ---------------------------------------------------------- */
        .macro  MATVEC
        /* ---- w = 6u ---- */
        movq    32(%rsp), %rdi                  /* n                */
        xorq    %rax, %rax
        vbroadcastsd .LC6(%rip), %ymm7
.Lmv1\@: leaq   4(%rax), %rcx
        cmpq    %rdi, %rcx
        jg      .Lmv2\@
        vmovupd (%r8,%rax,8), %ymm0
        vmulpd  %ymm7, %ymm0, %ymm0
        vmovupd %ymm0, (%r9,%rax,8)
        movq    %rcx, %rax
        jmp     .Lmv1\@
.Lmv2\@: cmpq   %rdi, %rax
        jge     .Lmv3\@
        vmovsd  (%r8,%rax,8), %xmm0
        vmulsd  .LC6(%rip), %xmm0, %xmm0
        vmovsd  %xmm0, (%r9,%rax,8)
        incq    %rax
        jmp     .Lmv2\@
.Lmv3\@:

        /* ---- k direction, stride 1, one row of length nz per line ---- */
        movq    16(%rsp), %rax                  /* nz               */
        cmpq    $2, %rax
        jl      .Lmv6\@
        movq    $1, %rdx                        /* sd = 1           */
        xorq    %rsi, %rsi                      /* base = 0         */
.Lmv4\@: movq   32(%rsp), %rax
        cmpq    %rax, %rsi
        jge     .Lmv6\@
        movq    16(%rsp), %rax                  /* nz               */
        /* k = 0 boundary */
        leaq    1(%rsi), %rcx
        vmovsd  (%r9,%rsi,8), %xmm0
        vsubsd  (%r8,%rcx,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%r9,%rsi,8)
        /* k = nz-1 boundary */
        leaq    -1(%rsi,%rax), %rcx
        vmovsd  (%r9,%rcx,8), %xmm0
        vsubsd  -8(%r8,%rcx,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%r9,%rcx,8)
        /* interior of the row */
        movq    %rsi, %r10
        incq    %r10
        leaq    -1(%rsi,%rax), %r11
        TWO_SIDE
        addq    16(%rsp), %rsi
        jmp     .Lmv4\@
.Lmv6\@:

        /* ---- j direction, stride nz, one block of length bi per i ---- */
        movq    8(%rsp), %rax                   /* ny               */
        cmpq    $2, %rax
        jl      .Lmv9\@
        movq    16(%rsp), %rdx                  /* sd = nz          */
        xorq    %rsi, %rsi                      /* base             */
.Lmv7\@: movq   32(%rsp), %rax
        cmpq    %rax, %rsi
        jge     .Lmv9\@
        /* j = 0 plane */
        movq    %rsi, %r10
        movq    %rsi, %r11
        addq    %rdx, %r11
        SIDE_UP
        /* j = ny-1 plane */
        movq    8(%rsp), %rax
        decq    %rax
        imulq   %rdx, %rax                      /* (ny-1)*nz        */
        leaq    (%rsi,%rax), %r10
        movq    24(%rsp), %rcx
        addq    %rsi, %rcx
        movq    %rcx, %r11                      /* base + bi        */
        SIDE_DOWN
        /* interior planes */
        movq    8(%rsp), %rax
        decq    %rax
        imulq   %rdx, %rax
        leaq    (%rsi,%rax), %r11               /* base+(ny-1)*nz   */
        leaq    (%rsi,%rdx), %r10               /* base+nz          */
        TWO_SIDE
        addq    24(%rsp), %rsi
        jmp     .Lmv7\@
.Lmv9\@:

        /* ---- i direction, stride bi ---- */
        movq    0(%rsp), %rax                   /* nx               */
        cmpq    $2, %rax
        jl      .Lmv12\@
        movq    24(%rsp), %rdx                  /* sd = bi          */
        /* i = 0 plane */
        xorq    %r10, %r10
        movq    %rdx, %r11
        SIDE_UP
        /* i = nx-1 plane */
        movq    32(%rsp), %rax
        subq    %rdx, %rax
        movq    %rax, %r10
        movq    32(%rsp), %rax
        movq    %rax, %r11
        SIDE_DOWN
        /* interior planes */
        movq    %rdx, %r10
        movq    32(%rsp), %rax
        subq    %rdx, %rax
        movq    %rax, %r11
        TWO_SIDE
.Lmv12\@:
        .endm

        /* ---------------------------------------------------------- */
        /*  xmm0 = dot(r8, r9) over r14 elements                       */
        /* ---------------------------------------------------------- */
        .macro  DOT
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        xorq    %rax, %rax
.Ldt1\@: leaq   8(%rax), %rcx
        cmpq    %r14, %rcx
        jg      .Ldt2\@
        vmovupd (%r8,%rax,8), %ymm2
        vmovupd (%r9,%rax,8), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd 32(%r8,%rax,8), %ymm2
        vmovupd 32(%r9,%rax,8), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1
        movq    %rcx, %rax
        jmp     .Ldt1\@
.Ldt2\@: leaq   4(%rax), %rcx
        cmpq    %r14, %rcx
        jg      .Ldt3\@
        vmovupd (%r8,%rax,8), %ymm2
        vmovupd (%r9,%rax,8), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        movq    %rcx, %rax
        jmp     .Ldt2\@
.Ldt3\@: cmpq   %r14, %rax
        jge     .Ldt4\@
        vmovsd  (%r8,%rax,8), %xmm2
        vmulsd  (%r9,%rax,8), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        incq    %rax
        jmp     .Ldt3\@
.Ldt4\@: vaddpd  %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        .endm

        .section .rodata
        .align 32
.LC6:
        .double 6.0
