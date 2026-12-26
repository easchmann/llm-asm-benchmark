/* call-id: 942867
 *
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * Unpreconditioned conjugate gradient for A x = b with A the 3D
 * 7-point Laplacian on an nx*ny*nz grid (6*u minus six neighbours,
 * outside-grid neighbours are zero).  Point (i,j,k) is at index
 * (i*ny + j)*nz + k.  work supplies 3*n doubles of scratch.
 * Returns r.r of the final residual.
 *
 * SysV AMD64: rdi=nx rsi=ny rdx=nz rcx=iters r8=b r9=x, work on stack.
 * AVX/AVX2 only, no AVX-512, no external calls.
 */

        .text
        .globl  cg
        .type   cg, @function

/* ---- frame slots, all inside the subq-allocated area below %rbp ----
 * Layout: push rbp; mov rsp,rbp; push rbx,r12..r15 (5 pushes -> 40 bytes);
 * then subq $200.  So the saved registers occupy -8(%rbp)..-40(%rbp)
 * and our slots must start at -48(%rbp) or lower.  The incoming
 * `work` argument stays at 16(%rbp).                                  */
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

/* =================================================================
 *  APPLY <sfx> :  dst = A * src   (src = S_ASRC, dst = S_ADST)
 *
 *  Registers inside the macro:
 *    r12 = i, r13 = j, rdi = k
 *    r8  = &src[(i*ny+j)*nz]  (centre row),  r9 = &dst[...]
 *    r10 = j-1 row ptr or 0,  r11 = j+1 row ptr or 0
 *    r14 = i-1 row ptr or 0,  r15 = i+1 row ptr or 0
 *    rcx = nz, rbx = ny*nz*8, rsi/rax scratch
 * ================================================================= */
        .macro  APPLY sfx

        movq    S_NX, %rax
        testq   %rax, %rax
        jle     Lap_end\sfx

        movq    S_NZ, %rcx              /* nz, kept throughout */
        movq    S_NYNZ, %rbx
        shlq    $3, %rbx                /* ny*nz*8 : byte stride in i */

        xorq    %r12, %r12              /* i = 0 */
Lap_i\sfx:
        xorq    %r13, %r13              /* j = 0 */
Lap_j\sfx:
        /* base index = (i*ny + j)*nz */
        movq    %r12, %rax
        imulq   S_NY, %rax
        addq    %r13, %rax
        imulq   %rcx, %rax

        movq    S_ASRC, %r8
        leaq    (%r8,%rax,8), %r8
        movq    S_ADST, %r9
        leaq    (%r9,%rax,8), %r9

        /* j-1 row pointer (0 if absent) */
        xorq    %r10, %r10
        testq   %r13, %r13
        jz      Lap_jm\sfx
        movq    %rcx, %r10
        shlq    $3, %r10
        movq    %r8, %rsi
        subq    %r10, %rsi
        movq    %rsi, %r10
Lap_jm\sfx:
        /* j+1 row pointer */
        xorq    %r11, %r11
        leaq    1(%r13), %rsi
        cmpq    S_NY, %rsi
        jge     Lap_jp\sfx
        movq    %rcx, %r11
        shlq    $3, %r11
        addq    %r8, %r11
Lap_jp\sfx:
        /* i-1 row pointer */
        xorq    %r14, %r14
        testq   %r12, %r12
        jz      Lap_im\sfx
        movq    %r8, %r14
        subq    %rbx, %r14
Lap_im\sfx:
        /* i+1 row pointer */
        xorq    %r15, %r15
        leaq    1(%r12), %rsi
        cmpq    S_NX, %rsi
        jge     Lap_ip\sfx
        movq    %r8, %r15
        addq    %rbx, %r15
Lap_ip\sfx:

