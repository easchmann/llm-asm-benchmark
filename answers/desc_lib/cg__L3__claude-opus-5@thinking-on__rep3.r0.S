/* call-id: 335896
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * Unpreconditioned CG for the 3D 7-point Laplacian.
 * x86-64 System V, GNU as, AT&T syntax, SSE2/AVX/AVX2 only.
 */

    .section .rodata
    .align 8
.LC6:
    .double 6.0

    .text

/* ---------------------------------------------------------------- *
 *  dst[0..c-1] -= src[0..c-1]      (clobbers rax, rcx, ymm1, ymm2)
 * ---------------------------------------------------------------- */
.macro SUBVN d, s, c
    movq    \c, %rcx
    xorq    %rax, %rax
1:  cmpq    $4, %rcx
    jb      2f
    vmovupd (\d,%rax,8), %ymm1
    vmovupd (\s,%rax,8), %ymm2
    vsubpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (\d,%rax,8)
    addq    $4, %rax
    subq    $4, %rcx
    jmp     1b
2:  testq   %rcx, %rcx
    jz      3f
1:  vmovsd  (\d,%rax,8), %xmm1
    vmovsd  (\s,%rax,8), %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (\d,%rax,8)
    addq    $1, %rax
    decq    %rcx
    jnz     1b
3:
.endm

/* ---------------------------------------------------------------- *
 *  d[i] = a[i] - b[i]              (clobbers rax, rcx, ymm1, ymm2)
 * ---------------------------------------------------------------- */
.macro VSUB3 d, a, b, c
    movq    \c, %rcx
    xorq    %rax, %rax
1:  cmpq    $4, %rcx
    jb      2f
    vmovupd (\a,%rax,8), %ymm1
    vmovupd (\b,%rax,8), %ymm2
    vsubpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (\d,%rax,8)
    addq    $4, %rax
    subq    $4, %rcx
    jmp     1b
2:  testq   %rcx, %rcx
    jz      3f
1:  vmovsd  (\a,%rax,8), %xmm1
    vmovsd  (\b,%rax,8), %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (\d,%rax,8)
    addq    $1, %rax
    decq    %rcx
    jnz     1b
3:
.endm

/* ---------------------------------------------------------------- *
 *  d[i] = s[i]                     (clobbers rax, rcx, ymm1)
 * ---------------------------------------------------------------- */
.macro VCOPY d, s, c
    movq    \c, %rcx
    xorq    %rax, %rax
1:  cmpq    $4, %rcx
    jb      2f
    vmovupd (\s,%rax,8), %ymm1
    vmovupd %ymm1, (\d,%rax,8)
    addq    $4, %rax
    subq    $4, %rcx
    jmp     1b
2:  testq   %rcx, %rcx
    jz      3f
1:  vmovsd  (\s,%rax,8), %xmm1
    vmovsd  %xmm1, (\d,%rax,8)
    addq    $1, %rax
    decq    %rcx
    jnz     1b
3:
.endm

/* ---------------------------------------------------------------- *
 *  xmm0 = sum a[i]*b[i]            (clobbers rax, rcx, ymm0..ymm3)
 * ---------------------------------------------------------------- */
.macro DOT a, b, c
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm3, %ymm3, %ymm3
    movq    \c, %rcx
    xorq    %rax, %rax
