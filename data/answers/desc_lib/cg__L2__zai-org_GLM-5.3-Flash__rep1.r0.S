/*
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * iters steps of the conjugate gradient method for A x = b, where A is the
 * 7-point Laplacian on an nx x ny x nz grid with zero Dirichlet boundary
 * conditions.  Grid point (i,j,k) is at index (i*ny + j)*nz + k.
 *
 * work layout (n = nx*ny*nz):
 *     [0,   n)   r   : residual
 *     [n,   2n)  p   : search direction
 *     [2n,  3n)  Ap  : A * p
 *
 * GNU assembler, AT&T syntax, System V AMD64.  Uses AVX/AVX2.
 */

        .text
        .p2align 4
        .globl  cg
        .type   cg, @function

/* Stack frame slot offsets (rsp-relative inside cg, after prologue). */
        .set    S_IT, 0                 /* iterations remaining */
        .set    S_N,  16                /* n  = nx*ny*nz        */
        .set    S_Y,  24                /* Y  = ny*nz           */
        .set    S_YB, 32                /* Y*8 bytes            */
        .set    S_ZB, 40                /* nz*8 bytes           */
        .set    S_NX, 48
        .set    S_NY, 56
        .set    S_NZ, 64

/*
 * APPLY_A dst, src :  dst := A * src     (each is a pointer to n doubles)
 *
 * A is applied as six contiguous-range passes over the flat index t:
 *   pass 0: dst[t]  = 6*src[t]               t in [0, n)
 *   pass 1: dst[t] -= src[t-Y]               t in [Y, n)              (i-1)
 *   pass 2: dst[t] -= src[t+Y]               t in [0, n-Y)            (i+1)
 *   pass 3: dst[t] -= src[t-Z]               t in [iY+Z, (i+1)Y), per plane (j-1)
 *   pass 4: dst[t] -= src[t+Z]               t in [iY, iY+Y-Z),   per plane (j+1)
 *   pass 5: dst[t] -= src[t-1]               t in [b+1, b+Z),     per row (k-1)
 *   pass 6: dst[t] -= src[t+1]               t in [b, b+Z-1),     per row (k+1)
 * where Y = ny*nz, Z = nz, b = (i*ny+j)*nz.  Empty ranges are skipped, which
 * correctly implements the zero (Neumann-free, Dirichlet) boundary.
 *
 * Clobbers: rax rcx rdx rsi rdi r11 r12 r14 r15, xmm0/ymm0, xmm1/ymm1
 * Preserves: rbx rbp r8 r9 r10
 */
        .macro  APPLY_A dst, src
        mov     \dst, %r12
        mov     \src, %r15
        vbroadcastsd .Lsix(%rip), %ymm1

        /* pass 0: dst = 6*src */
        mov     S_N(%rsp), %rcx
        mov     %rcx, %rdx
        and     $3, %rcx                /* scalar remainder */
        shr     $2, %rdx                /* 4-wide iterations */
        mov     %r12, %rdi
        mov     %r15, %rsi
        test    %rdx, %rdx
        jz      .Lma0s\@
.Lma0v\@:
        vmovupd (%rsi), %ymm0
        vmulpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%rdi)
        add     $32, %rdi
        add     $32, %rsi
        dec     %rdx
        jnz     .Lma0v\@
.Lma0s\@:
        test    %rcx, %rcx
        jz      .Lma0d\@
.Lma0r\@:
        vmovsd  (%rsi), %xmm0
        vmulsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi)
        add     $8, %rdi
        add     $8, %rsi
        dec     %rcx
        jnz     .Lma0r\@
.Lma0d\@:

        /* pass 1: dst[t] -= src[t-Y] for t in [Y, n) */
        mov     S_N(%rsp), %rdx
        sub     S_Y(%rsp), %rdx
        jz      .Lma1d\@
        mov     %rdx, %rcx
        and     $3, %rcx
        shr     $2, %rdx
        mov     %r12, %rdi
        add     S_YB(%rsp), %rdi
        mov     %r15, %rsi
        test    %rdx, %rdx
        jz      .Lma1s\@
