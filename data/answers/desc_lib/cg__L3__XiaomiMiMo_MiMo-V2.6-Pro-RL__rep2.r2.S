/*
 *  double cg(long nx, long ny, long nz, long iters,
 *            const double *b, double *x, double *work);
 *
 *  Unpreconditioned conjugate gradient for  A x = b,  where A is the
 *  3D 7-point Laplacian
 *
 *      (A u)(i,j,k) = 6 u(i,j,k)
 *                     - u(i-1,j,k) - u(i+1,j,k)
 *                     - u(i,j-1,k) - u(i,j+1,k)
 *                     - u(i,j,k-1) - u(i,j,k+1)
 *
 *  (neighbours outside the grid count as zero).
 *
 *  Point (i,j,k) lives at index (i*ny + j)*nz + k in b and x;
 *  n = nx*ny*nz.
 *
 *  work is used as
 *      work[   0 .. n  ) = r
 *      work[   n .. 2n ) = p
 *      work[  2n .. 3n ) = Ap
 *
 *  The final r.r is returned in %xmm0.
 *
 *  ------------------------------------------------------------------
 *  Kernel convention (all kernel macros):
 *      %rsi = destination
 *      %rdi = source 1
 *      %rdx = source 2 (only two kernels)
 *      %rcx = element count (may be zero)
 *  They only clobber %rsi %rdi %rdx %rcx and %ymm0..%ymm3,
 *  so %r8 %r9 %r10 %r11 %rax and the callee saved registers survive.
 *
 *  Visible state of cg:
 *      %r12 = n,   %r13 = x,   %r14 = r,   %r15 = p,   %rbx = Ap,
 *      %rbp = remaining iterations,  %xmm8 = r.r
 *
 *  Stack frame (after the six pushes and  subq $0x38,%rsp):
 *      0x00 -> nz      0x08 -> bi = ny*nz      0x10 -> n
 *      0x18 -> b       0x20 -> alpha           0x28 -> beta
 *      0x70 -> work    (7th argument)
 *  ------------------------------------------------------------------
 */

/* ==================================================================
 *  Kernels
 * ================================================================== */

        /* dst[i] = 6 * src[i]                       */
        .macro  KM6
        vbroadcastsd .LC6(%rip), %ymm2
        vmovsd  .LC6(%rip), %xmm3
101:    cmpq    $4, %rcx
        jb      102f
        vmovupd (%rdi), %ymm0
        vmulpd  %ymm2, %ymm0, %ymm0
        vmovupd %ymm0, (%rsi)
        addq    $32, %rsi
        addq    $32, %rdi
        subq    $4, %rcx
        jmp     101b
102:    testq   %rcx, %rcx
        jz      103f
        vmovsd  (%rdi), %xmm0
        vmulsd  %xmm3, %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi)
        addq    $8, %rsi
        addq    $8, %rdi
        decq    %rcx
        jmp     102b
103:
        .endm

        /* dst[i] = src[i]                           */
        .macro  KCPY
111:    cmpq    $4, %rcx
        jb      112f
        vmovupd (%rdi), %ymm0
        vmovupd %ymm0, (%rsi)
        addq    $32, %rsi
        addq    $32, %rdi
        subq    $4, %rcx
        jmp     111b
112:    testq   %rcx, %rcx
        jz      113f
        vmovsd  (%rdi), %xmm0
        vmovsd  %xmm0, (%rsi)
        addq    $8, %rsi
        addq    $8, %rdi
        decq    %rcx
        jmp     112b
113:
        .endm

        /* dst[i] -= src[i]                          */
        .macro  KSUB
121:    cmpq    $4, %rcx
        jb      122f
        vmovupd (%rsi), %ymm0
        vmovupd (%rdi), %ymm1
        vsubpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%rsi)
        addq    $32, %rsi
        addq    $32, %rdi
        subq    $4, %rcx
        jmp     121b
122:    testq   %rcx, %rcx
        jz      123f
        vmovsd  (%rsi), %xmm0
        vmovsd  (%rdi), %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi)
        addq    $8, %rsi
        addq    $8, %rdi
        decq    %rcx
        jmp     122b
123:
        .endm

        /* dst[i] = s1[i] - s2[i]                    */
        .macro  KSD
131:    cmpq    $4, %rcx
        jb      132f
        vmovupd (%rdi), %ymm0
        vmovupd (%rdx), %ymm1
        vsubpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%rsi)
        addq    $32, %rsi
        addq    $32, %rdi
        addq    $32, %rdx
        subq    $4, %rcx
        jmp     131b
132:    testq   %rcx, %rcx
        jz      133f
        vmovsd  (%rdi), %xmm0
        vmovsd  (%rdx), %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi)
        addq    $8, %rsi
        addq    $8, %rdi
        addq    $8, %rdx
        decq    %rcx
        jmp     132b
