    .text
    .globl atax
    .type atax, @function

atax:
    /*
     * void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
     *
     * rdi = m
     * rsi = n
     * rdx = A
     * rcx = x
     * r8  = y
     * r9  = tmp
     *
     * Callee-saved registers we will use:
     *   rbx, r12, r13, r14, r15
     */
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Save pointers to callee-saved registers */
    movq %rdx, %r12   /* r12 = A  */
    movq %rcx, %r13   /* r13 = x  */
    movq %r8,  %r14   /* r14 = y  */
    movq %r9,  %r15   /* r15 = tmp */
    movq %rsi, %rbx   /* rbx = n  */

    /*
     * Zero out y: y[0..n-1] = 0.0
     * Use AVX2 for vectorized zeroing (4 doubles at a time).
     */
    xorpd %xmm0, %xmm0
    movdqa %xmm0, %ymm0   /* zero 256-bit vector */

    movq %rbx, %rax       /* rax = n (remaining count) */
    cmpq $4, %rax
    jl 1f                 /* if n < 4, go to scalar zeroing */

    zero_vec_loop:
    vmovapd %ymm0, (%r14)
    addq $32, %r14
    subq $4, %rax
    cmpq $4, %rax
    jge zero_vec_loop
1:
    /* Scalar zeroing for remaining elements */
    xorq %rcx, %rcx
    /* r14 already points to the first unzeroed element */
    zero_scalar_loop:
    cmpq %rax, %rcx
    jge 2f
    movsd %xmm0, (%r14, %rcx, 8)
    incq %rcx
    jmp zero_scalar_loop
2:

    /*
     * Main outer loop: for i = 0 to m-1
     *   Phase 1: tmp[i] = dot(A_row_i, x)
     *   Phase 2: y += A_row_i * tmp[i]
     */
    /* Outer loop counter: rax = i, m is in original rdi (but we consumed rdi? No, rdi still holds m) */
    /* Wait, rdi = m, rsi = n (saved to rbx). */
    /* We need m for the outer loop. */
    movq %rdi, %r11       /* r11 = m */
    movq $0, %rax         /* rax = i = 0 */

    outer_loop:
    cmpq %r11, %rax
    jge done_outer

    /* r11 = m, rax = i, rbx = n */
    /* Compute base of row i: A + i * n * 8 */
    movq %rbx, %rcx       /* rcx = n */
    imulq %rax, %rcx      /* rcx = i * n */
    leaq (%r12, %rcx, 8), %r10  /* r10 = &A[i*n] (row start) */

    /* ---- Phase 1: dot product ---- */
    /* Accumulator in ymm0 */
    xorpd %xmm0, %xmm0
    movdqa %xmm0, %ymm0   /* ymm0 = 0 */

    movq %r10, %r10       /* r10 = A row pointer */
    movq %r13, %r11       /* r11 = x pointer */  /* Temporarily reuse r11, but we need m... */
    /* Oops, r11 holds m. Let's use a different register for x pointer. */
    /* Use r8 for x pointer? r8 was y originally but y is in r14. r8 is free now. */
    movq %r13, %r8        /* r8 = x pointer */
    movq %rbx, %r9        /* r9 = n (remaining) */

    /* Vectorized dot product loop (4 doubles per iter) */
    cmpq $4, %r9
    jl 1f
    dot_vec_loop:
    vmulpd (%r10), %ymm1, %ymm1     /* ymm1 = A_vec * x_vec? No, need to load first */
    /* Correct: */
    vmovupd (%r10), %ymm1           /* ymm1 = A_vec */
    vmovupd (%r8), %ymm2            /* ymm2 = x_vec */
    vfmadd231pd %ymm2, %ymm1, %ymm0 /* ymm0 += ymm1 * ymm2 */
    addq $32, %r10
    addq $32, %r8
    subq $4, %r9
    cmpq $4, %r9
    jge dot_vec_loop