.Lma1v\@:
        vmovupd (%rdi), %ymm0
        vsubpd  (%rsi), %ymm0, %ymm0
        vmovupd %ymm0, (%rdi)
        add     $32, %rdi
        add     $32, %rsi
        dec     %rdx
        jnz     .Lma1v\@
.Lma1s\@:
        test    %rcx, %rcx
        jz      .Lma1d\@
.Lma1r\@:
        vmovsd  (%rdi), %xmm0
        vsubsd  (%rsi), %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi)
        add     $8, %rdi
        add     $8, %rsi
        dec     %rcx
        jnz     .Lma1r\@
.Lma1d\@:

        /* pass 2: dst[t] -= src[t+Y] for t in [0, n-Y) */
        mov     S_N(%rsp), %rdx
        sub     S_Y(%rsp), %rdx
        jz      .Lma2d\@
        mov     %rdx, %rcx
        and     $3, %rcx
        shr     $2, %rdx
        mov     %r12, %rdi
        mov     %r15, %rsi
        add     S_YB(%rsp), %rsi
        test    %rdx, %rdx
        jz      .Lma2s\@
.Lma2v\@:
        vmovupd (%rdi), %ymm0
        vsubpd  (%rsi), %ymm0, %ymm0
        vmovupd %ymm0, (%rdi)
        add     $32, %rdi
        add     $32, %rsi
        dec     %rdx
        jnz     .Lma2v\@
.Lma2s\@:
        test    %rcx, %rcx
        jz      .Lma2d\@
.Lma2r\@:
        vmovsd  (%rdi), %xmm0
        vsubsd  (%rsi), %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi)
        add     $8, %rdi
        add     $8, %rsi
        dec     %rcx
        jnz     .Lma2r\@
.Lma2d\@:

        /* pass 3: per plane, dst[t] -= src[t-Z] for t in [iY+Z, (i+1)Y) */
        mov     S_Y(%rsp), %rdx
        sub     S_NZ(%rsp), %rdx
        jz      .Lma3d\@
        mov     %rdx, %r11              /* chunk length (elements) */
        mov     S_NX(%rsp), %r14        /* number of planes */
        mov     %r12, %rdi
        add     S_ZB(%rsp), %rdi
        mov     %r15, %rsi
.Lma3row\@:
        mov     %r11, %rdx
        mov     %rdx, %rcx
        and     $3, %rcx
        shr     $2, %rdx
        test    %rdx, %rdx
        jz      .Lma3s\@
.Lma3v\@:
        vmovupd (%rdi), %ymm0
        vsubpd  (%rsi), %ymm0, %ymm0
        vmovupd %ymm0, (%rdi)
        add     $32, %rdi
        add     $32, %rsi
        dec     %rdx
        jnz     .Lma3v\@
.Lma3s\@:
        test    %rcx, %rcx
        jz      .Lma3n\@
.Lma3r\@:
        vmovsd  (%rdi), %xmm0
        vsubsd  (%rsi), %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi)
        add     $8, %rdi
        add     $8, %rsi
        dec     %rcx
        jnz     .Lma3r\@
.Lma3n\@:
        add     S_ZB(%rsp), %rdi
        add     S_ZB(%rsp), %rsi
        dec     %r14
        jnz     .Lma3row\@
.Lma3d\@:

        /* pass 4: per plane, dst[t] -= src[t+Z] for t in [iY, iY+Y-Z) */
        mov     S_Y(%rsp), %rdx
        sub     S_NZ(%rsp), %rdx
        jz      .Lma4d\@
        mov     %rdx, %r11
        mov     S_NX(%rsp), %r14
        mov     %r12, %rdi
        mov     %r15, %rsi
        add     S_ZB(%rsp), %rsi
.Lma4row\@:
        mov     %r11, %rdx
        mov     %rdx, %rcx
        and     $3, %rcx
        shr     $2, %rdx
        test    %rdx, %rdx
        jz      .Lma4s\@
