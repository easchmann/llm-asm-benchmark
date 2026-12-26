/*
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * iters steps of the conjugate gradient method for A x = b, where A is the
 * 7-point Laplacian on an nx x ny x nz grid with zero Dirichlet boundary
 * conditions.  Grid point (i,j,k) is at index (i*ny + j)*nz + k.
 *
 * work layout (n = nx*ny*nz):
 *   [0,   n)   r  : residual
 *   [n,   2n)  p  : search direction
 *   [2n,  3n)  Ap : A * p
 *
 * GNU assembler, AT&T syntax, System V AMD64.
 */

        .text
        .p2align 4
        .globl  cg
        .type   cg, @function

        .set    S_IT, 0                 /* iterations remaining */
        .set    S_NX, 8
        .set    S_NY, 16
        .set    S_NZ, 24
        .set    S_N,  32                /* n = nx*ny*nz */
        .set    S_Y,  40                /* Y = ny*nz */

/*
 * DOT a, b :  xmm0 = a . b   (sequential scalar accumulation over n doubles)
 * Clobbers rdi rsi rcx, xmm0, xmm1.
 */
        .macro  DOT a, b
        mov     \a, %rdi
        mov     \b, %rsi
        mov     S_N(%rsp), %rcx
        vxorpd  %xmm0, %xmm0, %xmm0
.LDlp\@:
        movsd   (%rdi), %xmm1
        mulsd   (%rsi), %xmm1
        addsd   %xmm1, %xmm0
        add     $8, %rdi
        add     $8, %rsi
        dec     %rcx
        jnz     .LDlp\@
        .endm

/*
 * APPLY_A d, s :  dst (= d) := A * src (= s)
 *
 * Processed per grid row (fixed i, j): the nz contiguous elements at
 * t = (i*ny + j)*nz.  For k = 0..nz-1 (with Y = ny*nz, Z = nz):
 *   dst[t+k]  = 6*src[t+k]
 *   dst[t+k] -= src[t+k-Y]   if i > 0        (i-1 neighbour)
 *   dst[t+k] -= src[t+k+Y]   if i < nx-1     (i+1 neighbour)
 *   dst[t+k] -= src[t+k-Z]   if j > 0        (j-1 neighbour)
 *   dst[t+k] -= src[t+k+Z]   if j < ny-1     (j+1 neighbour)
 *   dst[t+k] -= src[t+k-1]   if k > 0        (k-1 neighbour)
 *   dst[t+k] -= src[t+k+1]   if k < nz-1     (k+1 neighbour)
 *
 * Clobbers: rax rcx rdx rsi rdi r11 r13 r14 (sets r12, r15 internally)
 * Preserves: r8 r9 r10 rbx rbp
 */
        .macro  APPLY_A d, s
        mov     \d, %r12
        mov     \s, %r15
        xorl    %r13d, %r13d            /* i = 0 */
.LAil\@:
        xorl    %r14d, %r14d            /* j = 0 */
.LAjl\@:
        mov     %r13, %rax
        imul    S_NY(%rsp), %rax        /* i*ny */
        add     %r14, %rax
        imul    S_NZ(%rsp), %rax
        mov     %rax, %r11              /* r11 = t = (i*ny + j)*nz */

        /* dst[t+k] = 6*src[t+k] */
        lea     (%r12, %r11, 8), %rdi
        lea     (%r15, %r11, 8), %rsi
        mov     S_NZ(%rsp), %rcx
.LAp0\@:
        movsd   (%rsi), %xmm0
        mulsd   .Lsix(%rip), %xmm0
        movsd   %xmm0, (%rdi)
        add     $8, %rdi
        add     $8, %rsi
        dec     %rcx
        jnz     .LAp0\@

        /* i-1 term, valid if i > 0 */
        test    %r13, %r13
        jz      .LAp1x\@
        lea     (%r12, %r11, 8), %rdi
        lea     (%r15, %r11, 8), %rdx
        mov     S_Y(%rsp), %rcx
        shl     $3, %rcx
        sub     %rcx, %rdx              /* src + 8*(t - Y) */
        mov     S_NZ(%rsp), %rcx
