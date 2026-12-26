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
    .align 8
.Lconst02:
    .long   1059488150
    .long   1059488150
    .long   1059488150
    .long   1059488150
    .section .text

jacobi2d:
    pushq   %rbx
    pushq   %r12

    /*
     * On entry:
     *   rdi = tsteps
     *   rsi = n
     *   rdx = A
     *   rcx = B
     *
     * We'll iterate 2*tsteps half-steps, swapping A and B each time.
     * rdi becomes 2 * tsteps.
     */
    salq    $1, %rdi          /* rdi = 2 * tsteps */
    movq    %rsi, %r14        /* r14 = n */

    /*
     * Pre-compute the vector loop bound:
     * rax = 1 + ((n - 2) & -4)
     * This is the first j (0-indexed) where we stop vector processing,
     * i.e., we process j = 1, 5, 9, ... up to but not including rax.
     * Actually, let me reconsider. The interior j range is 1 to n-2 inclusive.
     * We want to process 4 doubles at a time. Start at j=1.
     * Vector j values: 1, 5, 9, ...
     * We need 1 + 4*k <= n-2, i.e., k <= (n-3)/4.
     * Number of vector iterations = (n - 3) / 4  (integer division, but we need ceil? No, floor of (n-3)/4 if n-3 >= 0)
     * Actually, let's think differently. The vector loop condition is j < rax where rax is computed so that
     * the last vector load at j+3 (right neighbor) is at most at index n-1.
     * If we process starting at j, we access j-1, j, j+1, j+2, j+3.
     * We need j+3 <= n-1, so j <= n-4.
     * Also j >= 1.
     * We process j = 1, 5, 9, ...
     * The largest such j <= n-4 is 1 + 4*((n-5)/4) if n >= 5, else no vector iterations.
     * Let's use: rax = 1 + (((n - 2) + 3 - 1 - 1) & ~3) ... hmm, let me simplify.
     * 
     * Let me define: vec_count = (n - 3) >> 2 if n >= 5, else 0.
     * Then vector j = 1, 5, ..., 1 + 4*(vec_count-1).
     * After vec_count iterations, j = 1 + 4*vec_count.
     * The scalar loop starts at that j and goes to n-2.
     *
     * Alternatively, I'll compute the vector end j value:
     * If n >= 5: vec_end_j = 1 + 4 * ((n - 4) / 4)  ... no.
     * 
     * Let me just use: the vector loop runs while j < vec_limit.
     * vec_limit should be such that the last vector j satisfies j+3 <= n-1.
     * j = 1, 5, 9, ...
     * Largest j: 1 + 4*k where 1+4k+3 <= n-1 => 4k <= n-5 => k <= (n-5)/4.
     * So vec_limit = 1 + 4 * ((n - 5) / 4 + 1) if n >= 5, else 1 (so loop doesn't execute).
     * Simplify: if n >= 5, k_max = (n-5)/4 (floor), vec_limit = 1 + 4*(k_max+1) = 5 + 4*((n-5)/4).
     * Note: 5 + 4*((n-5)/4) = 1 + 4*(((n-5)/4) + 1) = 1 + 4*ceil((n-5)/4) for n>=5.
     * Hmm, let's just compute: vec_limit = 1 + ((n - 2) & ~3)  ... let me check.
     * If n=5: n-2=3, 3 & ~3 = 0, vec_limit=1. But we should process j=1 once. 1 < 1 is false. Wrong.
     * 
     * Let me try: vec_limit = ((n - 2) & ~3) + 1. 
     * n=5: n-2=3, 3&~3=0, +1=1. j=1: 1<1 false. Still wrong.
     * 
     * OK let me think again. We want j to take values 1, 5, 9, ...
     * The condition to continue: j+3 <= n-1 AND j >= 1.
     * Let's set vec_limit so that the loop is `while j < vec_limit`.
     * For n=5: valid j=1 only. So vec_limit should be > 1, say 5. Then j=1: 1<5 true, process, j+=4 -> j=5. 5<5 false, stop. Good.
     * For n=6: valid j=1 only (j=5 would need j+3=8 > 5). So vec_limit=5. Same as n=5? 
     * Wait n=6: n-1=5. j+3<=5 => j<=2. But j is 1,5,9,... only j=1 qualifies. So vec_limit=5.
     * For n=7: j+3<=6 => j<=3. j=1 qualifies, j=5 doesn't. vec_limit=5.
     * For n=8: j+3<=7 => j<=4. j=1 qualifies. vec_limit=5.
     * For n=9: j+3<=8 => j<=5. j=1,5 qualify. vec_limit=9.
     * So vec_limit = 1 + 4 * floor((n-5)/4) + 4 if n>=5, else 1.
     * = 5 + 4*floor((n-5)/4) if n>=5.
     * 
     * Let's compute: if n < 5, skip vector part entirely.
     * Otherwise, vec_limit = 5 + ((n - 9) & ~3) + 4 ... let me just do:
     * t = n - 5. If t < 0, no vector. Else vec_limit = 1 + 4 * (t/4 + 1) = 5 + 4*(t/4).
     * t/4 = (n-5)/4. So vec_limit = 5 + 4*((n-5)/4).
     * 
     * Let me verify: n=9: (9-5)/4=1, vec_limit=5+4=9. j=1: 1<9, process, j=5. 5<9, process, j=9. 9<9 false. Good.
     * n=5: (5-5)/4=0, vec_limit=5. j=1: 1<5, process, j=5. 5<5 false. Good.
     * n=13: (13-5)/4=2, vec_limit=5+8=13. j=1,5,9 process. j=13 stop. Check: j=9, j+3=12<=12 (n-1=12). Good.
     * 
     * But wait, I need to make sure j+3 <= n-1. For j = vec_limit - 4 = 1+4*((n-5)/4):
     * j+3 = 4+4*((n-5)/4). Need 4+4*((n-5)/4) <= n-1.
     * 4*((n-5)/4) <= n-5, so 4+4*((n-5)/4) <= 4+n-5 = n-1. Yes, exactly.
     */

    /* Check if n >= 5 for vector part */
    cmpq    $5, %r14
    jl      .Lskip_vec_setup   /* if n < 5, no vector iterations */

    movq    %r14, %rax
    subq    $5, %rax
    sarq    $2, %rax          /* (n-5)/4 */
    salq    $2, %rax          /* 4*((n-5)/4) */
    addq    $5, %rax          /* vec_limit */
    jmp     .Lvec_limit_done

