/*
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * Unpreconditioned conjugate gradient for the 3D 7-point Laplacian:
 *     (Au)[i,j,k] = 6u[i,j,k] - u at the (up to 6) face neighbours,
 * neighbours outside the grid are zero.
 *
 * Grid point (i,j,k) is at index (i*ny + j)*nz + k.
 * work is scratch:  r = work[0..n), p = work[n..2n), q = work[2n..3n),
 * with n = nx*ny*nz.
 *
 * Register map inside cg:
 *   %rbx = n, %rbp = iterations left,
 *   %r12 = r, %r13 = x, %r14 = p, %r15 = q.
 *
 * GNU assembler, AT&T syntax, System V AMD64.
 */
        .section .rodata
        .align 32
.Lsixc:
        .double 6.0, 6.0, 6.0, 6.0

        .text
        .globl  cg
        .type   cg, @function
        .p2align 4

/* stack frame offsets (relative to %rsp inside cg) */
        .set    L_DNZ,  0               /* nz*8       : j/k row-stride, bytes */
        .set    L_DNYZ, 8               /* ny*nz*8    : i row-stride, bytes   */
        .set    L_NX,   16
        .set    L_NY,   24
        .set    L_RR,   48              /* current r.r                        */
        .set    L_I,    56              /* matvec i counter                   */
        .set    L_NZ,   64
        .set    L_B,    72              /* b pointer                          */

/* DOT: xmm0 = (*%rdi) . (*%rsi),      length n lives in %rbx.
 * clobbers rax, rcx, rdx, ymm0-ymm2.                               */
.macro DOT
        movq    %rbx, %rdx
        shlq    $3, %rdx                /* total bytes            */
        movq    %rbx, %rax
        andq    $-4, %rax
        shlq    $3, %rax                /* bytes of whole 4-blocks */
        vxorps  %ymm2, %ymm2, %ymm2
        xorl    %ecx, %ecx
.Ldot_v\@:
        cmpq    %rax, %rcx
        jae     .Ldot_r\@
        vmovupd (%rdi,%rcx), %ymm0
        vmovupd (%rsi,%rcx), %ymm1
        vmulpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm2, %ymm2
        addq    $32, %rcx
        jmp     .Ldot_v\@
.Ldot_r\@:
        vextractf128 $1, %ymm2, %xmm0
        vaddpd  %xmm0, %xmm2, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0
.Ldot_t\@:
        cmpq    %rdx, %rax
        jae     .Ldot_d\@
        vmovsd  (%rdi,%rax), %xmm1
        vmovsd  (%rsi,%rax), %xmm2
        vmulsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $8, %rax
        jmp     .Ldot_t\@
.Ldot_d\@:
.endm

/* MATVEC: (%rsi) = A * (%rdi); clobbers rax,rcx,rdx,rdi,rsi,r8-r11,
 * ymm0,ymm1,ymm6,ymm9-ymm12.                                       */
.macro MATVEC
        vmovupd .Lsixc(%rip), %ymm6
        movq    %rdi, %r8               /* rb : current src row  */
        movq    %rsi, %r9               /* ob : current dst row  */
        movq    $0, L_I(%rsp)
.Lmv_i\@:
        xorl    %ecx, %ecx              /* j = 0 */