.LAp1\@:
        movsd   (%rdi), %xmm0
        subsd   (%rdx), %xmm0
        movsd   %xmm0, (%rdi)
        add     $8, %rdi
        add     $8, %rdx
        dec     %rcx
        jnz     .LAp1\@
.LAp1x\@:

        /* i+1 term, valid if i < nx-1 */
        mov     S_NX(%rsp), %rax
        lea     -1(%rax), %rdx
        cmp     %rdx, %r13
        jae     .LAp2x\@
        lea     (%r12, %r11, 8), %rdi
        lea     (%r15, %r11, 8), %rdx
        mov     S_Y(%rsp), %rcx
        shl     $3, %rcx
        add     %rcx, %rdx              /* src + 8*(t + Y) */
        mov     S_NZ(%rsp), %rcx
.LAp2\@:
        movsd   (%rdi), %xmm0
        subsd   (%rdx), %xmm0
        movsd   %xmm0, (%rdi)
        add     $8, %rdi
        add     $8, %rdx
        dec     %rcx
        jnz     .LAp2\@
.LAp2x\@:

        /* j-1 term, valid if j > 0 */
        test    %r14, %r14
        jz      .LAp3x\@
        lea     (%r12, %r11, 8), %rdi
        lea     (%r15, %r11, 8), %rdx
        mov     S_NZ(%rsp), %rcx
        shl     $3, %rcx
        sub     %rcx, %rdx              /* src + 8*(t - Z) */
        mov     S_NZ(%rsp), %rcx
.LAp3\@:
        movsd   (%rdi), %xmm0
        subsd   (%rdx), %xmm0
        movsd   %xmm0, (%rdi)
        add     $8, %rdi
        add     $8, %rdx
        dec     %rcx
        jnz     .LAp3\@
.LAp3x\@:

        /* j+1 term, valid if j < ny-1 */
        mov     S_NY(%rsp), %rax
        lea     -1(%rax), %rdx
        cmp     %rdx, %r14
        jae     .LAp4x\@
        lea     (%r12, %r11, 8), %rdi
        lea     (%r15, %r11, 8), %rdx
        mov     S_NZ(%rsp), %rcx
        shl     $3, %rcx
        add     %rcx, %rdx              /* src + 8*(t + Z) */
        mov     S_NZ(%rsp), %rcx
.LAp4\@:
        movsd   (%rdi), %xmm0
        subsd   (%rdx), %xmm0
        movsd   %xmm0, (%rdi)
        add     $8, %rdi
        add     $8, %rdx
        dec     %rcx
        jnz     .LAp4\@
.LAp4x\@:

        /* k-1 term, valid if nz > 1 (k = 1..nz-1) */
        cmpq    $1, S_NZ(%rsp)
        jbe     .LAp5x\@
        lea     (%r12, %r11, 8), %rdi
        add     $8, %rdi                /* dst element t+1 */
        lea     (%r15, %r11, 8), %rdx   /* src element t   */
        mov     S_NZ(%rsp), %rcx
        dec     %rcx
.LAp5\@:
        movsd   (%rdi), %xmm0
        subsd   (%rdx), %xmm0
        movsd   %xmm0, (%rdi)
        add     $8, %rdi
        add     $8, %rdx
        dec     %rcx
        jnz     .LAp5\@
.LAp5x\@:

        /* k+1 term, valid if nz > 1 (k = 0..nz-2) */
        cmpq    $1, S_NZ(%rsp)
        jbe     .LAp6x\@
        lea     (%r12, %r11, 8), %rdi   /* dst element t   */
        lea     (%r15, %r11, 8), %rdx
        add     $8, %rdx                /* src element t+1 */
        mov     S_NZ(%rsp), %rcx
        dec     %rcx
.LAp6\@:
        movsd   (%rdi), %xmm0
        subsd   (%rdx), %xmm0
        movsd   %xmm0, (%rdi)
        add     $8, %rdi
        add     $8, %rdx
        dec     %rcx
        jnz     .LAp6\@
.LAp6x\@:

        inc     %r14
        cmp     S_NY(%rsp), %r14
        jb      .LAjl\@                 /* next j while j < ny */
        inc     %r13
        cmp     S_NX(%rsp), %r13
        jb      .LAil\@                 /* next i while i < nx */
        .endm

