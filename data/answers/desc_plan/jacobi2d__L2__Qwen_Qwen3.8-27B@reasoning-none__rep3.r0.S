/*
 * jacobi2d - 5-point Jacobi stencil implementation using AVX2
 *
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * System V x86-64 calling convention:
 *   rdi = tsteps
 *   rsi = n
 *   rdx = A
 *   rcx = B
 *
 * A and B are n x n matrices, row-major.
 * Interior points: 1 <= i, j <= n-2
 *
 * Each step:
 *   B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
 *   A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
 */

    .text
    .globl jacobi2d
    .type jacobi2d, @function

/* Constant 0.2 as a double */
    .section .rodata
    .align 8
.Lconst_0_2:
    .double 0.2

    .section .text
    .align 16

jacobi2d:
    /*
     * Register allocation:
     * rdi  = step counter (tsteps)
     * rsi  = n
     * rdx  = A base
     * rcx  = B base
     * r8   = i (row index)
     * r9   = j (for scalar tail, not used in vector loop directly)
     * r10  = A row base offset (i * stride) - actually we'll compute addresses on the fly
     * r11  = B row base offset
     * r12  = stride = n * 8 (callee-saved, must save)
     *
     * We'll use:
     * r13 = interior_count = n - 2
     * r14 = full_vec_count = interior_count / 8
     * r15 = remainder = interior_count % 8
     *
     * Actually, let me reconsider the register plan to be cleaner.
     */

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r16
    pushq   %r17
    subq    $32, %rsp          /* red zone + alignment */

    /* Save arguments to callee-saved / local registers */
    movq    %rdi, %r16         /* r16 = tsteps */
    movq    %rsi, %r17         /* r17 = n */
    movq    %rdx, %rbx         /* rbx = A base */
    movq    %rcx, %r12         /* r12 = B base */

    /* Compute stride = n * 8 bytes */
    leaq    (%r17, %r17, 7), %r13    /* r13 = n * 8 */
    /* Wait: (r17 + r17*7) = r17*8. Yes. */
    
    /* Actually let's use: stride = n * 8 */
    movq    %r17, %r14
    shlq    $3, %r14                 /* r14 = n * 8 = stride */
    
    /* r15 = interior count = n - 2 */
    leaq    -2(%r17), %r15           /* r15 = n - 2 */
    
    /* full_vec_count = interior_count / 8 */
    movq    %r15, %r9
    shrq    $3, %r9                  /* r9 = (n-2) / 8 */
    
    /* remainder = interior_count % 8 */
    movq    %r15, %r10
    andq    $7, %r10                 /* r10 = (n-2) % 8 */

    /* Load 0.2 constant */
    vmovapd .Lconst_0_2, %ymm0

    /* 
     * Main loop over tsteps
     * r16 = step counter
     */

    /* If tsteps <= 0, just return (though guaranteed >= 1) */
    cmpq    $0, %r16
    jle     .Ldone

.Lstep_loop:
    /* For each row i from 1 to n-2 */
    movq    $1, %r8                  /* r8 = i = 1 */

    /*
     * Row loop: i goes from 1 to n-2 inclusive
     * i_max = n - 2 = r15
     */
