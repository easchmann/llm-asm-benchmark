/* call-id: 123362
 *
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * Unpreconditioned conjugate gradient for A x = b, A = 3D 7-point
 * Laplacian on an nx*ny*nz grid (6*u minus the six neighbours, with
 * out-of-grid neighbours treated as zero).  Index of (i,j,k) is
 * (i*ny + j)*nz + k.  work holds 3*n doubles of scratch.
 * Returns r.r of the final residual.
 *
 * SysV AMD64: rdi=nx rsi=ny rdx=nz rcx=iters r8=b r9=x, work at 16(%rbp).
 * SSE2/AVX/AVX2 only.  No calls.
 */

        .text
        .globl  cg
        .type   cg, @function

/* ---- stack slots (below the 5 pushed callee-saved regs) ---- */
#define S_NX     -48(%rbp)
#define S_NY     -56(%rbp)
#define S_NZ     -64(%rbp)
#define S_ITERS  -72(%rbp)
#define S_B      -80(%rbp)
#define S_X      -88(%rbp)
#define S_R      -96(%rbp)
#define S_P     -104(%rbp)
#define S_AP    -112(%rbp)
#define S_N     -120(%rbp)
#define S_NYNZ  -128(%rbp)
#define S_RR    -136(%rbp)
#define S_ASRC  -144(%rbp)
#define S_ADST  -152(%rbp)
#define S_IT    -160(%rbp)
#define S_ISTR  -168(%rbp)      /* ny*nz*8 */
#define S_JSTR  -176(%rbp)      /* nz*8    */
#define S_RM    -184(%rbp)      /* saved sentinel rows while scalar loops */

/* =================================================================
 *  APPLY <sfx> :  dst = A * src     (src = S_ASRC, dst = S_ADST)
 *
 *  Register use inside the macro:
 *    r12 = i          r13 = j          rdi = k
 *    r8  = &src[base] r9  = &dst[base]      (base = (i*ny+j)*nz)
 *    r10 = &src[base - nz]  or 0  (j-1 row)
 *    r11 = &src[base + nz]  or 0  (j+1 row)
 *    r14 = &src[base - ny*nz] or 0 (i-1 row)
 *    r15 = &src[base + ny*nz] or 0 (i+1 row)
 *    rcx = nz        rbx = scratch      rsi/rax = scratch
 *
 *  A pointer of 0 marks "neighbour row does not exist".
 * ================================================================= */
        .macro  APPLY sfx

        movq    S_NX, %rax
        testq   %rax, %rax
        jle     9f

        movq    S_NZ, %rcx                      /* nz, live all macro */

        xorq    %r12, %r12                      /* i = 0 */
1:                                              /* i loop */
        xorq    %r13, %r13                      /* j = 0 */
2:                                              /* j loop */
        /* ---- base = (i*ny + j)*nz ; set up row pointers ---- */
        movq    %r12, %rax
        imulq   S_NY, %rax
        addq    %r13, %rax
        imulq   %rcx, %rax                      /* rax = base */

        movq    S_ASRC, %r8
        leaq    (%r8,%rax,8), %r8               /* centre row of src */
        movq    S_ADST, %r9
        leaq    (%r9,%rax,8), %r9               /* centre row of dst */

        /* j-1 */
        xorq    %r10, %r10
        testq   %r13, %r13
        jz      3f
        movq    %r8, %r10
        subq    S_JSTR, %r10
3:
        /* j+1 */
        xorq    %r11, %r11
        leaq    1(%r13), %rax
        cmpq    S_NY, %rax
        jge     4f
        movq    %r8, %r11
        addq    S_JSTR, %r11
4:
        /* i-1 */
        xorq    %r14, %r14
        testq   %r12, %r12
        jz      5f
        movq    %r8, %r14
        subq    S_ISTR, %r14
5:
        /* i+1 */
        xorq    %r15, %r15
        leaq    1(%r12), %rax
        cmpq    S_NX, %rax
        jge     6f
        movq    %r8, %r15
        addq    S_ISTR, %r15
6:

/* =============== k = 0 =============== */
        vmovsd  (%r8), %xmm0
        vaddsd  %xmm0, %xmm0, %xmm1              /* 2u  */
        vaddsd  %xmm1, %xmm1, %xmm2              /* 4u  */
        vaddsd  %xmm2, %xmm1, %xmm0              /* 6u  */
        testq   %r10, %r10
        jz      10f
        vsubsd  (%r10), %xmm0, %xmm0