/* ---- k = 0 : no k-1 neighbour ---- */
        vmovsd  (%r8), %xmm0
        vmulsd  Lsix\sfx(%rip), %xmm0, %xmm0
        testq   %r10, %r10
        jz      Lap0a\sfx
        vsubsd  (%r10), %xmm0, %xmm0
Lap0a\sfx:
        testq   %r11, %r11
        jz      Lap0b\sfx
        vsubsd  (%r11), %xmm0, %xmm0
Lap0b\sfx:
        testq   %r14, %r14
        jz      Lap0c\sfx
        vsubsd  (%r14), %xmm0, %xmm0
Lap0c\sfx:
        testq   %r15, %r15
        jz      Lap0d\sfx
        vsubsd  (%r15), %xmm0, %xmm0
Lap0d\sfx:
        cmpq    $1, %rcx
        jle     Lap0e\sfx
        vsubsd  8(%r8), %xmm0, %xmm0    /* k+1 exists */
Lap0e\sfx:
        vmovsd  %xmm0, (%r9)

        cmpq    $1, %rcx
        jle     Lap_jnext\sfx           /* nz == 1 : row finished */

        movq    $1, %rdi                /* k = 1 */
        movq    %rcx, %rsi
        decq    %rsi                    /* last = nz - 1 */

/* ---- interior, 4 lanes at a time while k+4 <= last ---- */
Lap_v\sfx:
        leaq    4(%rdi), %rax
        cmpq    %rsi, %rax
        jg      Lap_s\sfx

        vmovupd (%r8,%rdi,8), %ymm0
        vmulpd  Lsixv\sfx(%rip), %ymm0, %ymm0
        vmovupd -8(%r8,%rdi,8), %ymm1
        vsubpd  %ymm1, %ymm0, %ymm0
        vmovupd 8(%r8,%rdi,8), %ymm1
        vsubpd  %ymm1, %ymm0, %ymm0
        testq   %r10, %r10
        jz      Lap_va\sfx
        vmovupd (%r10,%rdi,8), %ymm1
        vsubpd  %ymm1, %ymm0, %ymm0
Lap_va\sfx:
        testq   %r11, %r11
        jz      Lap_vb\sfx
        vmovupd (%r11,%rdi,8), %ymm1
        vsubpd  %ymm1, %ymm0, %ymm0
Lap_vb\sfx:
        testq   %r14, %r14
        jz      Lap_vc\sfx
        vmovupd (%r14,%rdi,8), %ymm1
        vsubpd  %ymm1, %ymm0, %ymm0
Lap_vc\sfx:
        testq   %r15, %r15
        jz      Lap_vd\sfx
        vmovupd (%r15,%rdi,8), %ymm1
        vsubpd  %ymm1, %ymm0, %ymm0
Lap_vd\sfx:
        vmovupd %ymm0, (%r9,%rdi,8)
        addq    $4, %rdi
        jmp     Lap_v\sfx

/* ---- scalar interior remainder: k < last ---- */
Lap_s\sfx:
        cmpq    %rsi, %rdi
        jge     Lap_last\sfx
        vmovsd  (%r8,%rdi,8), %xmm0
        vmulsd  Lsix\sfx(%rip), %xmm0, %xmm0
        vsubsd  -8(%r8,%rdi,8), %xmm0, %xmm0
        vsubsd  8(%r8,%rdi,8), %xmm0, %xmm0
        testq   %r10, %r10
        jz      Lap_sa\sfx
        vsubsd  (%r10,%rdi,8), %xmm0, %xmm0
Lap_sa\sfx:
        testq   %r11, %r11
        jz      Lap_sb\sfx
        vsubsd  (%r11,%rdi,8), %xmm0, %xmm0
Lap_sb\sfx:
        testq   %r14, %r14
        jz      Lap_sc\sfx
        vsubsd  (%r14,%rdi,8), %xmm0, %xmm0
Lap_sc\sfx:
        testq   %r15, %r15
        jz      Lap_sd\sfx
        vsubsd  (%r15,%rdi,8), %xmm0, %xmm0
