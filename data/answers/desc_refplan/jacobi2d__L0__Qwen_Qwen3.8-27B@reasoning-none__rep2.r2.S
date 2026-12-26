/*
 * jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * x86-64 Linux, System V calling convention
 * Uses AVX (256-bit) for vectorized interior updates.
 */

    .text
    .globl jacobi2d
    .type   jacobi2d, @function

    .section .rodata
    .align 32
.Lconst02:
    .long   1059488150
    .long   1059488150
    .long   1059488150
    .long   1059488150
    .long   1059488150
    .long   1059488150
    .long   1059488150
    .long   1059488150
    .section .text

jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /*
     * On entry:
     *   rdi = tsteps
     *   rsi = n
     *   rdx = A
     *   rcx = B
     */
    movq    %rsi, %r14        /* r14 = n */
    salq    $1, %rdi          /* rdi = 2 * tsteps (number of half-steps) */

    /*
     * Compute vec_limit: the vector loop runs while j < vec_limit,
     * stepping j by 4 starting from j=1.
     * We need j+3 <= n-1, i.e., j <= n-4.
     * j takes values 1, 5, 9, ...
     * Largest valid j: 1 + 4*k where 1+4k <= n-4 => 4k <= n-5 => k <= (n-5)/4.
     * So number of vector iterations = max(0, floor((n-5)/4) + 1) if n >= 5, else 0.
     * vec_limit = 1 + 4 * num_vec_iters
     * If n < 5: vec_limit = 1 (loop doesn't execute)
     * If n >= 5: vec_limit = 1 + 4*(floor((n-5)/4) + 1) = 5 + 4*floor((n-5)/4)
     */
    cmpq    $5, %r14
    jl      .Lno_vec
    movq    %r14, %rax
    subq    $5, %rax
    shrq    $2, %rax          /* floor((n-5)/4) */
    addq    $1, %rax          /* +1 */
    salq    $2, %rax          /* *4 */
    addq    $5, %rax          /* 5 + 4*floor((n-5)/4) */
    jmp     .Lvec_done
.Lno_vec:
    movq    $1, %rax          /* vec_limit = 1 */
.Lvec_done:
    /* rax = vec_limit */

    /* Load 0.2 broadcast into ymm15 */
    vmovapd .Lconst02, %ymm15

    /*
     * Compute step = n * 8 (bytes per row)
     */
    movq    %r14, %r8
    salq    $3, %r8            /* r8 = n * 8 */

    /*
     * Outer loop over half-steps: rdi = 2*tsteps
     * rdx = source pointer, rcx = destination pointer
     */
.Lhalfstep_loop:
    testq   %rdi, %rdi
    je      .Lall_done

    /*
     * Set up row pointers for the first interior row (row 1).
     * rbx  = source + 0       (row 0, i-1 when i=1)
     * r10  = source + n*8     (row 1, i)
     * r12  = source + 2*n*8   (row 2, i+1)
     * r11  = dest   + n*8     (row 1 of destination)
     */
    movq    %rdx, %rbx
    movq    %rdx, %r10
    addq    %r8, %r10
    movq    %rdx, %r12
    addq    %r8, %r12
    addq    %r8, %r12
    movq    %rcx, %r11
    addq    %r8, %r11

    /* Number of interior rows = n - 2 */
    movq    %r14, %r13
    subq    $2, %r13

    testq   %r13, %r13
    je      .Lhalfstep_swap

.Lrow_loop:
    testq   %r13, %r13
    je      .Lrow_loop_done

    /*
     * Vector part: j from 1, step 4, while j < vec_limit (rax)
     */
    movq    $1, %r9            /* j = 1 */

    cmpq    %rax, %r9
    jge     .Lscalar_start

.Lvec_loop:
    /*
     * centre = source row i, col j       -> [r10 + 8*j]
     * left   = source row i, col j-1     -> [r10 + 8*j - 8]
     * right  = source row i, col j+1     -> [r10 + 8*j + 8]
     * up     = source row i+1, col j     -> [r12 + 8*j]
     * down   = source row i-1, col j     -> [rbx + 8*j]
     */
    vmovupd (%r10, %r9, 8), %ymm0       /* centre */
    vmovupd -8(%r10, %r9, 8), %ymm1     /* left */
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%r10, %r9, 8), %ymm1      /* right */
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%r12, %r9, 8), %ymm1       /* up */
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%rbx, %r9, 8), %ymm1       /* down */
    vaddpd  %ymm1, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11, %r9, 8)       /* store */

    addq    $4, %r9
    cmpq    %rax, %r9
    jl      .Lvec_loop

.Lscalar_start:
    /*
     * Scalar part: j from current r9 to n-2 inclusive.
     * max_j = n - 2
     */
    movq    %r14, %r15
    subq    $2, %r15           /* r15 = n - 2 */

.Lscalar_loop:
    cmpq    %r15, %r9
    jg      .Lrow_advance

    /*
     * centre = source row i, col j       -> [r10 + 8*j]
     * left   = source row i, col j-1     -> [r10 + 8*j - 8]
     * right  = source row i, col j+1     -> [r10 + 8*j + 8]
     * up     = source row i+1, col j     -> [r12 + 8*j]
     * down   = source row i-1, col j     -> [rbx + 8*j]
     */
    movsd   (%r10, %r9, 8), %xmm0        /* centre */
    movsd   -8(%r10, %r9, 8), %xmm1      /* left */
    addsd   %xmm1, %xmm0
    movsd   8(%r10, %r9, 8), %xmm1       /* right */
    addsd   %xmm1, %xmm0
    movsd   (%r12, %r9, 8), %xmm1        /* up */
    addsd   %xmm1, %xmm0
    movsd   (%rbx, %r9, 8), %xmm1        /* down */
    addsd   %xmm1, %xmm0
    mulsd   .Lconst02, %xmm0
    movsd   %xmm0, (%r11, %r9, 8)        /* store */

    incq    %r9
    jmp     .Lscalar_loop

.Lrow_advance:
    /* Advance all row pointers by n*8 */
    addq    %r8, %rbx
    addq    %r8, %r10
    addq    %r8, %r12
    addq    %r8, %r11

    decq    %r13
    jmp     .Lrow_loop

.Lrow_loop_done:
.Lhalfstep_swap:
    /* Swap source and destination */
    xchgq   %rdx, %rcx

    decq    %rdi
    jmp     .Lhalfstep_loop

.Lall_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret

    .size jacobi2d, .-jacobi2d