.Lrow_loop:
    /*
     * For row i (r8):
     * A_row    = A + i * stride
     * A_row_up   = A + (i-1) * stride
     * A_row_down = A + (i+1) * stride
     * B_row    = B + i * stride
     * B_row_up   = B + (i-1) * stride
     * B_row_down = B + (i+1) * stride
     *
     * Interior starts at column j=1, so offset from row base is 1*8 = 8 bytes
     *
     * Let's compute base addresses:
     * a_row_base = rbx + r8 * r14
     * b_row_base = r12 + r8 * r14
     */
    movq    %r8, %r11
    imulq   %r14, %r11               /* r11 = i * stride */
    
    leaq    (%rbx, %r11), %rax       /* rax = A + i*stride (A current row) */
    leaq    (%r12, %r11), %rcx       /* rcx = B + i*stride (B current row) */
    
    /* A row above: (i-1) * stride */
    leaq    -1(%r8), %r11
    imulq   %r14, %r11               /* r11 = (i-1) * stride */
    leaq    (%rbx, %r11), %rdi       /* rdi = A + (i-1)*stride */
    
    /* A row below: (i+1) * stride */
    leaq    1(%r8), %r11
    imulq   %r14, %r11               /* r11 = (i+1) * stride */
    leaq    (%rbx, %r11), %rsi       /* rsi = A + (i+1)*stride */
    
    /* B row above: (i-1) * stride */
    leaq    -1(%r8), %r11
    imulq   %r14, %r11
    leaq    (%r12, %r11), %rdx       /* rdx = B + (i-1)*stride */
    
    /* B row below: (i+1) * stride */
    leaq    1(%r8), %r11
    imulq   %r14, %r11
    leaq    (%r12, %r11), %r8        /* r8 = B + (i+1)*stride -- wait, r8 is i! */
    
    /* Oops, clobbered r8. Let me fix the register usage. */
    /* I need to preserve r8 (i) through the row processing. Let me use different temp regs. */
    
    /* Actually, I already used r8 for i. Let me re-plan:
       Use r11, rax, rcx, rdi, rsi as temporaries, but I need r8 to persist.
       The issue is I'm using r8 as both loop counter AND as a temporary for address calc.
       
       Let me redo: save i in a separate register, use other temps for address calc.
    */
    
    /* Restart row processing with proper register management */
    /* r8 = i (must preserve) */
    
    /* Compute offsets using r11 as temp */
    movq    %r8, %r11
    imulq   %r14, %r11               /* r11 = i * stride */
    leaq    (%rbx, %r11), %rax       /* rax = A row i */
    leaq    (%r12, %r11), %rcx       /* rcx = B row i */
    
    leaq    -1(%r8), %r11
    imulq   %r14, %r11
    leaq    (%rbx, %r11), %rdi       /* rdi = A row i-1 */
    leaq    (%r12, %r11), %rsi       /* rsi = B row i-1 */
    
    leaq    1(%r8), %r11
    imulq   %r14, %r11
    leaq    (%rbx, %r11), %rdx       /* rdx = A row i+1 */
    leaq    (%r12, %r11), %r11       /* r11 = B row i+1 */
    
    /*
     * Now:
     *   rax  = A + i*stride       (A current row)
     *   rcx  = B + i*stride       (B current row)
     *   rdi  = A + (i-1)*stride   (A row above)
     *   rsi  = B + (i-1)*stride   (B row above)
     *   rdx  = A + (i+1)*stride   (A row below)
     *   r11  = B + (i+1)*stride   (B row below)
     *
     * Interior elements start at byte offset 8 (j=1) from row base.
     *
     * Vector part: process r9 full vectors of 8 doubles each
     * Starting offset = 8 (for j=1)
     * Each vector covers 64 bytes
     *
     * For vector chunk starting at byte offset off within the interior:
     *   A[i][j..j+7]   at rax + off + 8       (off=0 for first chunk, j=1)
     *   A[i][j-1..j+6] at rax + off + 8 - 8   = rax + off
     *   A[i][j+1..j+8] at rax + off + 8 + 8   = rax + off + 16
     *   A[i+1][j..j+7] at rdx + off + 8
     *   A[i-1][j..j+7] at rdi + off + 8
     *
     * Wait, let me think more carefully.
     * 
     * For a chunk starting at column j0 (j0 >= 1):
     *   Element A[i][j0] is at rax + j0*8
     *   Element A[i][j0-1] is at rax + (j0-1)*8 = rax + j0*8 - 8
     *   Element A[i][j0+1] is at rax + (j0+1)*8 = rax + j0*8 + 8
     *
     * For 8 elements starting at j0:
     *   A[i][j0..j0+7]   loads from rax + j0*8, 64 bytes
     *   A[i][j0-1..j0+6] loads from rax + (j0-1)*8, 64 bytes
     *   A[i][j0+1..j0+8] loads from rax + (j0+1)*8, 64 bytes
     *
     * For the first chunk, j0=1:
     *   Center: rax + 8
     *   Left:   rax + 0
     *   Right:  rax + 16
     *
     * For the second chunk, j0=9:
     *   Center: rax + 72
     *   Left:   rax + 64
     *   Right:  rax + 80
     *
     * So in general, for chunk k (0-indexed), j0 = 1 + 8*k:
     *   Center offset from rax = (1 + 8k)*8 = 8 + 64k
     *   Left offset  = 8 + 64k - 8 = 64k
     *   Right offset = 8 + 64k + 8 = 16 + 64k
     *
     * So:
     *   left_base  = rax + 64*k
     *   center_base = rax + 8 + 64*k
     *   right_base  = rax + 16 + 64*k
     *
     * Similarly for rows above/below:
     *   above_center = rdi + 8 + 64*k
     *   below_center = rdx + 8 + 64*k
     */
    
    /* Vector loop for this row */
    movq    $0, %r9                  /* r9 = k, chunk index */
    /* Wait, r9 was set to (n-2)/8 earlier. Let me use a different counter. */
    
    /* I'll use r10 as the chunk counter, but r10 was set to remainder.
       Let me just use a local counter. Let me restructure. */
    
    /* Actually, let me just reload the counts inside the row loop or keep them.
       r9 = (n-2)/8 (full vectors per row)
       r10 = (n-2)%8 (remainder)
       These are invariant across rows and steps, so I can keep them.
       
       But I used r9 and r10 before. Let me use separate counters.
    */
    
    /* Let me use:
       - A register for chunk counter: let's say %r11 won't work (in use). 
         Use a temp on stack or reuse. Actually, I can use %ecx, %edx, etc. as 32-bit temps.
         Or better, let me just use %r13, %r14, %r15 more carefully.
       
       New plan for registers during row processing:
       - r8  = i (loop var, preserve)
       - r14 = stride (n*8, preserve from outer)
       - r9  = num_full_vecs = (n-2)/8 (preserve)
       - r10 = remainder = (n-2)%8 (preserve)
       - rax = A row i
       - rcx = B row i  
       - rdi = A row i-1
       - rsi = B row i-1
       - rdx = A row i+1
       - r11 = B row i+1
       - r12 = B base (preserve)
       - rbx = A base (preserve)
       - r13, r14, r15, r16, r17 = other preserved regs
       
       For the vector loop, I need a counter. Let me use %ecx (32-bit) as chunk counter.
    */
    
    /* Vector part: k from 0 to r9-1 */
    movl    $0, %ecx                 /* ecx = chunk counter k */
    cmpq    $0, %r9
    je      .Lscalar_tail            /* skip if no full vectors */

