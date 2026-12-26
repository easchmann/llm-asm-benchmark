	.text
	.globl trmm
	.type trmm, @function

trmm:
    /* Save callee-saved registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsp, %rbp

    /* Load arguments */
    movq    %rdi, %rbx      /* m */
    movq    %rsi, %r12      /* n */
    movq    %rcx, %r13      /* A pointer */
    movq    %r8, %r11       /* B pointer */

    /* Load alpha */
    movsd   (%rdx), %xmm6

    /* Compute n_vec (n & ~3) and n_rem (n % 4) */
    movq    %r12, %r10
    andq    $-4, %r10       /* n_vec */
    movq    %r12, %r9
    andq    $3, %r9         /* n_rem */

    /* Outer loop: i = 0 to m-1 */
    xorl    %r14d, %r14d    /* i = 0 */

L.outer_loop:
    cmpq    %rbx, %r14
    jge     L.done

    /* Compute B[i] address */
    movq    %r14, %rax
    imulq   %r12, %rax
    salq    $3, %rax
    leaq    (%r11, %rax), %rcx   /* rcx = B + i*n*8 */

    /* Compute A[i] address for k=i (not used since A[i][i]=1, but set up for k>i) */
    /* For inner loop, A[k][i] = A[k*m + i] */
    /* We'll compute in inner loop */

    /* Initialize accumulator for row i */
    /* acc = alpha * B[i] (element-wise) */
    
    /* First, handle vector part of B[i] */
    leaq    (%rcx), %r8       /* r8 = B[i] */
    movq    %r10, %r15        /* r15 = n_vec, loop counter for 4-element chunks */
    xorl    %r10d, %r10d      /* temporary index for vector chunks */
    
    /* We need to accumulate: acc[j] = alpha * B[i][j] for j=0..n-1 */
    /* Use ymm registers for vector part */
    vmovapd (%rcx), %ymm0     /* ymm0 = B[i][0:4] (if n_vec >= 4) */
    /* But we need to be careful: if n_vec < 4, we can't load full ymm */
    
    /* Let's use a different approach: process element by element for simplicity,
       or use a loop that handles alignment properly. */
    
    /* Since n can be any value, let's use scalar accumulation for correctness.
       For each row i:
         acc[j] = alpha * B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] for j=0..n-1
       
       To keep it efficient, let's process in groups of 4 using YMM when possible.
       
       Let me restructure: For each i, compute the result row by accumulating.
       
       Let acc be a temporary array. But we can't allocate on stack easily with variable size.
       
       Alternative: Since we're doing B = alpha * A^T * B, and we update in-place row by row
       from top to bottom, we can compute each row independently.
       
       For row i:
         result[j] = alpha * B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j]
       
       We can compute this using a loop over j, but that's O(n*m^2) scalar.
       
       Let me use a better approach: for each i, initialize acc[j] = alpha * B[i][j],
       then for k from i+1 to m-1, acc[j] += A[k][i] * B[k][j].
       
       To vectorize, we can process 4 j's at a time using YMM.
    */
    
    /* Clear accumulator registers */
    vpxor   %ymm0, %ymm0, %ymm0
    vpxor   %ymm1, %ymm1, %ymm1
    vpxor   %ymm2, %ymm2, %ymm2
    vpxor   %ymm3, %ymm3, %ymm3
    
    /* We'll use ymm0, ymm1, ymm2, yymm3 as accumulators for groups of 4 columns */
    /* But n may not be multiple of 4, so let's handle it differently. */
    
    /* Simpler: process column by column (scalar) for correctness. */
    /* Given the complexity of vectorizing with runtime n, let's use scalar loop. */
    
    /* For row i, compute result[j] for j = 0 to n-1 */
    movq    %r12, %r15        /* r15 = n, column counter */
    xorl    %eax, %eax        /* j = 0 */
    
    L.row_loop:
    cmpq    %r15, %rax
    jge     L.store_row
    
    /* Compute result[j] = alpha * B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] */
    
    /* Base: alpha * B[i][j] */
    movq    %r14, %r8
    imulq   %r12, %r8
    movq    %rax, %rcx
    addq    %r8, %rcx
    salq    $3, %rcx
    leaq    (%r11, %rcx), %r8   /* r8 = &B[i][j] */
    movsd   (%r8), %xmm0
    mulsd   %xmm6, %xmm0, %xmm0   /* xmm0 = alpha * B[i][j] */
    
    /* Now add contributions from k = i+1 to m-1 */
    addq    $1, %r14            /* k = i+1 temporarily */
    cmpq    %rbx, %r14
    jge     L.finish_j
    
    movq    %r14, %rcx          /* rcx = k */
    
    L.k_loop:
    cmpq    %rbx, %rcx
    jge     L.finish_j
    
    /* Load A[k][i] = A[k*m + i] */
    movq    %rcx, %r8
    imulq   %rbx, %r8
    addq    %r14, %r8           /* Wait, we need i, not current r14 */
    /* Fix: we need original i */
    subq    $1, %r14            /* restore i */
    movq    %rcx, %r8
    imulq   %rbx, %r8
    addq    %r14, %r8           /* r8 = k*m + i */
    salq    $3, %r8
    leaq    (%r13, %r8), %r8    /* r8 = &A[k][i] */
    movsd   (%r8), %xmm1        /* xmm1 = A[k][i] */
    
    /* Load B[k][j] */
    movq    %rcx, %r8
    imulq   %r12, %r8
    movq    %rax, %rcx
    addq    %r8, %rcx
    salq    $3, %rcx
    leaq    (%r11, %rcx), %r8   /* r8 = &B[k][j] */
    movsd   (%r8), %xmm2
    mulsd   %xmm1, %xmm2, %xmm2   /* xmm2 = A[k][i] * B[k][j] */
    addsd   %xmm2, %xmm0, %xmm0   /* xmm0 += A[k][i] * B[k][j] */
    
    addq    $1, %rcx            /* k++ */
    jmp     L.k_loop
    
    L.finish_j:
    subq    $1, %r14            /* restore i */
    
    /* Store result[j] */
    movq    %r14, %r8
    imulq   %r12, %r8
    movq    %rax, %rcx
    addq    %r8, %rcx
    salq    $3, %rcx
    leaq    (%r11, %rcx), %r8   /* r8 = &B[i][j] */
    movsd   %xmm0, (%r8)
    
    addq    $1, %rax            /* j++ */
    jmp     L.row_loop
    
    L.store_row:
    addq    $1, %r14            /* i++ */
    jmp     L.outer_loop
    
    L.done:
    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

	.size trmm, .-trmm