/*
 * Register usage in cg:
 *   r8 = b   r9 = x   r10 = r (work)   rbx = p   rbp = Ap
 *   xmm8 = current r.r   xmm11 = beta   xmm14 = alpha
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

        /* save sizes and iters */
        mov     %rcx, S_IT(%rsp)
        mov     %rdi, S_NX(%rsp)
        mov     %rsi, S_NY(%rsp)
        mov     %rdx, S_NZ(%rsp)

        /* Y = ny*nz ; n = nx*Y */
        mov     %rsi, %rax
        imul    %rdx, %rax
        mov     %rax, S_Y(%rsp)
        mov     S_NX(%rsp), %rcx
        imul    %rax, %rcx
        mov     %rcx, S_N(%rsp)

        /* p = work + n ; Ap = work + 2n */
        mov     %rcx, %rax
        shl     $3, %rax
        lea     (%r10, %rax), %rbx
        lea     (%r10, %rax, 2), %rbp

        /* r = A * x0 */
        APPLY_A %r10, %r9

        /* r = b - A x0 ; p = r */
        mov     S_N(%rsp), %rcx
        mov     %r10, %rdi
        mov     %r8,  %rsi
        mov     %rbx, %rdx
.Lfix:
        movsd   (%rsi), %xmm0
        subsd   (%rdi), %xmm0           /* b[i] - (A x0)[i] */
        movsd   %xmm0, (%rdi)
        movsd   %xmm0, (%rdx)
        add     $8, %rdi
        add     $8, %rsi
        add     $8, %rdx
        dec     %rcx
        jnz     .Lfix

        /* rr = r0 . r0 */
        DOT     %r10, %r10
        movapd  %xmm0, %xmm8

        cmpq    $0, S_IT(%rsp)
        je      .Ldone

.Lit:
        /* Ap = A*p ; pAp = p . Ap ; alpha = rr / pAp */
        APPLY_A %rbp, %rbx
        DOT     %rbx, %rbp
        movapd  %xmm8, %xmm14
        divsd   %xmm0, %xmm14           /* alpha = rr / pAp */

        /* x += alpha * p */
        mov     S_N(%rsp), %rcx
        mov     %r9, %rdi
        mov     %rbx, %rsi
.Lxu:
        movsd   (%rdi), %xmm1           /* x[i] */
        movsd   (%rsi), %xmm2           /* p[i] */
        mulsd   %xmm14, %xmm2           /* alpha * p[i] */
        addsd   %xmm2, %xmm1            /* x[i] + alpha*p[i] */
        movsd   %xmm1, (%rdi)
        add     $8, %rdi
        add     $8, %rsi
        dec     %rcx
        jnz     .Lxu

        /* r -= alpha * Ap */
        mov     S_N(%rsp), %rcx
        mov     %r10, %rdi
        mov     %rbp, %rsi
.Lru:
        movsd   (%rdi), %xmm1
        movsd   (%rsi), %xmm2
        mulsd   %xmm14, %xmm2
        subsd   %xmm2, %xmm1
        movsd   %xmm1, (%rdi)
        add     $8, %rdi
        add     $8, %rsi
        dec     %rcx
        jnz     .Lru

        /* rn = r . r ; beta = rn / rr */
        DOT     %r10, %r10
        movapd  %xmm0, %xmm11
        divsd   %xmm8, %xmm11           /* beta = rn / rr */
        movapd  %xmm0, %xmm8            /* rr = rn */

        /* p = r + beta * p */
        mov     S_N(%rsp), %rcx
        mov     %rbx, %rdi
        mov     %r10, %rsi
.Lpu:
        movsd   (%rdi), %xmm1           /* p[i] */
        mulsd   %xmm11, %xmm1           /* beta * p[i] */
        addsd   (%rsi), %xmm1           /* + r[i] */
        movsd   %xmm1, (%rdi)
        add     $8, %rdi
        add     $8, %rsi
        dec     %rcx
        jnz     .Lpu

        decq    S_IT(%rsp)
        jnz     .Lit

.Ldone:
        movapd  %xmm8, %xmm0            /* return r_iters . r_iters */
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