Lap_sd\sfx:
        vmovsd  %xmm0, (%r9,%rdi,8)
        incq    %rdi
        jmp     Lap_s\sfx

/* ---- k = nz-1 : no k+1 neighbour (nz >= 2, so k-1 exists) ---- */
Lap_last\sfx:
        vmovsd  (%r8,%rdi,8), %xmm0
        vmulsd  Lsix\sfx(%rip), %xmm0, %xmm0
        vsubsd  -8(%r8,%rdi,8), %xmm0, %xmm0
        testq   %r10, %r10
        jz      Lap_la\sfx
        vsubsd  (%r10,%rdi,8), %xmm0, %xmm0
Lap_la\sfx:
        testq   %r11, %r11
        jz      Lap_lb\sfx
        vsubsd  (%r11,%rdi,8), %xmm0, %xmm0
Lap_lb\sfx:
        testq   %r14, %r14
        jz      Lap_lc\sfx
        vsubsd  (%r14,%rdi,8), %xmm0, %xmm0
Lap_lc\sfx:
        testq   %r15, %r15
        jz      Lap_ld\sfx
        vsubsd  (%r15,%rdi,8), %xmm0, %xmm0
Lap_ld\sfx:
        vmovsd  %xmm0, (%r9,%rdi,8)

Lap_jnext\sfx:
        incq    %r13
        cmpq    S_NY, %r13
        jl      Lap_j\sfx
        incq    %r12
        cmpq    S_NX, %r12
        jl      Lap_i\sfx
Lap_end\sfx:
        .endm

/* ================================================================= */
cg:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx                    /* -8(%rbp)  */
        pushq   %r12                    /* -16(%rbp) */
        pushq   %r13                    /* -24(%rbp) */
        pushq   %r14                    /* -32(%rbp) */
        pushq   %r15                    /* -40(%rbp) */
        subq    $200, %rsp              /* slots start at -48(%rbp) */

        movq    %rdi, S_NX
        movq    %rsi, S_NY
        movq    %rdx, S_NZ
        movq    %rcx, S_ITERS
        movq    %r8,  S_B
        movq    %r9,  S_X

        movq    %rsi, %rax
        imulq   %rdx, %rax              /* ny*nz */
        movq    %rax, S_NYNZ
        imulq   %rdi, %rax              /* n = nx*ny*nz */
        movq    %rax, S_N

        movq    16(%rbp), %r10          /* work */
        movq    %r10, S_R
        leaq    (%r10,%rax,8), %r11
        movq    %r11, S_P
        leaq    (%r11,%rax,8), %r11
        movq    %r11, S_AP

        /* ap = A x */
        movq    S_X, %rax
        movq    %rax, S_ASRC
        movq    S_AP, %rax
        movq    %rax, S_ADST
        APPLY   _a

        /* r = b - ap ;  p = r ;  rr = r.r */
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

        /* ap = A p */
        movq    S_P, %rax
        movq    %rax, S_ASRC
        movq    S_AP, %rax
        movq    %rax, S_ADST
        APPLY   _b

        /* pap = p . ap */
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

        /* x += alpha*p ; r -= alpha*ap ; rr_new = r.r */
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
        vdivsd  %xmm5, %xmm4, %xmm6     /* beta = rr_new / rr */
        vmovsd  %xmm4, S_RR
        vbroadcastsd %xmm6, %ymm7

        /* p = r + beta*p */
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
        addq    $200, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   cg, .-cg

        .section .rodata
        .align  32
Lsix_a:
        .double 6.0
        .align  32
Lsixv_a:
        .double 6.0, 6.0, 6.0, 6.0
        .align  32
Lsix_b:
        .double 6.0
        .align  32
Lsixv_b:
        .double 6.0, 6.0, 6.0, 6.0

        .section .note.GNU-stack,"",@progbits