133:
        .endm

        /* dst[i] += alpha * src[i]   (alpha at 0x20(%rsp)) */
        .macro  KAXPY
        vbroadcastsd 0x20(%rsp), %ymm2
        vmovsd  0x20(%rsp), %xmm3
141:    cmpq    $4, %rcx
        jb      142f
        vmovupd (%rdi), %ymm0
        vmulpd  %ymm2, %ymm0, %ymm0
        vmovupd (%rsi), %ymm1
        vaddpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%rsi)
        addq    $32, %rsi
        addq    $32, %rdi
        subq    $4, %rcx
        jmp     141b
142:    testq   %rcx, %rcx
        jz      143f
        vmovsd  (%rdi), %xmm0
        vmulsd  %xmm3, %xmm0, %xmm0
        vmovsd  (%rsi), %xmm1
        vaddsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%rsi)
        addq    $8, %rsi
        addq    $8, %rdi
        decq    %rcx
        jmp     142b
143:
        .endm

        /* dst[i] -= alpha * src[i]   (alpha at 0x20(%rsp)) */
        .macro  KAXMY
        vbroadcastsd 0x20(%rsp), %ymm2
        vmovsd  0x20(%rsp), %xmm3
151:    cmpq    $4, %rcx
        jb      152f
        vmovupd (%rdi), %ymm0
        vmulpd  %ymm2, %ymm0, %ymm0
        vmovupd (%rsi), %ymm1
        vsubpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%rsi)
        addq    $32, %rsi
        addq    $32, %rdi
        subq    $4, %rcx
        jmp     151b
152:    testq   %rcx, %rcx
        jz      153f
        vmovsd  (%rdi), %xmm0
        vmulsd  %xmm3, %xmm0, %xmm0
        vmovsd  (%rsi), %xmm1
        vsubsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%rsi)
        addq    $8, %rsi
        addq    $8, %rdi
        decq    %rcx
        jmp     152b
153:
        .endm

        /* dst[i] = s1[i] + beta * s2[i]  (beta at 0x28(%rsp)) */
        .macro  KXPY
        vbroadcastsd 0x28(%rsp), %ymm2
        vmovsd  0x28(%rsp), %xmm3
161:    cmpq    $4, %rcx
        jb      162f
        vmovupd (%rdx), %ymm0
        vmulpd  %ymm2, %ymm0, %ymm0
        vmovupd (%rdi), %ymm1
        vaddpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%rsi)
        addq    $32, %rsi
        addq    $32, %rdi
        addq    $32, %rdx
        subq    $4, %rcx
        jmp     161b
162:    testq   %rcx, %rcx
        jz      163f
        vmovsd  (%rdx), %xmm0
        vmulsd  %xmm3, %xmm0, %xmm0
        vmovsd  (%rdi), %xmm1
        vaddsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%rsi)
        addq    $8, %rsi
        addq    $8, %rdi
        addq    $8, %rdx
        decq    %rcx
        jmp     162b
163:
        .endm

        /* %xmm0 = s1 . s2                           */
        .macro  KDOT
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
171:    cmpq    $8, %rcx
        jb      172f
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
        subq    $8, %rcx
        jmp     171b
172:    cmpq    $4, %rcx
        jb      173f
        vmovupd (%rdi), %ymm2
        vmovupd (%rsi), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $32, %rdi
        addq    $32, %rsi
        subq    $4, %rcx
        jmp     172b
173:    testq   %rcx, %rcx
        jz      174f
        vmovsd  (%rdi), %xmm2
        vmovsd  (%rsi), %xmm3
        vmulsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        addq    $8, %rdi
        addq    $8, %rsi
        decq    %rcx
        jmp     173b
174:    vaddpd  %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        .endm

/* ==================================================================
 *  w = A u                                                        */
        .macro  MATVEC U, W
        movq    \U, %r8                 /* u */
        movq    \W, %r9                 /* w */

        /* ---- w = 6 u ---- */
        movq    %r9, %rsi
        movq    %r8, %rdi
        movq    %r12, %rcx
        KM6

        /* ---- k direction, stride 1, per row of nz points ---- */
        movq    0x00(%rsp), %r11        /* nz                    */
        xorq    %r10, %r10              /* row base              */
201:    cmpq    %r12, %r10
        jae     202f
        /* w[base .. base+nz-1) -= u[base+1 .. base+nz) */
        leaq    (%r9,%r10,8), %rsi
        leaq    8(%r8,%r10,8), %rdi
        movq    %r11, %rcx
        decq    %rcx
        KSUB
        /* w[base+1 .. base+nz) -= u[base .. base+nz-1) */
        leaq    8(%r9,%r10,8), %rsi
        leaq    (%r8,%r10,8), %rdi
        movq    %r11, %rcx
        decq    %rcx
        KSUB
        addq    %r11, %r10
        jmp     201b