1:  cmpq    $8, %rcx
    jb      2f
    vmovupd (\a,%rax,8), %ymm1
    vmulpd  (\b,%rax,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 32(\a,%rax,8), %ymm2
    vmulpd  32(\b,%rax,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm3, %ymm3
    addq    $8, %rax
    subq    $8, %rcx
    jmp     1b
2:  vaddpd  %ymm3, %ymm0, %ymm0
    cmpq    $4, %rcx
    jb      2f
    vmovupd (\a,%rax,8), %ymm1
    vmulpd  (\b,%rax,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rax
    subq    $4, %rcx
2:  vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    testq   %rcx, %rcx
    jz      3f
1:  vmovsd  (\a,%rax,8), %xmm1
    vmulsd  (\b,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %rax
    decq    %rcx
    jnz     1b
3:
.endm

/* ---------------------------------------------------------------- *
 *  d[i] += ymm14 * s[i]            (clobbers rax, rcx, ymm1)
 * ---------------------------------------------------------------- */
.macro AXPY d, s, c
    movq    \c, %rcx
    xorq    %rax, %rax
1:  cmpq    $4, %rcx
    jb      2f
    vmovupd (\s,%rax,8), %ymm1
    vmulpd  %ymm14, %ymm1, %ymm1
    vaddpd  (\d,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (\d,%rax,8)
    addq    $4, %rax
    subq    $4, %rcx
    jmp     1b
2:  testq   %rcx, %rcx
    jz      3f
1:  vmovsd  (\s,%rax,8), %xmm1
    vmulsd  %xmm14, %xmm1, %xmm1
    vaddsd  (\d,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (\d,%rax,8)
    addq    $1, %rax
    decq    %rcx
    jnz     1b
3:
.endm

/* ---------------------------------------------------------------- *
 *  d[i] -= ymm14 * s[i]            (clobbers rax, rcx, ymm1, ymm2)
 * ---------------------------------------------------------------- */
.macro AXMY d, s, c
    movq    \c, %rcx
    xorq    %rax, %rax
1:  cmpq    $4, %rcx
    jb      2f
    vmovupd (\s,%rax,8), %ymm1
    vmulpd  %ymm14, %ymm1, %ymm1
    vmovupd (\d,%rax,8), %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (\d,%rax,8)
    addq    $4, %rax
    subq    $4, %rcx
    jmp     1b
2:  testq   %rcx, %rcx
    jz      3f
1:  vmovsd  (\s,%rax,8), %xmm1
    vmulsd  %xmm14, %xmm1, %xmm1
    vmovsd  (\d,%rax,8), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (\d,%rax,8)
    addq    $1, %rax
    decq    %rcx
    jnz     1b
3:
.endm

/* ---------------------------------------------------------------- *
 *  d[i] = s[i] + ymm14 * d[i]      (clobbers rax, rcx, ymm1)
 * ---------------------------------------------------------------- */
.macro XPBY d, s, c
    movq    \c, %rcx
    xorq    %rax, %rax
1:  cmpq    $4, %rcx
    jb      2f
    vmovupd (\d,%rax,8), %ymm1
    vmulpd  %ymm14, %ymm1, %ymm1
    vaddpd  (\s,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (\d,%rax,8)
    addq    $4, %rax
    subq    $4, %rcx
    jmp     1b
2:  testq   %rcx, %rcx
    jz      3f
1:  vmovsd  (\d,%rax,8), %xmm1
    vmulsd  %xmm14, %xmm1, %xmm1
    vaddsd  (\s,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (\d,%rax,8)
    addq    $1, %rax
    decq    %rcx
    jnz     1b
3:
.endm

/* ---------------------------------------------------------------- *
 *  MATVEC:  r15[] = A * r14[]
 *  needs: ymm15 = {6.0,...}, nx@-48, ny@-56, nz@-64, ny*nz*8@-152
 *  clobbers rax,rbx,rcx,rdx,rsi,rdi,r8,r9,r10,r11,r12,r13,ymm1,ymm2
 * ---------------------------------------------------------------- */
.macro MATVEC
    movq    -64(%rbp), %rbx          /* nz        */
    movq    -56(%rbp), %r13          /* ny        */
    movq    -152(%rbp), %r12         /* ny*nz*8   */
    xorq    %r8, %r8                 /* i = 0     */
9:  xorq    %r9, %r9                 /* j = 0     */
8:  movq    %r8, %rax
    imulq   %r13, %rax
    addq    %r9, %rax
    imulq   %rbx, %rax               /* base = (i*ny+j)*nz */
    leaq    (%r14,%rax,8), %r10      /* u row  */
    leaq    (%r15,%rax,8), %r11      /* out row */

    /* out = 6*u */
    movq    %rbx, %rcx
    xorq    %rax, %rax
7:  cmpq    $4, %rcx
    jb      6f
    vmovupd (%r10,%rax,8), %ymm1
    vmulpd  %ymm15, %ymm1, %ymm1
    vmovupd %ymm1, (%r11,%rax,8)
    addq    $4, %rax
    subq    $4, %rcx
    jmp     7b
6:  testq   %rcx, %rcx
    jz      5f
7:  vmovsd  (%r10,%rax,8), %xmm1
    vmulsd  %xmm15, %xmm1, %xmm1
    vmovsd  %xmm1, (%r11,%rax,8)
    addq    $1, %rax
    decq    %rcx
    jnz     7b
5:
    /* -- i-1 -- */
    testq   %r8, %r8
    jz      4f
    movq    %r10, %rsi
    subq    %r12, %rsi
    SUBVN   %r11, %rsi, %rbx
4:
    /* -- i+1 -- */
    movq    -48(%rbp), %rax
    decq    %rax
    cmpq    %rax, %r8
    jge     4f
    movq    %r10, %rsi
    addq    %r12, %rsi
    SUBVN   %r11, %rsi, %rbx
4:
    /* -- j-1 -- */
    testq   %r9, %r9
    jz      4f
    leaq    0(,%rbx,8), %rax
    movq    %r10, %rsi
    subq    %rax, %rsi
    SUBVN   %r11, %rsi, %rbx
4:
    /* -- j+1 -- */
    movq    %r13, %rax
    decq    %rax
    cmpq    %rax, %r9
    jge     4f
    leaq    0(,%rbx,8), %rax
    movq    %r10, %rsi
    addq    %rax, %rsi
    SUBVN   %r11, %rsi, %rbx
4:
    /* -- k-1 and k+1 -- */
    cmpq    $2, %rbx
    jl      4f
    movq    %rbx, %rdx
    decq    %rdx                     /* nz-1 */
    leaq    8(%r11), %rdi
    SUBVN   %rdi, %r10, %rdx         /* out[k] -= u[k-1], k=1..nz-1 */
    leaq    8(%r10), %rdi
    SUBVN   %r11, %rdi, %rdx         /* out[k] -= u[k+1], k=0..nz-2 */
4:
    incq    %r9
    cmpq    %r13, %r9
    jl      8b
    incq    %r8
    cmpq    -48(%rbp), %r8
    jl      9b
.endm

/* ================================================================ */
    .globl  cg
    .type   cg, @function
    .align  16
cg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $184, %rsp

    /* stack layout (relative to rbp)
     *  -48 nx   -56 ny   -64 nz   -72 n
     *  -80 b    -88 x    -96 r   -104 p   -112 Ap
     * -120 rr  -128 alpha -136 iters -144 beta -152 ny*nz*8
     */
    movq    %rdi, -48(%rbp)          /* nx    */
    movq    %rsi, -56(%rbp)          /* ny    */
    movq    %rdx, -64(%rbp)          /* nz    */
    movq    %rcx, -136(%rbp)         /* iters */
    movq    %r8,  -80(%rbp)          /* b     */
    movq    %r9,  -88(%rbp)          /* x     */

    movq    %rdi, %rax
    imulq   %rsi, %rax
    imulq   %rdx, %rax               /* n = nx*ny*nz */
    movq    %rax, -72(%rbp)

    movq    %rsi, %r10
    imulq   %rdx, %r10
    shlq    $3, %r10                 /* ny*nz*8 */
    movq    %r10, -152(%rbp)

    movq    16(%rbp), %r10           /* work */
    movq    %r10, -96(%rbp)          /* r  = work      */
    leaq    (%r10,%rax,8), %r11
    movq    %r11, -104(%rbp)         /* p  = work + n  */
    leaq    (%r11,%rax,8), %r11
    movq    %r11, -112(%rbp)         /* Ap = work + 2n */

    vbroadcastsd .LC6(%rip), %ymm15  /* 6.0 */

    /* Ap = A*x */
    movq    -88(%rbp), %r14
    movq    -112(%rbp), %r15
    MATVEC

    /* r = b - Ap */
    movq    -96(%rbp),  %rdx
    movq    -80(%rbp),  %rdi
    movq    -112(%rbp), %rsi
    movq    -72(%rbp),  %r8
    VSUB3   %rdx, %rdi, %rsi, %r8

    /* p = r */
    movq    -104(%rbp), %rdi
    movq    -96(%rbp),  %rsi
    movq    -72(%rbp),  %r8
    VCOPY   %rdi, %rsi, %r8

    /* rr = r.r */
    movq    -96(%rbp), %rdi
    movq    -72(%rbp), %r8
    DOT     %rdi, %rdi, %r8
    vmovsd  %xmm0, -120(%rbp)

.Lloop:
    cmpq    $0, -136(%rbp)
    jle     .Ldone

    /* Ap = A*p */
    movq    -104(%rbp), %r14
    movq    -112(%rbp), %r15
    MATVEC

    /* pAp = p.Ap */
    movq    -104(%rbp), %rdi
    movq    -112(%rbp), %rsi
    movq    -72(%rbp),  %r8
    DOT     %rdi, %rsi, %r8

    /* alpha = rr / pAp */
    vmovsd  -120(%rbp), %xmm1
    vdivsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, -128(%rbp)
    vbroadcastsd -128(%rbp), %ymm14

    /* x += alpha*p */
    movq    -88(%rbp),  %rdi
    movq    -104(%rbp), %rsi
    movq    -72(%rbp),  %r8
    AXPY    %rdi, %rsi, %r8

    /* r -= alpha*Ap */
    movq    -96(%rbp),  %rdi
    movq    -112(%rbp), %rsi
    movq    -72(%rbp),  %r8
    AXMY    %rdi, %rsi, %r8

    /* rr_new = r.r */
    movq    -96(%rbp), %rdi
    movq    -72(%rbp), %r8
    DOT     %rdi, %rdi, %r8

    /* beta = rr_new / rr ; rr = rr_new */
    vmovsd  -120(%rbp), %xmm1
    vdivsd  %xmm1, %xmm0, %xmm2
    vmovsd  %xmm0, -120(%rbp)
    vmovsd  %xmm2, -144(%rbp)
    vbroadcastsd -144(%rbp), %ymm14

    /* p = r + beta*p */
    movq    -104(%rbp), %rdi
    movq    -96(%rbp),  %rsi
    movq    -72(%rbp),  %r8
    XPBY    %rdi, %rsi, %r8

    decq    -136(%rbp)
    jmp     .Lloop

.Ldone:
    vmovsd  -120(%rbp), %xmm0
    vzeroupper
    leaq    -40(%rbp), %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   cg, .-cg
    .section .note.GNU-stack,"",@progbits