10:
        testq   %r11, %r11
        jz      11f
        vsubsd  (%r11), %xmm0, %xmm0
11:
        testq   %r14, %r14
        jz      12f
        vsubsd  (%r14), %xmm0, %xmm0
12:
        testq   %r15, %r15
        jz      13f
        vsubsd  (%r15), %xmm0, %xmm0
13:
        cmpq    $1, %rcx
        jle     14f
        vsubsd  8(%r8), %xmm0, %xmm0             /* k+1 */
14:
        vmovsd  %xmm0, (%r9)

        cmpq    $1, %rcx
        jle     8f                               /* nz == 1: row done */

        movq    $1, %rdi                         /* k = 1 */

/* =============== vector interior: needs k+3 <= nz-2 =============== */
        movq    %rcx, %rbx
        subq    $4, %rbx                         /* vector bound: k <= nz-5 */
        jl      21f                              /* nz < 5: no vector work */
20:
        cmpq    %rbx, %rdi
        jg      21f
        vmovupd (%r8,%rdi,8), %ymm0
        vaddpd  %ymm0, %ymm0, %ymm1
        vaddpd  %ymm1, %ymm1, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm0              /* 6u */
        vmovupd -8(%r8,%rdi,8), %ymm1
        vsubpd  %ymm1, %ymm0, %ymm0
        vmovupd 8(%r8,%rdi,8), %ymm1
        vsubpd  %ymm1, %ymm0, %ymm0
        testq   %r10, %r10
        jz      22f
        vmovupd (%r10,%rdi,8), %ymm1
        vsubpd  %ymm1, %ymm0, %ymm0
22:
        testq   %r11, %r11
        jz      23f
        vmovupd (%r11,%rdi,8), %ymm1
        vsubpd  %ymm1, %ymm0, %ymm0
23:
        testq   %r14, %r14
        jz      24f
        vmovupd (%r14,%rdi,8), %ymm1
        vsubpd  %ymm1, %ymm0, %ymm0
24:
        testq   %r15, %r15
        jz      25f
        vmovupd (%r15,%rdi,8), %ymm1
        vsubpd  %ymm1, %ymm0, %ymm0
25:
        vmovupd %ymm0, (%r9,%rdi,8)
        addq    $4, %rdi
        jmp     20b

/* =============== scalar interior: 1 <= k <= nz-2 =============== */
21:
        movq    %rcx, %rbx
        decq    %rbx                             /* rbx = nz-1 */
30:
        cmpq    %rbx, %rdi
        jge     31f
        vmovsd  (%r8,%rdi,8), %xmm0
        vaddsd  %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm1, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm0
        vsubsd  -8(%r8,%rdi,8), %xmm0, %xmm0
        vsubsd  8(%r8,%rdi,8), %xmm0, %xmm0
        testq   %r10, %r10
        jz      32f
        vsubsd  (%r10,%rdi,8), %xmm0, %xmm0
32:
        testq   %r11, %r11
        jz      33f
        vsubsd  (%r11,%rdi,8), %xmm0, %xmm0
33:
        testq   %r14, %r14
        jz      34f
        vsubsd  (%r14,%rdi,8), %xmm0, %xmm0
34:
        testq   %r15, %r15
        jz      35f
        vsubsd  (%r15,%rdi,8), %xmm0, %xmm0
35:
        vmovsd  %xmm0, (%r9,%rdi,8)
        incq    %rdi
        jmp     30b

/* =============== k = nz-1  (nz >= 2) =============== */
31:
        movq    %rbx, %rdi                       /* k = nz-1 */
        vmovsd  (%r8,%rdi,8), %xmm0
        vaddsd  %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm1, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm0
        vsubsd  -8(%r8,%rdi,8), %xmm0, %xmm0     /* k-1 exists */
        testq   %r10, %r10
        jz      40f
        vsubsd  (%r10,%rdi,8), %xmm0, %xmm0
40:
        testq   %r11, %r11
        jz      41f
        vsubsd  (%r11,%rdi,8), %xmm0, %xmm0
41:
        testq   %r14, %r14
        jz      42f
        vsubsd  (%r14,%rdi,8), %xmm0, %xmm0