.Lmv_j\@:
        /* boundary masks: all-ones where the neighbour exists, else 0 */
        xorl    %eax, %eax
        cmpq    $0, L_I(%rsp)
        setne   %al
        negq    %rax                    /* i > 0    */
        vmovq   %rax, %xmm9
        vpbroadcastq %xmm9, %ymm9

        xorl    %eax, %eax
        movq    L_I(%rsp), %rdx
        leaq    1(%rdx), %rdx
        cmpq    L_NX(%rsp), %rdx
        setl    %al
        negq    %rax                    /* i+1 < nx */
        vmovq   %rax, %xmm10
        vpbroadcastq %xmm10, %ymm10

        xorl    %eax, %eax
        testq   %rcx, %rcx
        setne   %al
        negq    %rax                    /* j > 0    */
        vmovq   %rax, %xmm11
        vpbroadcastq %xmm11, %ymm11

        xorl    %eax, %eax
        leaq    1(%rcx), %rdx
        cmpq    L_NY(%rsp), %rdx
        setl    %al
        negq    %rax                    /* j+1 < ny */
        vmovq   %rax, %xmm12
        vpbroadcastq %xmm12, %ymm12

        /* neighbour row bases, clamped to rb (masked out if boundary) */
        movq    L_DNYZ(%rsp), %rax
        movq    %r8, %rdi
        subq    %rax, %rdi
        cmpq    $0, L_I(%rsp)
        cmove   %r8, %rdi               /* row i-1 */
        movq    L_DNYZ(%rsp), %rax
        movq    %r8, %rsi
        addq    %rax, %rsi
        movq    L_I(%rsp), %rax
        leaq    1(%rax), %rax
        cmpq    L_NX(%rsp), %rax
        cmove   %r8, %rsi               /* row i+1 */
        movq    L_DNZ(%rsp), %rax
        movq    %r8, %r10
        subq    %rax, %r10
        testq   %rcx, %rcx
        cmove   %r8, %r10               /* row j-1 */
        movq    L_DNZ(%rsp), %rax
        movq    %r8, %r11
        addq    %rax, %r11
        leaq    1(%rcx), %rax
        cmpq    L_NY(%rsp), %rax
        cmove   %r8, %r11               /* row j+1 */

        /* k == 0 (no k-1 neighbour) */
        vmovsd  (%r8), %xmm0
        vmulsd  %xmm6, %xmm0, %xmm0
        vmovsd  (%rdi), %xmm1
        vandpd  %xmm9, %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  (%rsi), %xmm1
        vandpd  %xmm10, %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  (%r10), %xmm1
        vandpd  %xmm11, %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  (%r11), %xmm1
        vandpd  %xmm12, %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        cmpq    $1, L_NZ(%rsp)
        jle     .Lmv_k0\@
        vsubsd  8(%r8), %xmm0, %xmm0
.Lmv_k0\@:
        vmovsd  %xmm0, (%r9)

        /* interior k, 4-wide: k = 1 .. while k+3 <= nz-2 */
        cmpq    $6, L_NZ(%rsp)
        jge     .Lmv_ve\@
        movq    $8, %rax
        jmp     .Lmv_sc\@
.Lmv_ve\@:
        movq    L_NZ(%rsp), %rax
        subq    $2, %rax
        shrq    $2, %rax
        movq    %rax, %rdx
        movq    $8, %rax                /* kk = byte offset of k=1 */
.Lmv_vl\@:
        vmovupd (%r8,%rax), %ymm0
        vmulpd  %ymm6, %ymm0, %ymm0
        vmovupd (%rdi,%rax), %ymm1
        vandpd  %ymm9, %ymm1, %ymm1
        vsubpd  %ymm1, %ymm0, %ymm0
        vmovupd (%rsi,%rax), %ymm1
        vandpd  %ymm10, %ymm1, %ymm1
        vsubpd  %ymm1, %ymm0, %ymm0
        vmovupd (%r10,%rax), %ymm1
        vandpd  %ymm11, %ymm1, %ymm1
        vsubpd  %ymm1, %ymm0, %ymm0
        vmovupd (%r11,%rax), %ymm1
        vandpd  %ymm12, %ymm1, %ymm1
        vsubpd  %ymm1, %ymm0, %ymm0
        vsubpd  -8(%r8,%rax), %ymm0, %ymm0
        vsubpd  8(%r8,%rax), %ymm0, %ymm0
        vmovupd %ymm0, (%r9,%rax)
        addq    $32, %rax
        decq    %rdx
        jnz     .Lmv_vl\@
.Lmv_sc\@:
        movq    L_DNZ(%rsp), %rdx
        subq    $8, %rdx                /* kk of last element (k = nz-1) */
.Lmv_sl\@:
        cmpq    %rdx, %rax
        ja      .Lmv_re\@
        vmovsd  (%r8,%rax), %xmm0
        vmulsd  %xmm6, %xmm0, %xmm0
        vmovsd  (%rdi,%rax), %xmm1
        vandpd  %xmm9, %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  (%rsi,%rax), %xmm1
        vandpd  %xmm10, %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  (%r10,%rax), %xmm1
        vandpd  %xmm11, %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  (%r11,%rax), %xmm1
        vandpd  %xmm12, %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vsubsd  -8(%r8,%rax), %xmm0, %xmm0
        cmpq    %rdx, %rax
        je      .Lmv_st\@               /* k == nz-1: no k+1 neighbour */
        vsubsd  8(%r8,%rax), %xmm0, %xmm0