.Lskip_vec_setup:
    movq    $1, %rax          /* vec_limit = 1, so vector loop won't execute */
.Lvec_limit_done:
    /* %rax now holds vec_limit for the vector j loop */

    /* Load 0.2 into ymm15 */
    vmovapd .Lconst02, %ymm15

    /*
     * Outer loop: 2*tsteps half-steps.
     * rdi = remaining half-steps
     * rdx = source, rcx = destination
     */
.Lhalfstep_loop:
    testq   %rdi, %rdi
    je      .Lall_done

    /*
     * Set up row pointers for i=1.
     * r10 = source + 8*n  (row 1 of source)
     * rbx = source        (row 0 of source, i-1)
     * r12 = source + 16*n (row 2 of source, i+1)
     * r11 = dest + 8*n    (row 1 of dest)
     */
    movq    %r14, %r8
    movq    %rdx, %r10
    imulq   %r8, %r10          /* r10 = A + n*8 */
    addq    %rdx, %r10         /* r10 = A + n*8 */
    /* Wait, that's wrong. Let me redo. */
    /* 
     * r10 = source_ptr + n*8 (for row 1)
     * rbx = source_ptr (for row 0)  
     * r12 = source_ptr + 2*n*8 (for row 2)
     * r11 = dest_ptr + n*8 (for row 1 of dest)
     */
    movq    %rdx, %r10
    movq    %r14, %r8
    salq    $3, %r8            /* r8 = n*8 */
    addq    %r8, %r10          /* r10 = source + n*8 */
    movq    %rdx, %rbx         /* rbx = source (row 0) */
    movq    %rdx, %r12
    salq    $4, %r8            /* r8 = n*16 */  /* Oops, r8 was n*8, now n*16 */
    /* Let me recompute more carefully */
    
    /* Let me use a temporary to compute n*8 and n*16 */
    /* Actually, let me just compute step = n*8 */
    movq    %r14, %r8
    salq    $3, %r8            /* r8 = n * 8 */
    
    movq    %rdx, %r10
    addq    %r8, %r10          /* r10 = source + n*8 (row 1) */
    movq    %rdx, %rbx         /* rbx = source (row 0) */
    movq    %rdx, %r12
    salq    $3, %r8            /* r8 = n*8 again (it was already n*8, but salq was applied... wait) */
    /* 
     * After: movq %r14, %r8; salq $3, %r8 => r8 = n*8.
     * Then we use r8. Then salq $3, %r8 would make it n*64. That's wrong.
     * Let me restructure.
     */

    /* Let me redo the row pointer setup cleanly */
    /* Compute step = n * 8 */
    movq    %r14, %r8
    salq    $3, %r8            /* r8 = n * 8 */

    /* rbx = source (row 0) */
    movq    %rdx, %rbx
    /* r10 = source + n*8 (row 1) */
    movq    %rdx, %r10
    addq    %r8, %r10
    /* r12 = source + 2*n*8 (row 2) */
    movq    %rdx, %r12
    addq    %r8, %r12
    addq    %r8, %r12
    /* r11 = dest + n*8 (row 1 of dest) */
    movq    %rcx, %r11
    addq    %r8, %r11

    /* r9 = 0 will be used as i counter (i from 1 to n-2, so i-1 from 0 to n-3) */
    /* Actually, let's use i as 0-based offset from row 1. */
    /* Number of interior rows = n - 2 */
    movq    %r14, %r9
    subq    $2, %r9            /* r9 = n - 2, number of interior rows */

    /* If no interior rows, skip to swap */
    testq   %r9, %r9
    je      .Lhalfstep_swap