.Lvec_chunk:
    /* Compute offsets for chunk k (ecx) */
    movq    %rcx, %r13               /* temp: k as 64-bit */
    imulq   $64, %r13                /* r13 = k * 64 */
    
    /* Left offset: k*64 */
    /* Center offset: k*64 + 8 */
    /* Right offset: k*64 + 16 */
    
    /* Load for B-from-A: */
    /* A[i][j-1..j+6]   : rax + k*64 */
    vmovapd (%rax, %r13), %ymm1
    /* A[i][j..j+7]     : rax + k*64 + 8 */
    vmovapd 8(%rax, %r13), %ymm2
    /* A[i][j+1..j+8]   : rax + k*64 + 16 */
    vmovapd 16(%rax, %r13), %ymm3
    /* A[i-1][j..j+7]   : rdi + k*64 + 8 */
    vmovapd 8(%rdi, %r13), %ymm4
    /* A[i+1][j..j+7]   : rdx + k*64 + 8 */
    vmovapd 8(%rdx, %r13), %ymm5
    
    /* Sum: ymm1 + ymm2 + ymm3 + ymm4 + ymm5 */
    vaddpd  %ymm2, %ymm1, %ymm6
    vaddpd  %ymm3, %ymm6, %ymm6
    vaddpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm5, %ymm6, %ymm7
    
    /* Multiply by 0.2 */
    vmulpd  %ymm0, %ymm7, %ymm7
    
    /* Store to B[i][j..j+7]: rcx + k*64 + 8 */
    vmovapd %ymm7, 8(%rcx, %r13)
    
    /* Now compute A from B for this chunk */
    /* B[i][j-1..j+6]   : rcx + k*64 */
    vmovapd (%rcx, %r13), %ymm1
    /* B[i][j..j+7]     : rcx + k*64 + 8 */
    vmovapd 8(%rcx, %r13), %ymm2
    /* B[i][j+1..j+8]   : rcx + k*64 + 16 */
    vmovapd 16(%rcx, %r13), %ymm3
    /* B[i-1][j..j+7]   : rsi + k*64 + 8 */
    vmovapd 8(%rsi, %r13), %ymm4
    /* B[i+1][j..j+7]   : r11 + k*64 + 8 */
    vmovapd 8(%r11, %r13), %ymm5
    
    /* Sum */
    vaddpd  %ymm2, %ymm1, %ymm6
    vaddpd  %ymm3, %ymm6, %ymm6
    vaddpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm5, %ymm6, %ymm7
    
    /* Multiply by 0.2 */
    vmulpd  %ymm0, %ymm7, %ymm7
    
    /* Store to A[i][j..j+7]: rax + k*64 + 8 */
    vmovapd %ymm7, 8(%rax, %r13)
    
    /* Next chunk */
    incl    %ecx
    cmpq    %r9, %rcx
    jl      .Lvec_chunk

