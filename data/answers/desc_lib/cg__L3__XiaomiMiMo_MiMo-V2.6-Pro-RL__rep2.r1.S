/*
 *  double cg(long nx, long ny, long nz, long iters,
 *            const double *b, double *x, double *work);
 *
 *  Unpreconditioned conjugate gradient for  A x = b,  where A is the
 *  3D 7-point Laplacian
 *
 *      (A u)(i,j,k) = 6 u(i,j,k) - sum of its six neighbours
 *
 *  (neighbours outside the grid count as zero).
 *  Point (i,j,k) lives at index (i*ny + j)*nz + k  in b and x;
 *  n = nx*ny*nz.
 *
 *  work is used as:
 *      work[0   .. n  ) = r
 *      work[n   .. 2n ) = p
 *      work[2n  .. 3n ) = Ap
 *
 *  The final value of r.r is returned in xmm0.
 *
 *  Kept in registers for the whole function:
 *      r14 = n                    r15 = iters (remaining)
 *      r13 = x                    rbp = r     r12 = p     rbx = Ap
 *      xmm8 = r.r
 *
 *  Stack frame of cg (after the six pushes and subq $0x48,%rsp):
 *      0 -> nx   8 -> ny  16 -> nz  24 -> bi = ny*nz  32 -> n
 *      40 -> iters   48 -> b   56, 64 -> scratch (alpha / beta / kernel)
 *      0x80 -> work  (7th argument)
 */

/* ==================================================================
 *  Kernels
 *  ------------------------------------------------------------------
 *  Clobbered: %rax %rcx %rsi %rdi %r10 %r11 and every xmm/ymm register,
 *  plus the scratch slots 56(%rsp) and 64(%rsp).
 *  Preserved: %r8 = source u, %r9 = destination w, %rdx = stride in
 *  elements, %r14 = n, and the callee saved registers.
 *  Range kernels take r10 = first index, r11 = one past the last index.
 * ================================================================== */

        /* w[i] -= u[i-stride] + u[i+stride] ,  i = r10 .. r11-1 */
        .macro  TWO_SIDED
        leaq    (%r9,%r11,8), %rax
        leaq    (%r9,%r10,8), %rsi
        leaq    (%r8,%r10,8), %rdi
        movq    %rdx, %r10
        negq    %r10
        leaq    -32(%rax), %r11
1:      cmpq    %r11, %rsi
        ja      2f
        vmovupd (%rdi,%rdx,8), %ymm0
        vmovupd (%rdi,%r10,8), %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd (%rsi), %ymm1
        vsubpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%rsi)
        addq    $32, %rsi
        addq    $32, %rdi
        jmp     1b
2:      cmpq    %rax, %rsi
        jae     3f
        vmovsd  (%rdi,%rdx,8), %xmm0
        vmovsd  (%rdi,%r10,8), %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  (%rsi), %xmm1
        vsubsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%rsi)
        addq    $8, %rsi
        addq    $8, %rdi
        jmp     2b
3:
        .endm

        /* w[i] -= u[i+stride] ,  i = r10 .. r11-1 */
        .macro  SIDE_UP
        leaq    (%r9,%r11,8), %rax
        leaq    (%r9,%r10,8), %rsi
        leaq    (%r8,%r10,8), %rdi
        leaq    -32(%rax), %r11
1:      cmpq    %r11, %rsi
        ja      2f
        vmovupd (%rdi,%rdx,8), %ymm0
        vmovupd (%rsi), %ymm1
        vsubpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%rsi)
        addq    $32, %rsi
        addq    $32, %rdi
        jmp     1b
2:      cmpq    %rax, %rsi
        jae     3f
        vmovsd  (%rdi,%rdx,8), %xmm0
        vmovsd  (%rsi), %xmm1
        vsubsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%rsi)
        addq    $8, %rsi
        addq    $8, %rdi
        jmp     2b
3:
        .endm

        /* w[i] -= u[i-stride] ,  i = r10 .. r11-1 */
        .macro  SIDE_DOWN
        leaq    (%r9,%r11,8), %rax
        leaq    (%r9,%r10,8), %rsi
        leaq    (%r8,%r10,8), %rdi
        movq    %rdx, %r10
        negq    %r10
        leaq    -32(%rax), %r11