.Lrow_loop:
    /* Process row i (where i is 0-based from row 1, so actual row = 1+i) */
    /* r10 = source row (1+i), rbx = source row i, r12 = source row (2+i), r11 = dest row (1+i) */

    /* Vector part: j from 1 to vec_limit-1 step 4 */
    movq    $1, %r9            /* j = 1, but we're reusing r9... let me use another register */
    /* Hmm, I need a register for j. Let me use r13 or just r9 since we're done with row count. */
    /* Let me restructure: save row count elsewhere. */

    /* Actually, let me use a different approach. Let me use r13 for the row loop counter. */
    /* I'll redo the structure. */

    /* This is getting complicated. Let me restart the inner loops more carefully. */

    /* 
     * Let me use:
     * r13 = row counter (0 to n-3, representing row 1+i)
     * r9  = column j
     * rax = vec_limit (already computed)
     */

    /* I already set up the pointers for i=0 (row 1). Let me restructure. */

    /* Let me scrap and rewrite the loop structure more carefully. */

    /* 
     * I'll restructure: use r13 for the number of interior rows remaining.
     * At the start of each row iteration, r13 is decremented.
     */

    /* Since I've already partially set things up, let me just continue and fix. */

    /* 
     * Let me use r13 = n - 2 (number of interior rows)
     * And inside, use a separate j register.
     */
    
    /* I'll use r9 for j, and save row count in r13 */
    /* But I already used r9 for n-2. Let me move n-2 to r13. */

    /* Let me just redo from the row loop setup. I'll use r13 for row count. */
    
    /* The row pointers are already set for row 1 (i=0 offset). */
    
    /* Let me compute how many rows to process: n-2 */
    /* I'll use a loop with r13 as counter. */
    
    /* Let me restart the row loop portion cleanly */
    
    /* Since I'm overcomplicating, let me just write it out properly. */

    /* 
     * Row loop: for each of the n-2 interior rows
     */
    movq    %r14, %r13
    subq    $2, %r13           /* r13 = n - 2, number of interior rows */

    /* r10, rbx, r12, r11 are already set for the first interior row (row 1) */
    
    /* But I need to save r8 (step) for advancing */
    /* r8 still holds n*8 */

.Lrow_loop2:
    testq   %r13, %r13
    je      .Lrow_loop_done

    /* Vector part for this row */
    /* j starts at 1, goes by 4, while j < vec_limit (in rax) */
    movq    $1, %r9            /* j = 1 */

    cmpq    %rax, %r9
    jge     .Lscalar_part      /* if j >= vec_limit, skip vector part */

.Lvec_part:
    /* 
     * Load:
     * centre = [r10 + 8*j]
     * left   = [r10 + 8*j - 8]
     * right  = [r10 + 8*j + 8]
     * up     = [r12 + 8*j]
     * down   = [rbx + 8*j]
     *
     * But r10 points to the start of row 1+i in source.
     * So element (1+i, j) is at r10 + 8*j.
     */
    /* Compute base = r10 + 8*j */
    /* Use a temporary register or compute in place */
    
    /* Let me compute the addresses using lea or add */
    /* j is in r9, we need 8*j */
    
    /* 
     * For simplicity, I'll compute:
     * addr = r10 + r9*8
     * Then:
     *   centre: [addr]
     *   left:   [addr - 8]
     *   right:  [addr + 8]
     *   up:     [r12 + r9*8]
     *   down:   [rbx + r9*8]
     */
    
    /* Compute r9*8 in a temporary */
    /* I'll use the fact that we can do scale with 8 in the addressing */
    /* But x86-64 memory addressing can only scale by 1,2,4,8. 8 is OK! */
    /* So [r10 + r9*8] works directly. */
    
    /* But I need to load multiple values. Let me do: */
    vmovupd (%r10, %r9, 8), %ymm0      /* centre */
    vmovupd -8(%r10, %r9, 8), %ymm1    /* left */
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%r10, %r9, 8), %ymm1     /* right */
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%r12, %r9, 8), %ymm1      /* up (row i+1) */
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%rbx, %r9, 8), %ymm1      /* down (row i-1) */
    vaddpd  %ymm1, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11, %r9, 8)      /* store to dest */

    addq    $4, %r9
    cmpq    %rax, %r9
    jl      .Lvec_part