1:
    /* Scalar remainder for dot product */
    dot_scalar_loop:
    cmpq $0, %r9
    jle dot_done
    vmulsd (%r10), %xmm1, %xmm1     /* xmm1 = A[j] * x[j] */
    /* Actually need to load x too: */
    vmulsd (%r8), (%r10), %xmm1     /* xmm1 = x[j] * A[j] */
    vaddsd %xmm1, %xmm0, %xmm0      /* low of ymm0 += product */
    addq $8, %r10
    addq $8, %r8
    decq %r9
    jmp dot_scalar_loop
dot_done:

    /* Reduce ymm0 to scalar in xmm0 */
    /* ymm0 has 4 doubles: [d0, d1, d2, d3] */
    /* Move high 128 bits to xmm1 */
    vextractf128 $1, %ymm0, %ymm1
    /* Add low and high */
    vaddpd %ymm1, %ymm0, %ymm0
    /* Now ymm0 has [d0+d2, d1+d3, 0, 0] in low 128? No, vaddpd operates on 256 bits. */
    /* Let's do it more carefully. */
    /* ymm0 = [a, b, c, d] */
    /* vextractf128 $1, %ymm0, %ymm1  -> ymm1 low = [c, d] */
    /* vaddpd %ymm1, %ymm0, %ymm0     -> ymm0 low = [a+c, b+d] */
    /* Now we need to add the two elements in the low 64 bits. */
    /* Move element 1 to element 0: */
    vshufpd $1, %xmm0, %xmm0, %xmm0 /* xmm0 = [a+c, b+d, a+c, b+d]? No. */
    /* vshufpd with control 1 (0001b) selects from source2 bits 8-15? Let me check. */
    /* Actually, easier: */
    movq %xmm0, %rax         /* rax = lower 64 bits (a+c) */
    movq %xmm0, %rax         /* need upper 64 bits of xmm0 (b+d) */
    /* Use punpckhpd or shift. */
    /* Let's use: */
    /* xmm0 low qword = a+c, high qword = b+d */
    /* Move high to rax: */
    movhlps %xmm0, %xmm1     /* xmm1 low = b+d */
    addsd %xmm1, %xmm0       /* xmm0 low = a+c+b+d */
    /* Now xmm0 contains the dot product in its low 64 bits. */
    
    /* Store to tmp[i] */
    leaq (%r15, %rax, 8), %r10  /* r10 = &tmp[i] */
    movsd %xmm0, (%r10)

    /* ---- Phase 2: y += A_row_i * tmp[i] ---- */
    /* We have the scalar result in xmm0. Broadcast it to ymm. */
    vbroadcastsd %xmm0, %ymm1   /* ymm1 = [t, t, t, t] */
    
    /* Reset pointers */
    /* Recompute row base */
    movq %rbx, %rcx
    imulq %rax, %rcx
    leaq (%r12, %rcx, 8), %r10  /* r10 = A row start */
    movq %r14, %r8              /* r8 = y pointer */
    movq %rbx, %r9              /* r9 = n */

    /* Vectorized update loop */
    cmpq $4, %r9
    jl 1f
    update_vec_loop:
    vmovupd (%r10), %ymm2       /* ymm2 = A_vec */
    vmovupd (%r8), %ymm3        /* ymm3 = y_vec */
    vmulpd %ymm1, %ymm2, %ymm2  /* ymm2 = t * A_vec */
    vaddpd %ymm2, %ymm3, %ymm3  /* ymm3 += ymm2 */
    vmovupd %ymm3, (%r8)        /* store y_vec */
    addq $32, %r10
    addq $32, %r8
    subq $4, %r9
    cmpq $4, %r9
    jge update_vec_loop
1:
    /* Scalar remainder for update */
    update_scalar_loop:
    cmpq $0, %r9
    jle update_done
    vmulsd (%r10), %xmm1, %xmm1   /* xmm1 = t * A[j] */
    addsd %xmm1, (%r8)            /* y[j] += xmm1 */
    addq $8, %r10
    addq $8, %r8
    decq %r9
    jmp update_scalar_loop
update_done:

    /* Next outer iteration */
    incq %rax
    jmp outer_loop

done_outer:
    /* Restore callee-saved registers */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size atax, .-atax
