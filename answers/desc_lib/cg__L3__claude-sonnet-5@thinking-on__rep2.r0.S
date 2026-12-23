/* x86-64 AT&T syntax implementation of:
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * Grid index: (i,j,k) -> (i*ny+j)*nz+k
 * A*u at (i,j,k) = 6*u(i,j,k) - sum of the up-to-6 axis neighbours
 * (out-of-range neighbours count as zero).
 *
 * work is split into three n-element chunks: r_vec, p_vec, ap_vec.
 *
 * Stack frame (relative to %rbp):
 *  -8   nx
 *  -16  ny
 *  -24  nz
 *  -32  iters (mutated as remaining-iterations counter)
 *  -40  n = nx*ny*nz
 *  -48  r_vec pointer
 *  -56  p_vec pointer
 *  -64  ap_vec pointer
 *  -72  x pointer
 *  -80  b pointer
 *  -88  rr      (current r.r)
 *  -96  alpha
 * -104  pAp
 * -112  rr_new
 * -120  beta
 *
 * Register conventions used only inside the macros below (never relies on
 * %rbx, %rbp, %r12-%r15, so nothing needs to be saved/restored for them):
 *
 * APPLY_LAPLACIAN: in %rdi = u ptr, %rsi = au ptr. Reads nx,ny,nz from the
 *                  stack frame of the caller (cg). Clobbers
 *                  %rax,%rcx,%rdx,%r8,%r9,%r10,%r11,%xmm0,%xmm1.
 * DOT:             in %rdi=a ptr,%rsi=b ptr,%rdx=n. out %xmm0 = a.b.
 *                  Clobbers %rcx,%xmm0,%xmm1,%xmm2.
 * AXPY:            in %rdi=dst,%rsi=a,%rdx=b,%rcx=n,%xmm0=scalar.
 *                  dst[i] = a[i] + scalar*b[i]. Clobbers %rax,%xmm1,%xmm2.
 * COPY_VEC:        in %rdi=dst,%rsi=src,%rdx=n. dst[i]=src[i].
 *                  Clobbers %rax,%xmm0.
 */

    .section .rodata
    .align 8
.Lsix:
    .double 6.0
.Lnegone:
    .double -1.0

    .text
    .globl cg

    .macro APPLY_LAPLACIAN
    movq -16(%rbp), %rax
    imulq -24(%rbp), %rax
    movq %rax, %r11            /* offset_i = ny*nz */
    xorq %rcx, %rcx            /* idx = 0 */
    xorq %r8, %r8              /* i = 0 */
.Lal_i\@:
    cmpq -8(%rbp), %r8
    jge .Lal_idone\@
    xorq %r9, %r9              /* j = 0 */
.Lal_j\@:
    cmpq -16(%rbp), %r9
    jge .Lal_jdone\@
    xorq %r10, %r10            /* k = 0 */
.Lal_k\@:
    cmpq -24(%rbp), %r10
    jge .Lal_kdone\@
    movsd (%rdi,%rcx,8), %xmm0
    mulsd .Lsix(%rip), %xmm0

    testq %r8, %r8
    jz .Lal_skim\@
    movq %rcx, %rdx
    subq %r11, %rdx
    movsd (%rdi,%rdx,8), %xmm1
    subsd %xmm1, %xmm0
.Lal_skim\@:
    leaq 1(%r8), %rax
    cmpq -8(%rbp), %rax
    jge .Lal_skip\@
    movq %rcx, %rdx
    addq %r11, %rdx
    movsd (%rdi,%rdx,8), %xmm1
    subsd %xmm1, %xmm0
.Lal_skip\@:
    testq %r9, %r9
    jz .Lal_skjm\@
    movq %rcx, %rdx
    subq -24(%rbp), %rdx
    movsd (%rdi,%rdx,8), %xmm1
    subsd %xmm1, %xmm0
.Lal_skjm\@:
    leaq 1(%r9), %rax
    cmpq -16(%rbp), %rax
    jge .Lal_skjp\@
    movq %rcx, %rdx
    addq -24(%rbp), %rdx
    movsd (%rdi,%rdx,8), %xmm1
    subsd %xmm1, %xmm0
.Lal_skjp\@:
    testq %r10, %r10
    jz .Lal_skkm\@
    leaq -1(%rcx), %rdx
    movsd (%rdi,%rdx,8), %xmm1
    subsd %xmm1, %xmm0
.Lal_skkm\@:
    leaq 1(%r10), %rax
    cmpq -24(%rbp), %rax
    jge .Lal_skkp\@
    leaq 1(%rcx), %rdx
    movsd (%rdi,%rdx,8), %xmm1
    subsd %xmm1, %xmm0
.Lal_skkp\@:
    movsd %xmm0, (%rsi,%rcx,8)
    incq %rcx
    incq %r10
    jmp .Lal_k\@
.Lal_kdone\@:
    incq %r9
    jmp .Lal_j\@
.Lal_jdone\@:
    incq %r8
    jmp .Lal_i\@
.Lal_idone\@:
    .endm

    .macro DOT
    xorpd %xmm0, %xmm0
    xorq %rcx, %rcx