.Lma4v\@:
        vmovupd (%rdi), %ymm0
        vsubpd  (%rsi), %ymm0, %ymm0
        vmovupd %ymm0, (%rdi)
        add     $32, %rdi
        add     $32, %rsi
        dec     %rdx
        jnz     .Lma4v\@
.Lma4s\@:
        test    %rcx, %rcx
        jz      .Lma4n\@
.Lma4r\@:
        vmovsd  (%rdi), %xmm0
        vsubsd  (%rsi), %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi)
        add     $8, %rdi
        add     $8, %rsi
        dec     %rcx
        jnz     .Lma4r\@
.Lma4n\@:
        add     S_ZB(%rsp), %rdi
        add     S_ZB(%rsp), %rsi
        dec     %r14
        jnz     .Lma4row\@
.Lma4d\@:

        /* pass 5: per row, dst[t] -= src[t-1] for t in [b+1, b+Z) */
        mov     S_NZ(%rsp), %r11
        dec     %r11
        jz      .Lma5d\@
        mov     S_NX(%rsp), %rax
        imul    S_NY(%rsp), %rax        /* rows = nx*ny */
        lea     8(%r12), %rdi
        mov     %r15, %rsi
.Lma5row\@:
        mov     %r11, %rdx
        mov     %rdx, %rcx
        and     $3, %rcx
        shr     $2, %rdx
        test    %rdx, %rdx
        jz      .Lma5s\@
.Lma5v\@:
        vmovupd (%rdi), %ymm0
        vsubpd  (%rsi), %ymm0, %ymm0
        vmovupd %ymm0, (%rdi)
        add     $32, %rdi
        add     $32, %rsi
        dec     %rdx
        jnz     .Lma5v\@
.Lma5s\@:
        test    %rcx, %rcx
        jz      .Lma5n\@
.Lma5r\@:
        vmovsd  (%rdi), %xmm0
        vsubsd  (%rsi), %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi)
        add     $8, %rdi
        add     $8, %rsi
        dec     %rcx
        jnz     .Lma5r\@
.Lma5n\@:
        add     $8, %rdi
        add     $8, %rsi
        dec     %rax
        jnz     .Lma5row\@
.Lma5d\@:

        /* pass 6: per row, dst[t] -= src[t+1] for t in [b, b+Z-1) */
        mov     S_NZ(%rsp), %r11
        dec     %r11
        jz      .Lma6d\@
        mov     S_NX(%rsp), %rax
        imul    S_NY(%rsp), %rax
        mov     %r12, %rdi
        lea     8(%r15), %rsi
.Lma6row\@:
        mov     %r11, %rdx
        mov     %rdx, %rcx
        and     $3, %rcx
        shr     $2, %rdx
        test    %rdx, %rdx
        jz      .Lma6s\@
.Lma6v\@:
        vmovupd (%rdi), %ymm0
        vsubpd  (%rsi), %ymm0, %ymm0
        vmovupd %ymm0, (%rdi)
        add     $32, %rdi
        add     $32, %rsi
        dec     %rdx
        jnz     .Lma6v\@
.Lma6s\@:
        test    %rcx, %rcx
        jz      .Lma6n\@
.Lma6r\@:
        vmovsd  (%rdi), %xmm0
        vsubsd  (%rsi), %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi)
        add     $8, %rdi
        add     $8, %rsi
        dec     %rcx
        jnz     .Lma6r\@
.Lma6n\@:
        add     $8, %rdi
        add     $8, %rsi
        dec     %rax
        jnz     .Lma6row\@
.Lma6d\@:
        .endm

/*
 * DOT a, b :  xmm0 = a . b   (dot product over n doubles)
 * Clobbers: rdi rsi rdx rcx, xmm0/ymm0, xmm1
 */
        .macro  DOT a, b
        mov     \a, %rdi
        mov     \b, %rsi
        mov     S_N(%rsp), %rdx
        mov     %rdx, %rcx
        and     $3, %rcx
        shr     $2, %rdx
        vxorpd  %ymm0, %ymm0, %ymm0
        test    %rdx, %rdx
        jz      .Lds\@