.Lscalar_tail:
    /*
     * Scalar tail: process remaining r10 elements
     * Starting column: 1 + 8 * r9
     * For each j from (1 + 8*r9) to (n-2):
     *   Compute B[i][j] from A neighbors
     *   Compute A[i][j] from B neighbors
     */
    /* Compute starting j for scalar tail */
    movq    %r9, %r13
    shlq    $3, %r13                 /* r13 = r9 * 8 */
    leaq    1(%r13), %r13            /* r13 = 1 + 8*r9 = starting j */
    
    /* End j = n-2 = r15... wait, r15 was set to n-2 earlier */
    /* Actually I set r15 = n-2 at the start. Let me verify.
       Yes: leaq -2(%r17), %r15  => r15 = n-2 */
    
    cmpq    %r15, %r13
    jge     .Lnext_row               /* no scalar elements if start >= end */

.Lscalar_loop:
    /* r13 = current j */
    movq    %r13, %r14
    imulq   $8, %r14                 /* r14 = j * 8 (byte offset in row) */
    
    /* Compute B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j]) */
    vmovsd  (%rax, %r14), %xmm1      /* A[i][j] */
    vmovsd  -8(%rax, %r14), %xmm2    /* A[i][j-1] */
    vmovsd  8(%rax, %r14), %xmm3     /* A[i][j+1] */
    vmovsd  (%rdx, %r14), %xmm4      /* A[i+1][j] */
    vmovsd  (%rdi, %r14), %xmm5      /* A[i-1][j] */
    
    vaddsd  %xmm2, %xmm1, %xmm6
    vaddsd  %xmm3, %xmm6, %xmm6
    vaddsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm7
    vmulsd  .Lconst_0_2, %xmm7, %xmm7
    
    vmovsd  %xmm7, (%rcx, %r14)      /* B[i][j] = result */
    
    /* Compute A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j]) */
    vmovsd  (%rcx, %r14), %xmm1      /* B[i][j] */
    vmovsd  -8(%rcx, %r14), %xmm2    /* B[i][j-1] */
    vmovsd  8(%rcx, %r14), %xmm3     /* B[i][j+1] */
    vmovsd  (%r11, %r14), %xmm4      /* B[i+1][j] */
    vmovsd  (%rsi, %r14), %xmm5      /* B[i-1][j] */
    
    vaddsd  %xmm2, %xmm1, %xmm6
    vaddsd  %xmm3, %xmm6, %xmm6
    vaddsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm7
    vmulsd  .Lconst_0_2, %xmm7, %xmm7
    
    vmovsd  %xmm7, (%rax, %r14)      /* A[i][j] = result */
    
    incq    %r13
    cmpq    %r15, %r13
    jle     .Lscalar_loop             /* continue while j <= n-2 */

.Lnext_row:
    /* Next row */
    incq    %r8
    cmpq    %r15, %r8
    jle     .Lrow_loop

    /* Next step */
    decq    %r16
    cmpq    $0, %r16
    jg      .Lstep_loop

.Ldone:
    addq    $32, %rsp
    popq    %r17
    popq    %r16
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret

    .size jacobi2d, .-jacobi2d