.Lmv_st\@:
        vmovsd  %xmm0, (%r9,%rax)
        addq    $8, %rax
        jmp     .Lmv_sl\@
.Lmv_re\@:
        movq    L_DNZ(%rsp), %rax
        addq    %rax, %r8
        addq    %rax, %r9
        incq    %rcx
        cmpq    L_NY(%rsp), %rcx
        jl      .Lmv_j\@
        movq    L_I(%rsp), %rax
        incq    %rax
        movq    %rax, L_I(%rsp)
        cmpq    L_NX(%rsp), %rax
        jl      .Lmv_i\@
.endm

cg:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        movq    56(%rsp), %r12          /* work (7th argument) */
        subq    $104, %rsp

        movq    %rcx, %rbp              /* iters */
        movq    %r9,  %r13              /* x */
        movq    %r8,  L_B(%rsp)         /* b */
        movq    %rdx, L_NZ(%rsp)
        movq    %rdx, %rax
        shlq    $3, %rax
        movq    %rax, L_DNZ(%rsp)
        movq    %rdi, L_NX(%rsp)
        movq    %rsi, L_NY(%rsp)
        movq    %rsi, %rax
        imulq   %rdx, %rax
        shlq    $3, %rax
        movq    %rax, L_DNYZ(%rsp)
        movq    %rdi, %rax
        imulq   %rsi, %rax
        imulq   %rdx, %rax              /* n = nx*ny*nz */
        movq    %rax, %rbx
        leaq    (%r12,%rbx,8), %r14     /* p = work + n   */
        leaq    (%r14,%rbx,8), %r15     /* q = work + 2n  */

        /* ---- r = b - A x ---- */
        movq    %r13, %rdi              /* src = x */
        movq    %r15, %rsi              /* dst = q */
        MATVEC
        movq    L_B(%rsp), %rdi
        movq    %rbx, %rcx
        shrq    $2, %rcx
        jz      .Lres_t
        xorl    %eax, %eax
.Lres_v:
        vmovupd (%rdi,%rax), %ymm0      /* b  */
        vsubpd  (%r15,%rax), %ymm0, %ymm0   /* - q */
        vmovupd %ymm0, (%r12,%rax)
        addq    $32, %rax
        decq    %rcx
        jnz     .Lres_v
.Lres_t:
        movq    %rbx, %rax
        andq    $-4, %rax
        shlq    $3, %rax
        movq    %rbx, %rdx
        shlq    $3, %rdx
.Lres_s:
        cmpq    %rdx, %rax
        jae     .Lres_d
        vmovsd  (%rdi,%rax), %xmm0
        vsubsd  (%r15,%rax), %xmm0, %xmm0
        vmovsd  %xmm0, (%r12,%rax)
        addq    $8, %rax
        jmp     .Lres_s
.Lres_d:

        /* ---- p = r ---- */
        movq    %rbx, %rcx
        shrq    $2, %rcx
        jz      .Lpcp_t
        xorl    %eax, %eax
.Lpcp_v:
        vmovupd (%r12,%rax), %ymm0
        vmovupd %ymm0, (%r14,%rax)
        addq    $32, %rax
        decq    %rcx
        jnz     .Lpcp_v
.Lpcp_t:
        movq    %rbx, %rax
        andq    $-4, %rax
        shlq    $3, %rax
        movq    %rbx, %rdx
        shlq    $3, %rdx
.Lpcp_s:
        cmpq    %rdx, %rax
        jae     .Lpcp_d
        vmovsd  (%r12,%rax), %xmm0
        vmovsd  %xmm0, (%r14,%rax)
        addq    $8, %rax
        jmp     .Lpcp_s
.Lpcp_d:

        /* ---- rr = r.r ---- */
        movq    %r12, %rdi
        movq    %r12, %rsi
        DOT
        vmovsd  %xmm0, L_RR(%rsp)

        vxorpd  %xmm5, %xmm5, %xmm5
        vucomisd L_RR(%rsp), %xmm5
        je      .Ldone                  /* already converged */
        testq   %rbp, %rbp
        jz      .Ldone                  /* iters == 0 */

        /* ---- CG iterations ---- */
