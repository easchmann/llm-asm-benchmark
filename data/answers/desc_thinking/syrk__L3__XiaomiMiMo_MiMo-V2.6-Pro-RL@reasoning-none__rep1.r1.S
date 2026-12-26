/*
 * void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
 *
 * Computes C_lower = alpha * A * A^T + beta * C_lower
 * where C is an n x n matrix, A is an n x m matrix.
 * Only the lower triangle of C (i >= j) is updated.
 */

.globl syrk
.text
.p2align 4
syrk:
    /* Prologue: Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments:
     * rdi = n
     * rsi = m
     * xmm0 = alpha
     * xmm1 = beta
     * r8  = C
     * r9  = A
     */

    /* Parse arguments and precompute strides */
    movq    %rdi, %r15          /* r15 = n */
    movq    %rsi, %r10          /* r10 = m */
    leaq    0(,%rsi,8), %r11    /* r11 = m * 8 (Row stride of A) */
    
    /* Setup pointers and constants */
    movq    %r8, %r13           /* r13 = C_row_start (updates each row) */
    movq    %r9, %r12           /* r12 = A_row_start (updates each row) */

    /* Precompute n*8 for row stride of C */
    leaq    0(,%r15,8), %rax    
    /* Store n*8 in memory... actually we can just use %rdx if needed or recompute.
       %rdx is safe as it's a caller-saved register.
    */
    movq    %rax, %rdx          /* rdx = n * 8 (Row stride of C) */

    /* Outer Loop over i (rows of C) */
    xorq    %rbx, %rbx          /* rbx = i = 0 */

.row_loop:
    cmpq    %r15, %rbx
    jge     .done

    /* Base pointers for current row i */
    movq    %r13, %r14          /* r14 = &C[i][0] (Iterates over j in inner loop) */
    movq    %r12, %rdi          /* rdi = &A[i][0] (Iterates over k in inner loop) */

    /* Inner Loop over j (cols of lower triangle) */
    xorq    %rax, %rax          /* rax = j = 0 */
    
.col_loop:
    cmpq    %rbx, %rax          /* if (j > i) break inner loop */
    jg      .next_row

    /* Get &A[j][0] = A_base + j * (m*8) */
    imulq   %r11, %rax          
    addq    %r9, %rax           /* rax = &A[j][0] */
    
    /* Save j before clobbering, restore later */
    movq    %rax, %rsi          /* rsi = &A[j][0] (iterates over k) */
    /* Recalculate j? No, we need to restore j.
       rax is currently pointer. Let's use %rcx to iterate k.
       Better register management:
       rsi = &A[j][k] iterator
       rdi = &A[i][k] iterator
       Restore j (currently calculated as ptr).
       We can recover j = (rax - r9) / (m*8)? Slightly expensive.
       Let's just store j in a stack slot.
    */
    
    /* We need `j` to increment the loop.
       Let's push `j` and `&A[j][0]` to handle register pressure.
       Or simpler: recompute `j` easily.
       We will save `j` in `%rbp`. But `%rbp` is saved on stack, so available.
    */
    
    /* Wait, the previous instructions clobbered rax.
       Let's look at the code block before .col_loop:
       `xorq %rax, %rax` sets j=0.
       Inside loop, we calculate pointer.
       It is better to keep j in `%rcx` and pointer in `%rax`.
    */
    
    /* Let's restart the loop body logic with cleaner registers inside the loop: */
    /* Note: j is in %rax at the start of loop. But we clobbered it in the snippet above.
       The block starting at .col_loop must handle this. */
       
    /* 
       Restoring correct instructions for .col_loop:
       %rax is j.
    */
    movq    %rax, %rcx          /* rcx = j (temporary) */
    imulq   %r11, %rax          /* rax = j * stride_A */
    addq    %r9, %rax           /* rax = &A[j][0] */
    movq    %rax, %rsi          /* rsi = &A[j][k] iterator */
    
    /* Accumulators (ymm2, ymm3) */
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    /* Precomputing loop limits */
    movq    %rdi, %rbp          /* rbp = &A[i][k] iterator (uses %rbp temporarily) */
    
    /* k Loop (Process m elements) */
    movq    %r10, %r8           /* r8 = k remaining */
    
.vec_loop:
    cmpq    $8, %r8
    jl      .scalar_tail

    vmovupd (%rbp), %ymm4       /* A[i][k] */
    vmovupd 32(%rbp), %ymm5     /* A[i][k+4] */
    vmovupd (%rsi), %ymm6       /* A[j][k] */
    vmovupd 32(%rsi), %ymm7     /* A[j][k+4] */
    
    vmulpd  %ymm6, %ymm4, %ymm4
    vmulpd  %ymm7, %ymm5, %ymm5
    
    vaddpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm3, %ymm3
    
    addq    $64, %rbp           /* A[i] ptr += 64 bytes */
    addq    $64, %rsi           /* A[j] ptr += 64 bytes */
    subq    $8, %r8             /* m_rem -= 8 */
    
    jmp     .vec_loop

.scalar_tail:
    /* Combine ymm registers */
    vaddpd  %ymm3, %ymm2, %ymm2
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    /* Horizontal fold */
    vpermilpd $1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

.scalar_loop:
    testq   %r8, %r8
    jz      .calc_result

    vmovsd  (%rbp), %xmm4
    vmovsd  (%rsi), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    
    addq    $8, %rbp
    addq    $8, %rsi
    decq    %r8
    jmp     .scalar_loop

.calc_result:
    /* Dot product is in %xmm2.
       Result = beta * C[i][j] + alpha * dot_product
       Note: %xmm0 is alpha, %xmm1 is beta.
       But wait, in Python C-ABI, double arguments are in xmm0, xmm1...
       Wait, arguments were:
       n(rdi), m(rsi), alpha(xmm0), beta(xmm1)... 
       Actually, xmm0 is arg 3, xmm1 is arg 4. The prototype is (long n, long m, double alpha, double beta, ...)
       So alpha is xmm0, beta is xmm1. Correct.
    */
    
    /* Load C[i][j] (in %r14) */
    vmovsd  (%r14), %xmm3       /* C[i][j] */
    vmulsd  %xmm1, %xmm3, %xmm3 /* C * beta */
    
    /* Compute alpha * dot */
    vmulsd  %xmm0, %xmm2, %xmm2 /* dot * alpha */
    
    vaddsd  %xmm2, %xmm3, %xmm3 /* Sum */
    vmovsd  %xmm3, (%r14)       /* Store back */
    
    /* Increment j and Pointers */
    incq    %rcx                /* j++ */
    addq    $8, %r14            /* C ptr += 8 bytes */
    movq    %rcx, %rax          /* Restore rax = j for loop condition check */
    
    jmp     .col_loop

.next_row:
    incq    %rbx                /* i++ */
    addq    %r11, %r12          /* A_row_start += (m*8) */
    addq    %rdx, %r13          /* C_row_start += (n*8) */
    
    jmp     .row_loop

.done:
    /* Epilogue */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