1:      cmpq    %r11, %rsi
        ja      2f
        vmovupd (%rdi,%r10,8), %ymm0
        vmovupd (%rsi), %ymm1
        vsubpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%rsi)
        addq    $32, %rsi
        addq    $32, %rdi
        jmp     1b
2:      cmpq    %rax, %rsi
        jae     3f
        vmovsd  (%rdi,%r10,8), %xmm0
        vmovsd  (%rsi), %xmm1
        vsubsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%rsi)
        addq    $8, %rsi
        addq    $8, %rdi
        jmp     2b
3:
        .endm

        /* ---------------------------------------------------------- */
        /*  w = A u   (3D 7-point Laplacian)                            */
        /*  usage:  MATVEC <u register>, <w register>                   */
        /* ---------------------------------------------------------- */
        .macro  MATVEC SU, SW
        movq    \SU, %r8
        movq    \SW, %r9

        /* ---------- w = 6 u ---------- */
        vbroadcastsd .LC6(%rip), %ymm7
        movq    %r9, %rsi
        movq    %r8, %rdi
        leaq    (%r9,%r14,8), %rax
        leaq    -32(%rax), %r11
10:     cmpq    %r11, %rsi
        ja      11f
        vmovupd (%rdi), %ymm0
        vmulpd  %ymm7, %ymm0, %ymm0
        vmovupd %ymm0, (%rsi)
        addq    $32, %rsi
        addq    $32, %rdi
        jmp     10b
11:     cmpq    %rax, %rsi
        jae     12f
        vmovsd  .LC6(%rip), %xmm3
        vmovsd  (%rdi), %xmm0
        vmulsd  %xmm3, %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi)
        addq    $8, %rsi
        addq    $8, %rdi
        jmp     11b
12:

        /* ---------- k direction, stride 1 ---------- */
        movq    16(%rsp), %rcx
        cmpq    $2, %rcx
        jb      24f
        movq    %rcx, 64(%rsp)          /* nz                          */
        movq    $1, %rdx                /* stride = 1                  */
        xorq    %rax, %rax
        movq    %rax, 56(%rsp)          /* row base                    */
20:     movq    56(%rsp), %rax
        cmpq    %r14, %rax
        jae     24f
        /* k = 0 : w[base] -= u[base+1] */
        vmovsd  8(%r8,%rax,8), %xmm0
        vmovsd  (%r9,%rax,8), %xmm1
        vsubsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%r9,%rax,8)
        /* k = nz-1 : w[base+nz-1] -= u[base+nz-2] */
        movq    64(%rsp), %rcx
        leaq    -1(%rax,%rcx), %rdi
        vmovsd  -8(%r8,%rdi,8), %xmm0
        vmovsd  (%r9,%rdi,8), %xmm1
        vsubsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%r9,%rdi,8)
        /* interior of the row */
        movq    64(%rsp), %rcx
        cmpq    $3, %rcx
        jb      22f
        leaq    1(%rax), %r10
        leaq    -1(%rax,%rcx), %r11
        TWO_SIDED
22:     movq    64(%rsp), %rax
        addq    %rax, 56(%rsp)
        jmp     20b
24:

        /* ---------- j direction, stride nz ---------- */
        movq    8(%rsp), %rcx
        cmpq    $2, %rcx
        jb      34f
        movq    16(%rsp), %rdx          /* stride = nz                 */
        xorq    %rax, %rax
        movq    %rax, 56(%rsp)          /* plane base P = i*bi         */
30:     movq    56(%rsp), %rax
        cmpq    %r14, %rax
        jae     34f
        /* j = 0 row */
        movq    %rax, %r10
        movq    16(%rsp), %rcx
        leaq    (%rax,%rcx), %r11
        SIDE_UP
        /* j = ny-1 row */
        movq    8(%rsp), %rcx
        decq    %rcx
        imulq   %rdx, %rcx
        movq    56(%rsp), %rax
        leaq    (%rax,%rcx), %r10
        movq    24(%rsp), %rcx
        leaq    (%rax,%rcx), %r11
        SIDE_DOWN
        /* j = 1 .. ny-2 */
        movq    8(%rsp), %rcx
        cmpq    $3, %rcx
        jb      32f
        movq    56(%rsp), %rax
        movq    16(%rsp), %rcx
        leaq    (%rax,%rcx), %r10
        movq    8(%rsp), %rcx
        decq    %rcx
        imulq   %rdx, %rcx
        leaq    (%rax,%rcx), %r11
        TWO_SIDED