.Liter:
        movq    %r14, %rdi              /* q = A p */
        movq    %r15, %rsi
        MATVEC
        movq    %r14, %rdi              /* pAp = p.q */
        movq    %r15, %rsi
        DOT
        vmovsd  L_RR(%rsp), %xmm1       /* alpha = rr / pAp */
        vdivsd  %xmm0, %xmm1, %xmm0
        vbroadcastsd %xmm0, %ymm7

        movq    %rbx, %rcx              /* x += alpha*p ; r -= alpha*q */
        shrq    $2, %rcx
        jz      .Laxp_t
        xorl    %eax, %eax
.Laxp_v:
        vmovupd (%r14,%rax), %ymm0      /* p   */
        vmulpd  %ymm7, %ymm0, %ymm0     /* a*p */
        vaddpd  (%r13,%rax), %ymm0, %ymm0
        vmovupd %ymm0, (%r13,%rax)
        vmovupd (%r15,%rax), %ymm1      /* q   */
        vmulpd  %ymm7, %ymm1, %ymm1     /* a*q */
        vmovupd (%r12,%rax), %ymm2      /* r   */
        vsubpd  %ymm1, %ymm2, %ymm2     /* r - a*q */
        vmovupd %ymm2, (%r12,%rax)
        addq    $32, %rax
        decq    %rcx
        jnz     .Laxp_v
.Laxp_t:
        movq    %rbx, %rax
        andq    $-4, %rax
        shlq    $3, %rax
        movq    %rbx, %rdx
        shlq    $3, %rdx
.Laxp_s:
        cmpq    %rdx, %rax
        jae     .Laxp_d
        vmovsd  (%r14,%rax), %xmm0
        vmulsd  %xmm7, %xmm0, %xmm0
        vaddsd  (%r13,%rax), %xmm0, %xmm0
        vmovsd  %xmm0, (%r13,%rax)
        vmovsd  (%r15,%rax), %xmm0
        vmulsd  %xmm7, %xmm0, %xmm0
        vmovsd  (%r12,%rax), %xmm1
        vsubsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%r12,%rax)
        addq    $8, %rax
        jmp     .Laxp_s
.Laxp_d:

        movq    %r12, %rdi              /* rr' = r.r */
        movq    %r12, %rsi
        DOT
        vdivsd  L_RR(%rsp), %xmm0, %xmm1    /* beta = rr' / rr */
        vmovsd  %xmm0, L_RR(%rsp)           /* rr = rr'        */
        vbroadcastsd %xmm1, %ymm7

        movq    %rbx, %rcx              /* p = r + beta*p */
        shrq    $2, %rcx
        jz      .Lpv_t
        xorl    %eax, %eax
.Lpv_v:
        vmovupd (%r14,%rax), %ymm1
        vmulpd  %ymm7, %ymm1, %ymm1
        vaddpd  (%r12,%rax), %ymm1, %ymm1
        vmovupd %ymm1, (%r14,%rax)
        addq    $32, %rax
        decq    %rcx
        jnz     .Lpv_v
.Lpv_t:
        movq    %rbx, %rax
        andq    $-4, %rax
        shlq    $3, %rax
        movq    %rbx, %rdx
        shlq    $3, %rdx
.Lpv_s:
        cmpq    %rdx, %rax
        jae     .Lpv_d
        vmovsd  (%r14,%rax), %xmm1
        vmulsd  %xmm7, %xmm1, %xmm1
        vaddsd  (%r12,%rax), %xmm1, %xmm1
        vmovsd  %xmm1, (%r14,%rax)
        addq    $8, %rax
        jmp     .Lpv_s
.Lpv_d:
        vucomisd L_RR(%rsp), %xmm5
        je      .Ldone                  /* residual is exactly zero */

        decq    %rbp
        jnz     .Liter

.Ldone:
        vzeroupper
        vmovsd  L_RR(%rsp), %xmm0
        addq    $104, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   cg, .-cg

        .section .note.GNU-stack,"",@progbits
