/*
 * Sparse Matrix-Vector Multiplication (SpMV) in CSR format
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 * 
 * x86-64 implementation using AVX2 for vectorized computation
 * AT&T syntax, GNU assembler, System V calling convention
 */

.section .text
.align 16
.globl spmv
.type spmv, @function

spmv:
    /* 
     * Register allocation (System V ABI):
     * %rdi = nrows
     * %rsi = ncols
     * %rdx = rowptr
     * %rcx = col
     * %r8  = val
     * %r9  = x
     * Stack: 8(%rsp) = return address, after pushes y at 48(%rsp)
     */
    
    /* Save callee-saved registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    /* Load arguments into callee-saved registers */
    movq    %rdi, %r12        /* nrows */
    movq    56(%rsp), %rdi    /* y (from stack, after 6 pushes = 48 bytes + 8 return addr = 56) */
    movq    %rsi, %r13        /* ncols (unused but saved) */
    movq    %rdx, %r14        /* rowptr */
    movq    %rcx, %r15        /* col */
    /* %r8 = val, %r9 = x already in registers */
    
    /* Initialize loop counter i = 0 */
    xorq    %rax, %rax
    testq   %r12, %r12
    jle     .L_exit
    
    .align 16
.L_row_loop:
    /* Load rowptr[i] and rowptr[i+1] */
    movq    (%r14,%rax,8), %rbx      /* rowptr[i] */
    movq    8(%r14,%rax,8), %rcx     /* rowptr[i+1] */
    
    /* Compute nnz = rowptr[i+1] - rowptr[i] */
    subq    %rbx, %rcx
    je      .L_empty_row             /* Empty row */
    
    /* Initialize accumulator to zero */
    vxorpd  %xmm0, %xmm0, %xmm0      /* sum = 0 */
    
    /* Setup pointers to val and col arrays for this row */
    leaq    (%r8,%rbx,8), %rdx       /* val + rowptr[i] */
    leaq    (%r15,%rbx,8), %rsi      /* col + rowptr[i] */
    
    /* Scalar loop - process elements one at a time */
    .align 16
.L_scalar_loop:
    movq    (%rsi), %rbx             /* col[k] */
    vmovsd  (%rdx), %xmm1            /* val[k] */
    vmulsd  (%r9,%rbx,8), %xmm1, %xmm1  /* val[k] * x[col[k]] */
    vaddsd  %xmm1, %xmm0, %xmm0      /* sum += ... */
    addq    $8, %rdx                 /* Advance val pointer */
    addq    $8, %rsi                 /* Advance col pointer */
    decq    %rcx
    jne     .L_scalar_loop
    
    /* Store result */
    vmovsd  %xmm0, (%rdi,%rax,8)     /* y[i] = sum */
    
.L_next_row:
    incq    %rax
    cmpq    %r12, %rax
    jl      .L_row_loop
    
.L_empty_row:
    /* Handle empty row */
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rax,8)
    jmp     .L_next_row
    
.L_exit:
    /* Restore registers and return */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size spmv, .-spmv