32:     movq    24(%rsp), %rax
        addq    %rax, 56(%rsp)
        jmp     30b
34:

        /* ---------- i direction, stride bi ---------- */
        movq    0(%rsp), %rcx
        cmpq    $2, %rcx
        jb      44f
        movq    24(%rsp), %rdx          /* stride = bi                 */
        /* i = 0 slab */
        xorq    %r10, %r10
        movq    %rdx, %r11
        SIDE_UP
        /* i = nx-1 slab */
        movq    %r14, %r11
        movq    %r14, %r10
        subq    %rdx, %r10
        SIDE_DOWN
        /* i = 1 .. nx-2 */
        movq    0(%rsp), %rcx
        cmpq    $3, %rcx
        jb      44f
        movq    %rdx, %r10
        movq    %r14, %r11
        subq    %rdx, %r11
        TWO_SIDED
44:
        .endm

        /* ---------------------------------------------------------- */
        /*  xmm0 = dot over r14 elements                                */
        /*  usage:  DOT <a register>, <b register>                      */
        /* ---------------------------------------------------------- */
        .macro  DOT AA, BB
        movq    \AA, %r8
        movq    \BB, %r9
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        movq    %r8, %rdi
        movq    %r9, %rsi
        leaq    (%r8,%r14,8), %rax
        leaq    -64(%rax), %r11
50:     cmpq    %r11, %rdi
        ja      51f
        vmovupd (%rdi), %ymm2
        vmovupd (%rsi), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd 32(%rdi), %ymm2
        vmovupd 32(%rsi), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1
        addq    $64, %rdi
        addq    $64, %rsi
        jmp     50b
51:     leaq    -32(%rax), %r11
52:     cmpq    %r11, %rdi
        ja      53f
        vmovupd (%rdi), %ymm2
        vmovupd (%rsi), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $32, %rdi
        addq    $32, %rsi
        jmp     52b
53:     cmpq    %rax, %rdi
        jae     54f
        vmovsd  (%rdi), %xmm2
        vmovsd  (%rsi), %xmm3
        vmulsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        addq    $8, %rdi
        addq    $8, %rsi
        jmp     53b
54:     vaddpd  %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        .endm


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

        movq    %rdi, 0(%rsp)           /* nx        */
        movq    %rsi, 8(%rsp)           /* ny        */
        movq    %rdx, 16(%rsp)          /* nz        */
        movq    %rcx, 40(%rsp)          /* iters     */
        movq    %r8,  48(%rsp)          /* b         */
        movq    %r9,  %r13              /* x         */

        movq    %rsi, %rax
        imulq   %rdx, %rax              /* bi = ny*nz      */
        movq    %rax, 24(%rsp)
        imulq   %rdi, %rax              /* n = nx*ny*nz    */
        movq    %rax, 32(%rsp)
        movq    %rax, %r14

        movq    0x80(%rsp), %rbp        /* r  = work         */
        leaq    (%rbp,%r14,8), %r12     /* p  = work + n     */
        leaq    (%r12,%r14,8), %rbx     /* Ap = work + 2n    */

        /* ---------------- Ap = A x ---------------- */
        MATVEC  %r13, %rbx

        /* ---------------- r = b - Ap ---------------- */
        movq    48(%rsp), %rdi
        movq    %rbx, %rdx
        movq    %rbp, %rsi
        leaq    (%rbp,%r14,8), %rax
        leaq    -32(%rax), %r11
100:    cmpq    %r11, %rsi
        ja      101f
        vmovupd (%rdi), %ymm0
        vmovupd (%rdx), %ymm1
        vsubpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%rsi)
        addq    $32, %rdi
        addq    $32, %rdx
        addq    $32, %rsi
        jmp     100b
101:    cmpq    %rax, %rsi
        jae     102f
        vmovsd  (%rdi), %xmm0
        vmovsd  (%rdx), %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi)
        addq    $8, %rdi
        addq    $8, %rdx
        addq    $8, %rsi
        jmp     101b
102:

        /* ---------------- p = r ---------------- */
        movq    %rbp, %rdi
        movq    %r12, %rsi
        leaq    (%r12,%r14,8), %rax
        leaq    -32(%rax), %r11