202:

        /* ---- j direction, stride nz, per plane of bi points ---- */
        movq    0x08(%rsp), %r11        /* bi                    */
        movq    0x00(%rsp), %rax        /* nz                    */
        xorq    %r10, %r10              /* plane base            */
203:    cmpq    %r12, %r10
        jae     204f
        /* w[P .. P+bi-nz) -= u[P+nz .. P+bi) */
        leaq    (%r9,%r10,8), %rsi
        leaq    (%r8,%r10,8), %rdi
        leaq    (%rdi,%rax,8), %rdi
        movq    %r11, %rcx
        subq    %rax, %rcx
        KSUB
        /* w[P+nz .. P+bi) -= u[P .. P+bi-nz) */
        leaq    (%r9,%r10,8), %rsi
        leaq    (%rsi,%rax,8), %rsi
        leaq    (%r8,%r10,8), %rdi
        movq    %r11, %rcx
        subq    %rax, %rcx
        KSUB
        addq    %r11, %r10
        jmp     203b
204:

        /* ---- i direction, stride bi ---- */
        movq    0x08(%rsp), %rax        /* bi                    */
        /* w[0 .. n-bi) -= u[bi .. n) */
        movq    %r9, %rsi
        leaq    (%r8,%rax,8), %rdi
        movq    %r12, %rcx
        subq    %rax, %rcx
        KSUB
        /* w[bi .. n) -= u[0 .. n-bi) */
        leaq    (%r9,%rax,8), %rsi
        movq    %r8, %rdi
        movq    %r12, %rcx
        subq    %rax, %rcx
        KSUB
        .endm

/* ================================================================== */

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
        subq    $0x38, %rsp

        movq    %rdx, 0x00(%rsp)        /* nz      */
        movq    %r8,  0x18(%rsp)        /* b       */
        movq    %rcx, %rbp              /* iters   */
        movq    %r9,  %r13              /* x       */

        movq    %rsi, %rax
        imulq   %rdx, %rax              /* bi = ny*nz    */
        movq    %rax, 0x08(%rsp)
        imulq   %rdi, %rax              /* n  = nx*bi    */
        movq    %rax, 0x10(%rsp)
        movq    %rax, %r12

        movq    0x70(%rsp), %r14        /* r  = work          */
        leaq    (%r14,%r12,8), %r15     /* p  = work + n      */
        leaq    (%r15,%r12,8), %rbx     /* Ap = work + 2n     */

        /* ---------------- Ap = A x ---------------- */
        MATVEC  %r13, %rbx

        /* ---------------- r = b - Ap ---------------- */
        movq    %r14, %rsi
        movq    0x18(%rsp), %rdi
        movq    %rbx, %rdx
        movq    %r12, %rcx
        KSD

        /* ---------------- p = r ---------------- */
        movq    %r15, %rsi
        movq    %r14, %rdi
        movq    %r12, %rcx
        KCPY

        /* ---------------- rr = r.r ---------------- */
        movq    %r14, %rdi
        movq    %r14, %rsi
        movq    %r12, %rcx
        KDOT
        vmovapd %xmm0, %xmm8

.Lloop:
        testq   %rbp, %rbp
        jle     .Ldone

        /* ---------------- Ap = A p ---------------- */
        MATVEC  %r15, %rbx

        /* ---------------- pAp , alpha ---------------- */
        movq    %r15, %rdi
        movq    %rbx, %rsi
        movq    %r12, %rcx
        KDOT
        vdivsd  %xmm0, %xmm8, %xmm9     /* alpha = rr / pAp   */
        vmovsd  %xmm9, 0x20(%rsp)

        /* ---------------- x += alpha p ---------------- */
        movq    %r13, %rsi
        movq    %r15, %rdi
        movq    %r12, %rcx
        KAXPY

        /* ---------------- r -= alpha Ap ---------------- */
        movq    %r14, %rsi
        movq    %rbx, %rdi
        movq    %r12, %rcx
        KAXMY

        /* ---------------- rr_new , beta ---------------- */
        movq    %r14, %rdi
        movq    %r14, %rsi
        movq    %r12, %rcx
        KDOT
        vdivsd  %xmm8, %xmm0, %xmm10    /* beta = rr_new / rr */
        vmovsd  %xmm10, 0x28(%rsp)

        /* ---------------- p = r + beta p ---------------- */
        movq    %r15, %rsi
        movq    %r14, %rdi
        movq    %r15, %rdx
        movq    %r12, %rcx
        KXPY

        vmovapd %xmm0, %xmm8
        decq    %rbp
        jmp     .Lloop

.Ldone:
        vmovapd %xmm8, %xmm0
        addq    $0x38, %rsp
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