42:
        testq   %r15, %r15
        jz      43f
        vsubsd  (%r15,%rdi,8), %xmm0, %xmm0
43:
        vmovsd  %xmm0, (%r9,%rdi,8)

8:                                               /* next j */
        incq    %r13
        cmpq    S_NY, %r13
        jl      2b
        incq    %r12
        cmpq    S_NX, %r12
        jl      1b
9:
        .endm

/* ================================================================= */
cg:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx                    /* -8  */
        pushq   %r12                    /* -16 */
        pushq   %r13                    /* -24 */
        pushq   %r14                    /* -32 */
        pushq   %r15                    /* -40 */
        subq    $208, %rsp              /* slots from -48 down to -184 */

        movq    %rdi, S_NX
        movq    %rsi, S_NY
        movq    %rdx, S_NZ
        movq    %rcx, S_ITERS
        movq    %r8,  S_B
        movq    %r9,  S_X

        movq    %rdx, %rax
        shlq    $3, %rax
        movq    %rax, S_JSTR            /* nz*8 */

        movq    %rsi, %rax
        imulq   %rdx, %rax              /* ny*nz */
        movq    %rax, S_NYNZ
        movq    %rax, %rbx
        shlq    $3, %rbx
        movq    %rbx, S_ISTR            /* ny*nz*8 */
        imulq   %rdi, %rax              /* n = nx*ny*nz */
        movq    %rax, S_N

        movq    16(%rbp), %r10          /* work */
        movq    %r10, S_R
        leaq    (%r10,%rax,8), %r11
        movq    %r11, S_P
        leaq    (%r11,%rax,8), %r11
        movq    %r11, S_AP

        /* ---- ap = A x ---- */
        movq    S_X, %rax
        movq    %rax, S_ASRC
        movq    S_AP, %rax
        movq    %rax, S_ADST
        APPLY   _a

        /* ---- r = b - ap ; p = r ; rr = r.r ---- */
        movq    S_B,  %rsi
        movq    S_AP, %rdx
        movq    S_R,  %rcx
        movq    S_P,  %r8
        movq    S_N,  %r9
        xorq    %rax, %rax
        vxorpd  %ymm4, %ymm4, %ymm4
        movq    %r9, %r10
        andq    $-4, %r10
.Linit4:
        cmpq    %r10, %rax
        jae     .Linit1
        vmovupd (%rsi,%rax,8), %ymm0
        vmovupd (%rdx,%rax,8), %ymm1
        vsubpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%rcx,%rax,8)
        vmovupd %ymm0, (%r8,%rax,8)
        vmulpd  %ymm0, %ymm0, %ymm1
        vaddpd  %ymm1, %ymm4, %ymm4
        addq    $4, %rax
        jmp     .Linit4
.Linit1:
        cmpq    %r9, %rax
        jae     .Linitd
        vmovsd  (%rsi,%rax,8), %xmm0
        vmovsd  (%rdx,%rax,8), %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rcx,%rax,8)
        vmovsd  %xmm0, (%r8,%rax,8)
        vmulsd  %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm4, %xmm4
        incq    %rax
        jmp     .Linit1
.Linitd:
        vextractf128 $1, %ymm4, %xmm1
        vaddpd  %xmm1, %xmm4, %xmm4
        vunpckhpd %xmm4, %xmm4, %xmm1
        vaddsd  %xmm1, %xmm4, %xmm4
        vmovsd  %xmm4, S_RR

        movq    $0, S_IT
.Liter:
        movq    S_IT, %rax
        cmpq    S_ITERS, %rax
        jge     .Ldone

        /* ---- ap = A p ---- */
        movq    S_P, %rax
        movq    %rax, S_ASRC
        movq    S_AP, %rax
        movq    %rax, S_ADST
        APPLY   _b

        /* ---- pap = p . ap ---- */
        movq    S_P,  %rsi
        movq    S_AP, %rdx
        movq    S_N,  %r9
        xorq    %rax, %rax
        vxorpd  %ymm4, %ymm4, %ymm4
        movq    %r9, %r10
        andq    $-4, %r10