.Ldv\@:
        vmovupd (%rdi), %ymm1
        vmulpd  (%rsi), %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        add     $32, %rdi
        add     $32, %rsi
        dec     %rdx
        jnz     .Ldv\@
.Lds\@:
        test    %rcx, %rcx
        jz      .Ldd\@
.Ldr\@:
        vmovsd  (%rdi), %xmm1
        vmulsd  (%rsi), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        add     $8, %rdi
        add     $8, %rsi
        dec     %rcx
        jnz     .Ldr\@
.Ldd\@:
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0
        .endm

/*
 * Register usage in cg:
 *   r8  = b   r9  = x   r10 = r (work)   rbx = p   rbp = Ap
 *   xmm8 = current r.r   xmm9 = p.(Ap)   xmm10 = new r.r
 *   xmm11 = beta   xmm14 = alpha
 */
cg:
        /* work is the 7th argument, at 8(%rsp) on entry */
        mov     8(%rsp), %r10
        push    %rbp
        push    %rbx
        push    %r15
        push    %r14
        push    %r13
        push    %r12
        sub     $104, %rsp

        /* sizes */
        mov     %rcx, S_IT(%rsp)
        mov     %rdi, S_NX(%rsp)
        mov     %rsi, S_NY(%rsp)
        mov     %rdx, S_NZ(%rsp)
        mov     %rsi, %rax
        imul    %rdx, %rax              /* Y = ny*nz */
        mov     %rax, S_Y(%rsp)
        mov     S_NX(%rsp), %rcx
        imul    %rax, %rcx              /* n = nx*Y  */
        mov     %rcx, S_N(%rsp)

        /* work block pointers */
        mov     %rcx, %rax
        sal     $3, %rax
        lea     (%r10, %rax), %rbx      /* p  = work + n   */
        sal     $1, %rax
        lea     (%r10, %rax), %rbp      /* Ap = work + 2*n */

        /* byte strides */
        mov     S_Y(%rsp), %rax
        sal     $3, %rax
        mov     %rax, S_YB(%rsp)
        mov     S_NZ(%rsp), %rax
        sal     $3, %rax
        mov     %rax, S_ZB(%rsp)

        /* r0 = b - A*x0 : first compute A*x0 into r (= work), then fix up */
        APPLY_A %r10, %r9

        /* r = b - r ; p = r */
        mov     S_N(%rsp), %rcx
        mov     %rcx, %r11
        and     $3, %r11
        shr     $2, %rcx
        mov     %r10, %rax              /* r walk */
        mov     %r8,  %rdx              /* b walk */
        mov     %rbx, %rsi              /* p walk */
        test    %rcx, %rcx
        jz      .Lcvs
.Lcvv:
        vmovupd (%rax), %ymm0
        vmovupd (%rdx), %ymm1
        vsubpd  %ymm0, %ymm1, %ymm1     /* b - Ax */
        vmovupd %ymm1, (%rax)
        vmovupd %ymm1, (%rsi)
        add     $32, %rax
        add     $32, %rdx
        add     $32, %rsi
        dec     %rcx
        jnz     .Lcvv
.Lcvs:
        test    %r11, %r11
        jz      .Lcvd
.Lcvr:
        vmovsd  (%rax), %xmm0
        vmovsd  (%rdx), %xmm1
        vsubsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%rax)
        vmovsd  %xmm1, (%rsi)
        add     $8, %rax
        add     $8, %rdx
        add     $8, %rsi
        dec     %r11
        jnz     .Lcvr
.Lcvd:

        /* rr = r0 . r0 */
        DOT     %r10, %r10
        vmovapd %xmm0, %xmm8

        cmpq    $0, S_IT(%rsp)
        je      .Lcgdone