.Ldot_loop\@:
    cmpq %rdx, %rcx
    jge .Ldot_done\@
    movsd (%rdi,%rcx,8), %xmm1
    movsd (%rsi,%rcx,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %rcx
    jmp .Ldot_loop\@
.Ldot_done\@:
    .endm

    .macro AXPY
    xorq %rax, %rax
.Laxpy_loop\@:
    cmpq %rcx, %rax
    jge .Laxpy_done\@
    movsd (%rdx,%rax,8), %xmm1
    mulsd %xmm0, %xmm1
    movsd (%rsi,%rax,8), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rdi,%rax,8)
    incq %rax
    jmp .Laxpy_loop\@
.Laxpy_done\@:
    .endm

    .macro COPY_VEC
    xorq %rax, %rax
.Lcopy_loop\@:
    cmpq %rdx, %rax
    jge .Lcopy_done\@
    movsd (%rsi,%rax,8), %xmm0
    movsd %xmm0, (%rdi,%rax,8)
    incq %rax
    jmp .Lcopy_loop\@
.Lcopy_done\@:
    .endm

cg:
    pushq %rbp
    movq %rsp, %rbp
    subq $128, %rsp

    movq %rdi, -8(%rbp)      /* nx */
    movq %rsi, -16(%rbp)     /* ny */
    movq %rdx, -24(%rbp)     /* nz */
    movq %rcx, -32(%rbp)     /* iters */
    movq %r8,  -80(%rbp)     /* b */
    movq %r9,  -72(%rbp)     /* x */

    movq %rdi, %rax
    imulq %rsi, %rax
    imulq %rdx, %rax
    movq %rax, -40(%rbp)     /* n = nx*ny*nz */

    movq 16(%rbp), %rax      /* work (7th arg, on stack) */
    movq %rax, -48(%rbp)     /* r_vec = work */
    movq -40(%rbp), %r10
    leaq (%rax,%r10,8), %rcx
    movq %rcx, -56(%rbp)     /* p_vec = work + n */
    leaq (%rcx,%r10,8), %rcx
    movq %rcx, -64(%rbp)     /* ap_vec = work + 2n */

    /* ap_vec = A * x */
    movq -72(%rbp), %rdi
    movq -64(%rbp), %rsi
    APPLY_LAPLACIAN

    /* r_vec = b - ap_vec */
    movq -48(%rbp), %rdi
    movq -80(%rbp), %rsi
    movq -64(%rbp), %rdx
    movq -40(%rbp), %rcx
    movsd .Lnegone(%rip), %xmm0
    AXPY

    /* p_vec = r_vec */
    movq -56(%rbp), %rdi
    movq -48(%rbp), %rsi
    movq -40(%rbp), %rdx
    COPY_VEC

    /* rr = r.r */
    movq -48(%rbp), %rdi
    movq -48(%rbp), %rsi
    movq -40(%rbp), %rdx
    DOT
    movsd %xmm0, -88(%rbp)

.Lloop:
    movq -32(%rbp), %rax
    testq %rax, %rax
    jle .Ldone

    /* ap_vec = A * p_vec */
    movq -56(%rbp), %rdi
    movq -64(%rbp), %rsi
    APPLY_LAPLACIAN

    /* pAp = p.Ap */
    movq -56(%rbp), %rdi
    movq -64(%rbp), %rsi
    movq -40(%rbp), %rdx
    DOT
    movsd %xmm0, -104(%rbp)

    /* alpha = rr / pAp */
    movsd -88(%rbp), %xmm0
    movsd -104(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -96(%rbp)

    /* x = x + alpha*p */
    movq -72(%rbp), %rdi
    movq -72(%rbp), %rsi
    movq -56(%rbp), %rdx
    movq -40(%rbp), %rcx
    movsd -96(%rbp), %xmm0
    AXPY

    /* r = r - alpha*Ap */
    movq -48(%rbp), %rdi
    movq -48(%rbp), %rsi
    movq -64(%rbp), %rdx
    movq -40(%rbp), %rcx
    movsd -96(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    subsd %xmm0, %xmm1       /* xmm1 = -alpha */
    movsd %xmm1, %xmm0
    AXPY

    /* rr_new = r.r */
    movq -48(%rbp), %rdi
    movq -48(%rbp), %rsi
    movq -40(%rbp), %rdx
    DOT
    movsd %xmm0, -112(%rbp)

    /* beta = rr_new / rr */
    movsd -112(%rbp), %xmm0
    movsd -88(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -120(%rbp)

    /* p = r + beta*p */
    movq -56(%rbp), %rdi
    movq -48(%rbp), %rsi
    movq -56(%rbp), %rdx
    movq -40(%rbp), %rcx
    movsd -120(%rbp), %xmm0
    AXPY

    /* rr = rr_new */
    movsd -112(%rbp), %xmm0
    movsd %xmm0, -88(%rbp)

    movq -32(%rbp), %rax
    decq %rax
    movq %rax, -32(%rbp)
    jmp .Lloop

.Ldone:
    movsd -88(%rbp), %xmm0
    leave
    ret