110:    cmpq    %r11, %rsi
        ja      111f
        vmovupd (%rdi), %ymm0
        vmovupd %ymm0, (%rsi)
        addq    $32, %rdi
        addq    $32, %rsi
        jmp     110b
111:    cmpq    %rax, %rsi
        jae     112f
        vmovsd  (%rdi), %xmm0
        vmovsd  %xmm0, (%rsi)
        addq    $8, %rdi
        addq    $8, %rsi
        jmp     111b
112:

        /* ---------------- rr = r.r ---------------- */
        DOT     %rbp, %rbp
        vmovapd %xmm0, %xmm8

        movq    40(%rsp), %r15
.Lloop:
        testq   %r15, %r15
        jle     .Ldone

        /* ---------------- Ap = A p ---------------- */
        MATVEC  %r12, %rbx

        /* ---------------- pAp = p . Ap ,  alpha = rr / pAp -------- */
        DOT     %r12, %rbx
        vdivsd  %xmm0, %xmm8, %xmm10
        vmovsd  %xmm10, 56(%rsp)

        /* ---------------- x += alpha p ---------------- */
        vbroadcastsd 56(%rsp), %ymm4
        movq    %r12, %rdi
        movq    %r13, %rsi
        leaq    (%r13,%r14,8), %rax
        leaq    -32(%rax), %r11
120:    cmpq    %r11, %rsi
        ja      121f
        vmovupd (%rdi), %ymm0
        vmovupd (%rsi), %ymm1
        vmulpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%rsi)
        addq    $32, %rsi
        addq    $32, %rdi
        jmp     120b
121:    cmpq    %rax, %rsi
        jae     122f
        vmovsd  (%rdi), %xmm0
        vmovsd  (%rsi), %xmm1
        vmulsd  %xmm10, %xmm0, %xmm0
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi)
        addq    $8, %rsi
        addq    $8, %rdi
        jmp     121b
122:

        /* ---------------- r -= alpha Ap ---------------- */
        vbroadcastsd 56(%rsp), %ymm4
        movq    %rbx, %rdi
        movq    %rbp, %rsi
        leaq    (%rbp,%r14,8), %rax
        leaq    -32(%rax), %r11
130:    cmpq    %r11, %rsi
        ja      131f
        vmovupd (%rdi), %ymm0
        vmovupd (%rsi), %ymm1
        vmulpd  %ymm4, %ymm0, %ymm0
        vsubpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%rsi)
        addq    $32, %rsi
        addq    $32, %rdi
        jmp     130b
131:    cmpq    %rax, %rsi
        jae     132f
        vmovsd  (%rdi), %xmm0
        vmovsd  (%rsi), %xmm1
        vmulsd  %xmm10, %xmm0, %xmm0
        vsubsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%rsi)
        addq    $8, %rsi
        addq    $8, %rdi
        jmp     131b
132:

        /* --------- rr_new = r.r ,  beta = rr_new / rr -------------- */
        DOT     %rbp, %rbp
        vdivsd  %xmm8, %xmm0, %xmm11
        vmovapd %xmm0, %xmm8
        vmovsd  %xmm11, 56(%rsp)

        /* ---------------- p = r + beta p ---------------- */
        vbroadcastsd 56(%rsp), %ymm4
        movq    %rbp, %rdi
        movq    %r12, %rsi
        leaq    (%r12,%r14,8), %rax
        leaq    -32(%rax), %r11
140:    cmpq    %r11, %rsi
        ja      141f
        vmovupd (%rdi), %ymm0
        vmovupd (%rsi), %ymm1
        vmulpd  %ymm4, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%rsi)
        addq    $32, %rsi
        addq    $32, %rdi
        jmp     140b
141:    cmpq    %rax, %rsi
        jae     142f
        vmovsd  (%rdi), %xmm0
        vmovsd  (%rsi), %xmm1
        vmulsd  %xmm11, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi)
        addq    $8, %rsi
        addq    $8, %rdi
        jmp     141b
142:

        decq    %r15
        jmp     .Lloop

.Ldone:
        vmovapd %xmm8, %xmm0
        addq    $0x48, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   cg, .-cg


        .section .rodata
        .align 8
.LC6:
        .double 6.0

        .section .note.GNU-stack,"",@progbits
