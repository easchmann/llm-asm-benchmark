    .text
    .globl atax
    .type atax, @function

atax:
    /*
     * void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
     *
     * System V AMD64 ABI:
     *   rdi = m
     *   rsi = n
     *   rdx = A
     *   rcx = x
     *   r8  = y
     *   r9  = tmp
     */
    pushq  %rbx
    pushq  %r12
    pushq  %r13
    pushq  %r14
    pushq  %r15
    pushq  %r10
    pushq  %r11

    /*
     * Register map (all callee-saved, saved above):
     *   rbx  = n
     *   r12  = A base pointer
     *   r13  = x base pointer
     *   r14  = y base pointer
     *   r15  = tmp base pointer
     *   r10  = row pointer (A + i*n)
     *   r11  = outer loop counter i (also used for m)
     *
     * Caller-saved scratch:
     *   rax, rcx, r8, r9
     *   ymm0 - ymm7
     */
    movq   %rsi, %rbx    /* rbx = n */
    movq   %rdx, %r12    /* r12 = A */
    movq   %rcx, %r13    /* r13 = x */
    movq   %r8,  %r14    /* r14 = y */
    movq   %r9,  %r15    /* r15 = tmp */
    movq   %rdi, %r11    /* r11 = m, also will be outer counter i */

    /* ---------------------------------------------------------
     * Phase 0: Zero out y[0..n-1]
     * --------------------------------------------------------- */
    vmovapd  $0, %ymm0           /* ymm0 = 0.0 (4 zeros) */
    movq     %rbx, %rax          /* rax = n (remaining) */
    cmpq     $4, %rax
    jl       .Lzero_y_scalar

.Lzero_y_vec:
    vmovapd  %ymm0, (%r14)
    addq     $32, %r14
    subq     $4, %rax
    cmpq     $4, %rax
    jge      .Lzero_y_vec

.Lzero_y_scalar:
    xorq     %rcx, %rcx          /* rcx = 0 */
.Lzero_y_scalar_loop:
    cmpq     %rax, %rcx
    jge      .Lzero_y_done
    vmovsd   %xmm0, (%r14, %rcx, 8)
    incq     %rcx
    jmp      .Lzero_y_scalar_loop
.Lzero_y_done:

    /* ---------------------------------------------------------
     * Outer loop: for i = 0 to m-1
     * --------------------------------------------------------- */
    movq     $0, %r11            /* i = 0 */

.Louter_loop:
    cmpq     %rdi, %r11          /* compare i with m (original rdi) */
    jge      .Louter_done

    /*
     * Compute row start: A + i * n * 8
     */
    movq     %rbx, %rcx
    imulq    %r11, %rcx          /* rcx = i * n */
    leaq     (%r12, %rcx, 8), %r10  /* r10 = &A[i*n] */

    /* ---------------------------------------------------------
     * Phase 1: dot product tmp[i] = sum(A[i*n+j] * x[j])
     * --------------------------------------------------------- */
    vmovapd  $0, %ymm0           /* ymm0 = 0 (accumulator) */

    movq     %r13, %r8           /* r8 = x pointer */
    movq     %rbx, %r9           /* r9 = n (remaining) */

    cmpq     $4, %r9
    jl       .Ldot_scalar

.Ldot_vec_loop:
    vmovupd  (%r10), %ymm1       /* ymm1 = A[i*n..+3] */
    vmovupd  (%r8),  %ymm2       /* ymm2 = x[0..3] */
    vfmadd231pd %ymm2, %ymm1, %ymm0  /* ymm0 += ymm1 * ymm2 */
    addq     $32, %r10
    addq     $32, %r8
    subq     $4, %r9
    cmpq     $4, %r9
    jge      .Ldot_vec_loop

.Ldot_scalar:
    testq    %r9, %r9
    jle      .Ldot_reduce

.Ldot_scalar_loop:
    vmulsd   (%r10), %xmm1, %xmm1   /* xmm1 = A[j] */
    vmulsd   (%r8), %xmm1, %xmm1    /* xmm1 = A[j] * x[j] */
    vaddsd   %xmm1, %xmm0, %xmm0    /* add to low of accumulator */
    addq     $8, %r10
    addq     $8, %r8
    decq     %r9
    testq    %r9, %r9
    jne      .Ldot_scalar_loop

.Ldot_reduce:
    /*
     * Reduce ymm0 = [a, b, c, d] to scalar a+b+c+d
     * vextractf128 $1, %ymm0, %ymm1  -> ymm1 low = [c, d]
     * vaddpd %ymm1, %ymm0, %ymm0     -> ymm0 low = [a+c, b+d]
     * Then move high qword of xmm0 to xmm1, add
     */
    vextractf128 $1, %ymm0, %ymm1
    vaddpd     %ymm1, %ymm0, %ymm0
    /* xmm0 low = a+c, xmm0 high = b+d */
    movhlps    %xmm0, %xmm1       /* xmm1 low = b+d */
    vaddsd     %xmm1, %xmm0, %xmm0 /* xmm0 low = a+b+c+d */

    /* Store to tmp[i] */
    leaq       (%r15, %r11, 8), %r10
    vmovsd     %xmm0, (%r10)

    /* ---------------------------------------------------------
     * Phase 2: y[j] += A[i*n+j] * tmp[i]
     * --------------------------------------------------------- */
    /* Broadcast scalar t_i to ymm1 */
    vbroadcastsd %xmm0, %ymm1    /* ymm1 = [t, t, t, t] */

    /* Reset pointers */
    movq       %rbx, %rcx
    imulq      %r11, %rcx
    leaq       (%r12, %rcx, 8), %r10  /* r10 = row start again */
    movq       %r14, %r8              /* r8 = y pointer */
    movq       %rbx, %r9              /* r9 = n */

    cmpq       $4, %r9
    jl         .Lupd_scalar

.Lupd_vec_loop:
    vmovupd    (%r10), %ymm2       /* ymm2 = A_vec */
    vmovupd    (%r8),  %ymm3       /* ymm3 = y_vec */
    vmulpd     %ymm1, %ymm2, %ymm2 /* ymm2 = t * A_vec */
    vaddpd     %ymm2, %ymm3, %ymm3 /* ymm3 = y_vec + t*A_vec */
    vmovupd    %ymm3, (%r8)        /* store back */
    addq       $32, %r10
    addq       $32, %r8
    subq       $4, %r9
    cmpq       $4, %r9
    jge        .Lupd_vec_loop

.Lupd_scalar:
    testq      %r9, %r9
    jle        .Louter_next

.Lupd_scalar_loop:
    vmulsd     (%r10), %xmm1, %xmm1   /* xmm1 = A[j] */
    vmulpd     %xmm0, %xmm1, %xmm1    /* xmm1 = t * A[j] */
    vaddsd     %xmm1, (%r8), (%r8)    /* y[j] += xmm1 */
    addq       $8, %r10
    addq       $8, %r8
    decq       %r9
    testq      %r9, %r9
    jne        .Lupd_scalar_loop

.Louter_next:
    incq       %r11
    jmp        .Louter_loop

.Louter_done:
    /* Restore callee-saved registers */
    popq       %r11
    popq       %r10
    popq       %r15
    popq       %r14
    popq       %r13
    popq       %r12
    popq       %rbx
    ret

    .size atax, .-atax
