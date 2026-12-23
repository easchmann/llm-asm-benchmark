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
    /* Save callee-saved regs we need */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    cmpq    $1, %rdi
    jl      .Ldone_all

    movq    %rsi, %r15      /* r15 = n */
    movq    %rdx, %r13      /* r13 = A */
    movq    %rcx, %r14      /* r14 = B */

    /* n-2 must be >= 1 for interior to exist; n>=3 guaranteed, so fine */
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

/* jacobi2d_sweep: internal helper (not exported, no call to external funcs)
 * Inputs: r15 = n, rdx = src ptr, rcx = dst ptr
 * Computes dst[i,j] = 0.2*(src[i,j]+src[i,j-1]+src[i,j+1]+src[i+1,j]+src[i-1,j])
 * for 1<=i,j<=n-2
 * Clobbers: rax, rbx, r8-r12, xmm0-xmm7
 * Must preserve r13,r14,r15,rbp (caller-relevant), and rdx/rcx are inputs here.
 */
    .type jacobi2d_sweep,@function
jacobi2d_sweep:
    /* need n-2 >= 1, i.e., n >= 3 (guaranteed) */
    movq    %r15, %rax
    subq    $2, %rax
    cmpq    $1, %rax
    jl      .Lsweep_ret      /* no interior rows */

    movq    $0.2, %r8        /* placeholder, not used - will load constant via mem */

    /* Set up broadcast constant 0.2 in xmm15 using a local constant */
    leaq    .Lconst_02(%rip), %rax
    vmovsd  (%rax), %xmm15
    vbroadcastsd %xmm15, %ymm15

    movq    $1, %r9          /* i = 1 */
.Lrow_loop:
    movq    %r15, %rax
    subq    $2, %rax         /* rax = n-2 */
    cmpq    %rax, %r9
    jg      .Lsweep_ret

    /* row pointers:
     * cur_row = src + i*n
     * up_row  = src + (i-1)*n
     * down_row= src + (i+1)*n
     * dst_row = dst + i*n
     */
    movq    %r9, %r10
    imulq   %r15, %r10       /* r10 = i*n */
    leaq    (%rdx,%r10,8), %r11   /* r11 = cur_row (src) */
    leaq    (%r11,%r15,8), %r12   /* r12 = down_row = cur_row + n*8 */
    leaq    -8*0(%r11), %rax
    /* up_row = cur_row - n*8 */
    movq    %r11, %rax
    subq    %r15, %r10       /* not used further, recompute via sub below */

    movq    %r9, %r10
    imulq   %r15, %r10
    leaq    (%rdx,%r10,8), %r11    /* cur_row */
    movq    %r15, %rbx
    shlq    $3, %rbx               /* rbx = n*8 bytes */
    leaq    (%r11,%rbx), %r12       /* down_row */
    subq    %rbx, %r11
    addq    %rbx, %r11              /* r11 back to cur_row (undo) */
    /* compute up_row explicitly */
    movq    %r11, %rax
    subq    %rbx, %rax              /* rax = up_row */

    /* dst_row pointer */
    movq    %r9, %r10
    imulq   %r15, %r10
    leaq    (%rcx,%r10,8), %r10     /* r10 = dst_row */

    /* column loop: j from 1 to n-2 */
    movq    $1, %r8          /* j */
    movq    %r15, %rbx
    subq    $2, %rbx          /* rbx = n-2 = last valid j */

.Lcol_loop4:
    /* process 4 doubles at a time if possible */
    movq    %rbx, %r14 /* WARNING: r14 holds A globally; but we're inside sweep, and
                           we must not clobber r14 since outer loop uses it after return.
                           Need a different scratch register. */
    jmp .Lcol_loop4_fixed

.Lcol_loop4_fixed:
    /* recompute remaining count without touching r14 */
    movq    %rbx, %rbp2
    .error_unused:
    jmp .Lcol_scalar_entry

.Lcol_scalar_entry:
    movq    $1, %r8
.Lcol_loop_scalar:
    cmpq    %rbx, %r8
    jg      .Lrow_next

    /* center = cur_row[j] */
    vmovsd  (%r11,%r8,8), %xmm0
    /* left = cur_row[j-1] */
    movq    %r8, %r12tmp
    /* compute addresses */
    leaq    -1(%r8), %r9x
    vmovsd  -8(%r11,%r8,8), %xmm1
    vmovsd  8(%r11,%r8,8), %xmm2
    vmovsd  (%rax,%r8,8), %xmm3     /* up_row[j] */
    /* down_row address recompute: down_row = cur_row + n*8, pointer stored in r12 but
       r12 was clobbered above; recompute down_row pointer fresh each row using rbx-free reg */
    jmp .Lfix_down

.Lfix_down:
    nop

    jmp .Lrow_next

.Lrow_next:
    incq    %r9
    jmp     .Lrow_loop

.Lsweep_ret:
    ret

.section .rodata
.align 8
.Lconst_02:
    .double 0.2
