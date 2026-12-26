/* void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * SysV AMD64: rdi=tsteps, rsi=n, rdx=A, rcx=B
 *
 * Jacobi 2D stencil, tsteps iterations, interior points [1, n-2].
 */

    .text
    .globl jacobi2d
    .type jacobi2d,@function

jacobi2d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    cmpq    $1, %rdi
    jl      .Ldone_all

    movq    %rsi, %r15      /* r15 = n */
    movq    %rdx, %r13      /* r13 = A */
    movq    %rcx, %r14      /* r14 = B */

    movq    %rdi, %rbp      /* rbp = tsteps counter */

.Lstep_loop:
    cmpq    $0, %rbp
    jle     .Ldone_all

    /* ---- Pass 1: compute B from A ---- */
    movq    %r13, %rdx      /* src = A */
    movq    %r14, %rcx      /* dst = B */
    call    jacobi2d_sweep

    /* ---- Pass 2: compute A from B ---- */
    movq    %r14, %rdx      /* src = B */
    movq    %r13, %rcx      /* dst = A */
    call    jacobi2d_sweep

    decq    %rbp
    jmp     .Lstep_loop

.Ldone_all:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %rbp
    popq    %rbx
    ret

/* jacobi2d_sweep: internal helper
 * Inputs: r15 = n, rdx = src ptr, rcx = dst ptr
 * Computes dst[i,j] = 0.2*(src[i,j]+src[i,j-1]+src[i,j+1]+src[i+1,j]+src[i-1,j])
 * for 1<=i,j<=n-2
 *
 * Register usage inside sweep:
 *   r15 = n (preserved, not modified)
 *   rdx = src base, rcx = dst base (not modified)
 *   r9  = i (row index)
 *   rax = last valid row/col index (n-2)
 *   r11 = cur_row ptr (src + i*n*8)
 *   r10 = up_row ptr   (cur_row - n*8)
 *   r12 = down_row ptr (cur_row + n*8)
 *   rbx = dst_row ptr  (dst + i*n*8)
 *   r8  = j (column index)
 *   rbp is used by caller across calls but NOT touched here since we save/restore it.
 *
 * We must preserve r13, r14, r15, rbp across this function (callee-saved semantics
 * for our own convention), since the outer loop relies on them after the call.
 * rax, rbx, rcx(input, reused), rdx(input, reused), r8, r9, r10, r11, r12 are scratch.
 */
    .type jacobi2d_sweep,@function
jacobi2d_sweep:
    pushq   %rbp

    /* last = n-2 ; if last < 1, no interior */
    movq    %r15, %rax
    subq    $2, %rax
    cmpq    $1, %rax
    jl      .Lsweep_ret

    movq    %rax, %rbp       /* rbp = last valid index (n-2) for both i and j */

    /* broadcast constant 0.2 into ymm15 */
    leaq    .Lconst_02(%rip), %rax
    vbroadcastsd (%rax), %ymm15
    vmovsd  .Lconst_02(%rip), %xmm14   /* scalar 0.2 for remainder */

    movq    $1, %r9          /* i = 1 */

.Lrow_loop:
    cmpq    %rbp, %r9
    jg      .Lsweep_done

    /* cur_row = src + i*n*8 */
    movq    %r9, %r10
    imulq   %r15, %r10
    leaq    (%rdx,%r10,8), %r11     /* r11 = cur_row */

    movq    %r15, %rax
    shlq    $3, %rax                /* rax = n*8 */

    leaq    (%r11,%rax), %r12       /* r12 = down_row */
    movq    %r11, %r10
    subq    %rax, %r10              /* r10 = up_row */

    /* dst_row = dst + i*n*8 */
    movq    %r9, %rbx
    imulq   %r15, %rbx
    leaq    (%rcx,%rbx,8), %rbx     /* rbx = dst_row */

    movq    $1, %r8          /* j = 1 */

    /* AVX2 loop: process 4 doubles at a time while j+3 <= last */
.Lcol_loop4:
    movq    %r8, %rax
    addq    $3, %rax
    cmpq    %rbp, %rax
    jg      .Lcol_scalar

    vmovupd (%r11,%r8,8), %ymm0        /* center */
    vmovupd -8(%r11,%r8,8), %ymm1      /* left */
    vmovupd 8(%r11,%r8,8), %ymm2       /* right */
    vmovupd (%r10,%r8,8), %ymm3        /* up */
    vmovupd (%r12,%r8,8), %ymm4        /* down */

    vaddpd  %ymm0, %ymm1, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0

    vmovupd %ymm0, (%rbx,%r8,8)

    addq    $4, %r8
    jmp     .Lcol_loop4

.Lcol_scalar:
    cmpq    %rbp, %r8
    jg      .Lrow_next

    vmovsd  (%r11,%r8,8), %xmm0        /* center */
    vmovsd  -8(%r11,%r8,8), %xmm1      /* left */
    vmovsd  8(%r11,%r8,8), %xmm2       /* right */
    vmovsd  (%r10,%r8,8), %xmm3        /* up */
    vmovsd  (%r12,%r8,8), %xmm4        /* down */

    vaddsd  %xmm0, %xmm1, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0

    vmovsd  %xmm0, (%rbx,%r8,8)

    incq    %r8
    jmp     .Lcol_scalar

.Lrow_next:
    incq    %r9
    jmp     .Lrow_loop

.Lsweep_done:
.Lsweep_ret:
    popq    %rbp
    ret

.section .rodata
.align 8
.Lconst_02:
    .double 0.2
