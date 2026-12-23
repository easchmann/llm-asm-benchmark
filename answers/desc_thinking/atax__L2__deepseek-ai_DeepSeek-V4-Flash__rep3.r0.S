    .text
    .globl atax
    .type atax, @function

/*
 * void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
 * 
 * Function: y = A^T (A x)
 * 
 * Registers used:
 *   rdi = m
 *   rsi = n
 *   rdx = A
 *   rcx = x
 *   r8  = y
 *   r9  = tmp
 *
 * Local:
 *   r10 = loop counters / indices
 *   r11 = row index
 *   ymm0-ymm7 = vector temporaries
 */

atax:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    subq    $8, %rsp              /* keep stack aligned */

    movq    %rdi, %r12            /* save m */
    movq    %rsi, %r13            /* save n */

    /* Zero out tmp vector (length m) */
    xorl    %eax, %eax
.Lzero_tmp:
    movq    $0, (%r9,%rax,8)
    incq    %rax
    cmpq    %r12, %rax
    jl      .Lzero_tmp

    /* Compute tmp = A * x (m rows, each row dot product with x) */
    xorl    %r14d, %r14d          /* row index = 0 */
.Lrow_loop:
    cmpq    %r12, %r14
    jge     .Lrow_done

    /* compute dot product of A[row*n .. row*n+n-1] with x */
    xorl    %r15d, %r15d          /* column index = 0 */
    vxorpd  %ymm0, %ymm0, %ymm0   /* accumulator = 0.0 */
.Lcol_loop:
    cmpq    %r13, %r15
    jge     .Lcol_done

    /* Load 4 doubles from A and x if possible, else scalar */
    /* Check if at least 4 columns remain */
    movq    %r13, %rax
    subq    %r15, %rax            /* remaining columns */
    cmpq    $4, %rax
    jl      .Lscalar_col

    /* vector path: load 4 doubles */
    movq    %r14, %rbx
    imulq   %r13, %rbx            /* row * n */
    addq    %r15, %rbx            /* + col */
    leaq    (%rdx,%rbx,8), %rax   /* &A[row*n+col] */
    leaq    (%rcx,%r15,8), %rbx   /* &x[col] */

    vmovupd (%rax), %ymm1
    vmovupd (%rbx), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0

    addq    $4, %r15
    jmp     .Lcol_loop

.Lscalar_col:
    /* scalar remaining columns */
.Lscalar_loop:
    cmpq    %r13, %r15
    jge     .Lcol_done

    movq    %r14, %rbx
    imulq   %r13, %rbx
    addq    %r15, %rbx
    movsd   (%rdx,%rbx,8), %xmm1
    movsd   (%rcx,%r15,8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0

    incq    %r15
    jmp     .Lscalar_loop

.Lcol_done:
    /* horizontal add of ymm0 (4 doubles) */
    vhaddpd %ymm0, %ymm0, %ymm0
    vperm2f128 $1, %ymm0, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovsd  %xmm0, (%r9,%r14,8)   /* tmp[row] = result */

    incq    %r14
    jmp     .Lrow_loop

.Lrow_done:
    /* Now compute y = A^T * tmp  (n rows, each column dot product) */
    xorl    %r14d, %r14d          /* output index = 0 */
.Lout_loop:
    cmpq    %r13, %r14
    jge     .Lout_done

    vxorpd  %ymm0, %ymm0, %ymm0   /* accumulator = 0.0 */
    xorl    %r15d, %r15d          /* row index = 0 */
.Lout_inner:
    cmpq    %r12, %r15
    jge     .Lout_inner_done

    /* process 4 rows if possible */
    movq    %r12, %rax
    subq    %r15, %rax
    cmpq    $4, %rax
    jl      .Lout_scalar

    /* vector: load A[col*n + row] for 4 rows */
    movq    %r14, %rbx
    imulq   %r12, %rbx            /* col * m (since we use transposed indexing) */
    addq    %r15, %rbx            /* + row */
    /* Actually need A[row*n + col] for transpose; easier: loop over rows and columns */
    /* For simplicity, we'll use scalar for transpose part */
    jmp     .Lout_scalar

.Lout_scalar:
    /* scalar accumulation: for each row r, acc += A[r*n + col] * tmp[r] */
    movq    %r15, %rbx
    imulq   %r13, %rbx            /* r * n */
    addq    %r14, %rbx            /* + col */
    movsd   (%rdx,%rbx,8), %xmm1
    movsd   (%r9,%r15,8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0

    incq    %r15
    jmp     .Lout_inner

.Lout_inner_done:
    vmovsd  %xmm0, (%r8,%r14,8)   /* y[col] = result */

    incq    %r14
    jmp     .Lout_loop

.Lout_done:
    addq    $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size atax, .-atax