.Lcgloop:
        /* Ap = A*p ; pAp = p . Ap ; alpha = rr / pAp */
        APPLY_A %rbp, %rbx
        DOT     %rbx, %rbp
        vmovapd %xmm0, %xmm9
        vdivsd  %xmm9, %xmm8, %xmm14

        /* x += alpha * p */
        mov     %r9, %rdi
        mov     %rbx, %rsi
        vbroadcastsd %xmm14, %ymm0
        mov     S_N(%rsp), %rcx
        mov     %rcx, %r11
        and     $3, %r11
        shr     $2, %rcx
        test    %rcx, %rcx
        jz      .Lax1s
.Lax1v:
        vmulpd  (%rsi), %ymm0, %ymm1
        vaddpd  (%rdi), %ymm1, %ymm1
        vmovupd %ymm1, (%rdi)
        add     $32, %rdi
        add     $32, %rsi
        dec     %rcx
        jnz     .Lax1v
.Lax1s:
        test    %r11, %r11
        jz      .Lax1d
.Lax1r:
        vmulsd  (%rsi), %xmm0, %xmm1
        vaddsd  (%rdi), %xmm1, %xmm1
        vmovsd  %xmm1, (%rdi)
        add     $8, %rdi
        add     $8, %rsi
        dec     %r11
        jnz     .Lax1r
.Lax1d:

        /* r -= alpha * Ap  (ymm0 still holds alpha) */
        mov     %r10, %rdi
        mov     %rbp, %rsi
        mov     S_N(%rsp), %rcx
        mov     %rcx, %r11
        and     $3, %r11
        shr     $2, %rcx
        test    %rcx, %rcx
        jz      .Lax2s
.Lax2v:
        vmulpd  (%rsi), %ymm0, %ymm1
        vmovupd (%rdi), %ymm2
        vsubpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%rdi)
        add     $32, %rdi
        add     $32, %rsi
        dec     %rcx
        jnz     .Lax2v
.Lax2s:
        test    %r11, %r11
        jz      .Lax2d
.Lax2r:
        vmulsd  (%rsi), %xmm0, %xmm1
        vmovsd  (%rdi), %xmm2
        vsubsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%rdi)
        add     $8, %rdi
        add     $8, %rsi
        dec     %r11
        jnz     .Lax2r
.Lax2d:

        /* rn = r . r ; beta = rn / rr */
        DOT     %r10, %r10
        vmovapd %xmm0, %xmm10
        vdivsd  %xmm8, %xmm10, %xmm11

        /* p = r + beta * p */
        mov     %rbx, %rdi
        mov     %r10, %rsi
        vbroadcastsd %xmm11, %ymm0
        mov     S_N(%rsp), %rcx
        mov     %rcx, %r11
        and     $3, %r11
        shr     $2, %rcx
        test    %rcx, %rcx
        jz      .Lax3s
.Lax3v:
        vmulpd  (%rdi), %ymm0, %ymm1
        vaddpd  (%rsi), %ymm1, %ymm1
        vmovupd %ymm1, (%rdi)
        add     $32, %rdi
        add     $32, %rsi
        dec     %rcx
        jnz     .Lax3v
.Lax3s:
        test    %r11, %r11
        jz      .Lax3d
.Lax3r:
        vmulsd  (%rdi), %xmm0, %xmm1
        vaddsd  (%rsi), %xmm1, %xmm1
        vmovsd  %xmm1, (%rdi)
        add     $8, %rdi
        add     $8, %rsi
        dec     %r11
        jnz     .Lax3r
.Lax3d:

        /* new rr becomes the current one; iterate */
        vmovapd %xmm10, %xmm8
        decq    S_IT(%rsp)
        jnz     .Lcgloop

.Lcgdone:
        vmovapd %xmm8, %xmm0            /* return r_iters . r_iters */
        add     $104, %rsp
        pop     %r12
        pop     %r13
        pop     %r14
        pop     %r15
        pop     %rbx
        pop     %rbp
        ret

        .size   cg, .-cg

        .section .rodata
        .p2align 3
.Lsix:
        .double 6.0
        .text
