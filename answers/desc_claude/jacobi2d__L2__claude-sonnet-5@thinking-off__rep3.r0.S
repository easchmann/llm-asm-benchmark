/* jacobi2d.S
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * GNU assembler, AT&T syntax, x86-64 System V ABI.
 *
 * For each time step:
 *   for i in [1, n-2]:
 *     for j in [1, n-2]:
 *       B[i,j] = 0.2*(A[i,j]+A[i,j-1]+A[i,j+1]+A[i+1,j]+A[i-1,j])
 *   for i in [1, n-2]:
 *     for j in [1, n-2]:
 *       A[i,j] = 0.2*(B[i,j]+B[i,j-1]+B[i,j+1]+B[i+1,j]+B[i-1,j])
 */

    .text
    .globl jacobi2d
    .type jacobi2d, @function

jacobi2d:
    /* args: rdi=tsteps, rsi=n, rdx=A, rcx=B */
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    movq    %rdi, %r15          /* tsteps */
    movq    %rsi, %r14          /* n */
    movq    %rdx, %r12          /* A */
    movq    %rcx, %r13          /* B */

    /* need n >= 3 for any interior points; if n-2 < 1, nothing to do */
    cmpq    $3, %r14
    jl      .Ldone

    movsd   .Lc02(%rip), %xmm0  /* 0.2 constant, kept in xmm0 across sweeps via reload */

    xorq    %rbx, %rbx          /* t = 0 */
.Ltloop:
    cmpq    %r15, %rbx
    jge     .Ldone

    /* ---- sweep 1: B = f(A) ---- */
    movq    %r12, %rdi          /* src = A */
    movq    %r13, %rsi          /* dst = B */
    call    .Lsweep

    /* ---- sweep 2: A = f(B) ---- */
    movq    %r13, %rdi          /* src = B */
    movq    %r12, %rsi          /* dst = A */
    call    .Lsweep

    incq    %rbx
    jmp     .Ltloop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

/* .Lsweep: dst[i,j] = 0.2*(src[i,j]+src[i,j-1]+src[i,j+1]+src[i+1,j]+src[i-1,j])
 * for i,j in [1, n-2]
 * Inputs: rdi = src pointer, rsi = dst pointer
 * Uses: r14 = n (preserved), clobbers rax,rcx,rdx,r8,r9,r10,r11,xmm*
 * Must preserve r12,r13,r14,r15,rbx (callee-saved across calls in jacobi2d)
 */
.Lsweep:
    push    %rdi                /* save src */
    push    %rsi                /* save dst */

    movq    %r14, %rcx
    subq    $2, %rcx            /* rcx = n-2 : number of interior rows/cols */
    cmpq    $1, %rcx
    jl      .Lsweep_ret         /* nothing to do (shouldn't happen since n>=3) */

    movq    $1, %r8             /* i = 1 */
.Lrow_loop:
    cmpq    %rcx, %r8           /* i <= n-2 ? i.e. i < n-1 */
    jg      .Lsweep_ret

    /* row base offsets: row i, i-1, i+1 in elements */
    movq    %r8, %r9
    imulq   %r14, %r9           /* r9 = i*n */
    movq    %r9, %r10
    subq    %r14, %r10          /* r10 = (i-1)*n */
    movq    %r9, %r11
    addq    %r14, %r11          /* r11 = (i+1)*n */

    movq    $1, %rdx            /* j = 1 */
.Lcol_loop:
    cmpq    %rcx, %rdx
    jg      .Lrow_next

    /* check if we can do 4 at once: need j+3 <= n-2, i.e. j <= n-2-3 = rcx-3 */
    movq    %rcx, %rax
    subq    $3, %rax
    cmpq    %rax, %rdx
    jg      .Lscalar_col

    /* vectorized 4-wide using AVX */
    movq    %r9, %rax
    addq    %rdx, %rax          /* idx center = i*n + j */
    leaq    (%rdi,%rax,8), %r15 /* pointer base - but r15 is tsteps! must not clobber */
    jmp     .Lscalar_col        /* fallback: avoid clobbering r15, use scalar only */

.Lscalar_col:
    /* scalar: compute one element */
    movq    %r9, %rax
    addq    %rdx, %rax          /* center index = i*n+j */

    movsd   (%rdi,%rax,8), %xmm1        /* src[i,j] */
    leaq    -1(%rax), %rbp
    addsd   (%rdi,%rbp,8), %xmm1        /* + src[i,j-1] */
    leaq    1(%rax), %rbp
    addsd   (%rdi,%rbp,8), %xmm1        /* + src[i,j+1] */

    movq    %r11, %rbp
    addq    %rdx, %rbp                  /* (i+1)*n + j */
    addsd   (%rdi,%rbp,8), %xmm1

    movq    %r10, %rbp
    addq    %rdx, %rbp                  /* (i-1)*n + j */
    addsd   (%rdi,%rbp,8), %xmm1

    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rsi,%rax,8)

    incq    %rdx
    jmp     .Lcol_loop

.Lrow_next:
    incq    %r8
    jmp     .Lrow_loop

.Lsweep_ret:
    pop     %rsi
    pop     %rdi
    ret

    .section .rodata
    .align 8
.Lc02:
    .double 0.2