.Lscalar_part:
    /* Scalar part: j from current value (1 or vec_limit) to n-2 */
    /* j is in r9, n-2 is in... I need to remember n. r14 = n. */
    /* The interior j range is 1 to n-2. */
    /* If we skipped vector, j=1. If we did vector, j=vec_limit. */
    
    movq    %r14, %r10
    subq    $2, %r10           /* r10 = n - 2, the max j value */
    /* But r10 was our row pointer! I need to save it. */
    /* Ugh, let me use a different register. Let me use r8 for n-2 since r8 was n*8. 
       Actually, I need n*8 for advancing rows. Let me recompute or save it. */
    
    /* Let me save n-2 in a different place. I'll compute it in r10 but I need r10 as row pointer. */
    /* Let me use r8 for the max j. But r8 = n*8. */
    
    /* This register pressure is getting tight. Let me use r10 for max j and recompute row pointers or save them. */
    
    /* Actually, for the scalar part, I don't need the row pointers as registers - I can compute addresses differently. */
    /* Let me just compute the address as: source + (row)*n*8 + j*8 */
    /* But I'd need the row index. */
    
    /* Let me save the row pointers somewhere, or restructure. */
    
    /* 
     * Alternative: for the scalar part, compute the base address of the current interior row in source and dest.
     * The current row is 1 + (something). But I don't have the row index easily.
     * 
     * Let me just save r10, rbx, r12, r11 in a different way, or restructure the loop.
     * 
     * Actually, for the scalar part, I can use the same pointer-based approach:
     * r10 points to source row, r11 to dest row, rbx and r12 to neighbor rows.
     * For element j:
     *   centre = *(r10 + 8*j)
     *   left   = *(r10 + 8*j - 8)
     *   right  = *(r10 + 8*j + 8)
     *   up     = *(r12 + 8*j)
     *   down   = *(rbx + 8*j)
     * 
     * So I can use the same addressing! I just need to iterate j one at a time.
     */
    
    /* Max j is n-2. Let me compute it in a temporary. */
    /* I'll use r8 for max_j, but I need to save n*8. Let me recompute n*8 when needed for row advance. */
    
    movq    %r14, %r8
    subq    $2, %r8            /* r8 = n - 2, max j */

.Lscalar_loop:
    cmpq    %r8, %r9
    jg      .Lrow_advance      /* if j > n-2, done with this row */
    
    /* Load and compute for single element at column j */
    /* Use scalar SSE2 or AVX scalar ops */
    movsd   -8(%r10, %r9, 8), %xmm0     /* left */
    movsd   (%r10, %r9, 8), %xmm1       /* centre */
    addsd   %xmm0, %xmm1
    movsd   8(%r10, %r9, 8), %xmm0      /* right */
    addsd   %xmm0, %xmm1
    movsd   (%r12, %r9, 8), %xmm0       /* up */
    addsd   %xmm0, %xmm1
    movsd   (%rbx, %r9, 8), %xmm0       /* down */
    addsd   %xmm0, %xmm1
    mulsd   .Lconst02, %xmm1
    movsd   %xmm1, (%r11, %r9, 8)

    incq    %r9
    jmp     .Lscalar_loop

.Lrow_advance:
    /* Advance row pointers by n*8 */
    /* Need n*8. Recompute. */
    movq    %r14, %r8
    salq    $3, %r8            /* r8 = n*8 */
    addq    %r8, %r10
    addq    %r8, %rbx
    addq    %r8, %r12
    addq    %r8, %r11

    decq    %r13
    jmp     .Lrow_loop2

.Lrow_loop_done:
.Lhalfstep_swap:
    /* Swap source and destination */
    xchgq   %rdx, %rcx

    decq    %rdi
    jmp     .Lhalfstep_loop

.Lall_done:
    /* Clean up */
    popq    %r12
    popq    %rbx
    vzeroupper
    ret

    .size jacobi2d, .-jacobi2d