.Ldot4:
        cmpq    %r10, %rax
        jae     .Ldot1
        vmovupd (%rsi,%rax,8), %ymm0
        vmovupd (%rdx,%rax,8), %ymm1
        vmulpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm4, %ymm4
        addq    $4, %rax
        jmp     .Ldot4
.Ldot1:
        cmpq    %r9, %rax
        jae     .Ldotd
        vmovsd  (%rsi,%rax,8), %xmm0
        vmovsd  (%rdx,%rax,8), %xmm1
        vmulsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm0, %xmm4, %xmm4
        incq    %rax
        jmp     .Ldot1
.Ldotd:
        vextractf128 $1, %ymm4, %xmm1
        vaddpd  %xmm1, %xmm4, %xmm4
        vunpckhpd %xmm4, %xmm4, %xmm1
        vaddsd  %xmm1, %xmm4, %xmm4     /* xmm4 = p.Ap */

        vmovsd  S_RR, %xmm5
        vdivsd  %xmm4, %xmm5, %xmm6     /* alpha = rr / p.Ap */
        vbroadcastsd %xmm6, %ymm7

        /* ---- x += alpha*p ; r -= alpha*ap ; rr_new = r.r ---- */
        movq    S_X,  %rsi
        movq    S_P,  %rdx
        movq    S_R,  %rcx
        movq    S_AP, %r8
        movq    S_N,  %r9
        xorq    %rax, %rax
        vxorpd  %ymm4, %ymm4, %ymm4
        movq    %r9, %r10
        andq    $-4, %r10
.Lupd4:
        cmpq    %r10, %rax
        jae     .Lupd1
        vmovupd (%rsi,%rax,8), %ymm0
        vmovupd (%rdx,%rax,8), %ymm1
        vmulpd  %ymm7, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%rsi,%rax,8)
        vmovupd (%rcx,%rax,8), %ymm0
        vmovupd (%r8,%rax,8), %ymm1
        vmulpd  %ymm7, %ymm1, %ymm1
        vsubpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%rcx,%rax,8)
        vmulpd  %ymm0, %ymm0, %ymm1
        vaddpd  %ymm1, %ymm4, %ymm4
        addq    $4, %rax
        jmp     .Lupd4
.Lupd1:
        cmpq    %r9, %rax
        jae     .Lupdd
        vmovsd  (%rsi,%rax,8), %xmm0
        vmovsd  (%rdx,%rax,8), %xmm1
        vmulsd  %xmm6, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi,%rax,8)
        vmovsd  (%rcx,%rax,8), %xmm0
        vmovsd  (%r8,%rax,8), %xmm1
        vmulsd  %xmm6, %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rcx,%rax,8)
        vmulsd  %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm4, %xmm4
        incq    %rax
        jmp     .Lupd1
.Lupdd:
        vextractf128 $1, %ymm4, %xmm1
        vaddpd  %xmm1, %xmm4, %xmm4
        vunpckhpd %xmm4, %xmm4, %xmm1
        vaddsd  %xmm1, %xmm4, %xmm4     /* rr_new */

        vmovsd  S_RR, %xmm5
        vdivsd  %xmm5, %xmm4, %xmm6     /* beta = rr_new / rr_old */
        vmovsd  %xmm4, S_RR
        vbroadcastsd %xmm6, %ymm7

        /* ---- p = r + beta*p ---- */
        movq    S_R, %rsi
        movq    S_P, %rdx
        movq    S_N, %r9
        xorq    %rax, %rax
        movq    %r9, %r10
        andq    $-4, %r10
.Lpup4:
        cmpq    %r10, %rax
        jae     .Lpup1
        vmovupd (%rdx,%rax,8), %ymm1
        vmovupd (%rsi,%rax,8), %ymm0
        vmulpd  %ymm7, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%rdx,%rax,8)
        addq    $4, %rax
        jmp     .Lpup4
.Lpup1:
        cmpq    %r9, %rax
        jae     .Lpupd
        vmovsd  (%rdx,%rax,8), %xmm1
        vmovsd  (%rsi,%rax,8), %xmm0
        vmulsd  %xmm6, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdx,%rax,8)
        incq    %rax
        jmp     .Lpup1
.Lpupd:
        incq    S_IT
        jmp     .Liter

.Ldone:
        vmovsd  S_RR, %xmm0
        vzeroupper
        addq    $208, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   cg, .-cg

        .section .note.GNU-stack,"",@progbits
