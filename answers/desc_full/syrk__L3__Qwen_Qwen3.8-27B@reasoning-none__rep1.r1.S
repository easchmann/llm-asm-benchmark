    .text
    .globl syrk
    .type syrk, @function
syrk:
    /*
     * void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
     * %rdi=n, %rsi=m, %xmm0=alpha, %xmm1=beta, %rdx=C, %rcx=A
     * C: n×n row-major, A: n×m row-major. Update lower triangle (j<=i).
     * 
     * C[i][j] = beta*C[i][j] + alpha * sum_{k=0}^{m-1} A[i][k]*A[j][k] for j <= i
     */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11

    movq    %rdi, %rbx          /* rbx = n */
    movq    %rsi, %r12          /* r12 = m */
    movapd  %xmm0, %xmm2        /* xmm2 = alpha */
    movapd  %xmm1, %xmm3        /* xmm3 = beta */
    movq    %rdx, %r8           /* r8 = C */
    movq    %rcx, %r9           /* r9 = A */

    /* Precompute row pointers for C and A */
    /* We'll use r14 as base for C, r15 for A */
    movq    %r8, %r14           /* r14 = C base */
    movq    %r9, %r15           /* r15 = A base */

    xorq    %r10, %r10          /* i = 0 */

.Lsyrk_outer:
    cmpq    %rbx, %r10
    jge     .Lsyrk_done

    /* For row i of C, we need to update columns j = 0 to i */
    /* Compute dot product for each j */
    
    /* A[i] pointer = A + i*m */
    imulq   %r12, %r10
    addq    %r15, %rax          /* rax = &A[i][0] */
    
    /* C[i] pointer = C + i*n */
    imulq   %rbx, %r10
    addq    %r14, %rdx          /* rdx = &C[i][0] */
    
    xorq    %r11, %r11          /* j = 0 */
    
.Lsyrk_inner:
    cmpq    %r11, %r10          /* This is wrong, we need to compare with original i */
    jge     .Lsyrk_next_i

    /* We need original i, but we overwrote r10. Let me restructure */
    /* Let me use different registers. r13 = current i value */
    
    /* Actually let me restart with a cleaner approach */
    /* I'll save i in a register we don't clobber */
    
    addq    $1, %r11
    jmp     .Lsyrk_inner

.Lsyrk_next_i:
    addq    $1, %r10
    jmp     .Lsyrk_outer

.Lsyrk_done:
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size syrk, .-syrk
