/*
 * jacobi2d - 2D Jacobi relaxation
 *
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * System V calling convention:
 *   rdi = tsteps
 *   rsi = n
 *   rdx = A
 *   rcx = B
 */

    .text
    .globl jacobi2d
    .type   jacobi2d, @function

jacobi2d:
    push    %rbx
    push    %r12

    /* rdi = 2 * tsteps (number of half-steps) */
    shl     $1, %rdi

    /*
     * rdx = source base, rcx = destination base
     * We'll iterate half-steps, swapping source and destination each time.
     */

    /*
     * Pre-broadcast 0.2 into ymm15.
     * 0.2 in double: 0x3FC999999999999A
     */
    vmovsd  0x8(%rip), %xmm0   /* load 0.2 */
    vbroadcastsd %xmm0, %ymm15

half_step_loop:
    /*
     * rdx = src, rcx = dst
     * n = rsi
     *
     * Set up row pointers:
     *   rbx  = src row i-1 (for i=1, this is row 0)
     *   r10  = src row i   (for i=1, this is row 1)
     *   r12  = src row i+1 (for i=1, this is row 2)
     *   r11  = dst row i   (for i=1, this is row 1)
     *
     * Row stride = 8 * n bytes
     */

    /* row_stride = 8 * n */
    lea     0(%rsi,%rsi,7), %rax
    shl     $3, %rax            /* rax = 8 * n */

    /* row 1 pointer: base + 8*n */
    lea     (%rdx,%rax), %r10   /* src row 1 */
    lea     (%rcx,%rax), %r11   /* dst row 1 */
    lea     (%rdx), %rbx        /* src row 0 */
    lea     (%rdx,%rax,2), %r12 /* src row 2 */

    /*
     * r8 = i = 1
     * Interior rows: i = 1 to n-2
     * We loop while i < n-1, i.e., i <= n-2
     */
    mov     $1, %r8
    /* n_minus_1 = n - 1; loop while i < n_minus_1 */
    lea     -1(%rsi), %r9       /* r9 = n - 1, used as upper bound for i */

row_loop:
    /*
     * Vector part: j from 1 to (n-1) - 4, step 4
     * i.e., j < n - 4, but we need at least 4 interior columns.
     * Interior columns are 1 to n-2, count = n-2.
     * Number of 4-wide vector groups = floor((n-2) / 4)
     * But we need columns j, j-1, j+1 to be valid.
     * For the vector at column j (processing 4 elements at columns j, j+1, j+2, j+3),
     * we need j-1 >= 1 and j+3 <= n-2, so j >= 2 and j+3 <= n-2, i.e., j <= n-5.
     * Wait, let me reconsider.
     *
     * We process 4 consecutive columns. Let the first column be j.
     * The four columns are j, j+1, j+2, j+3.
     * For each of these, we need left (col-1) and right (col+1) neighbours.
     * So we need j-1 >= 1 => j >= 2, and (j+3)+1 <= n-2 => j <= n-6.
     *
     * Hmm, but the plan says "j from 1 while j < rax, step 4" where rax = 1 + ((n-2) & -4).
     * Let me re-read the plan.
     *
     * Plan: "rax the end of the vector part, 1 + ((n - 2) & -4)"
     * So rax = 1 + ((n-2) & ~3), which is the largest number <= n-1 that is 1 mod 4.
     * Wait, (n-2) & -4 rounds n-2 down to a multiple of 4. Then +1.
     * If n-2 = 10, (n-2)&-4 = 8, rax = 9. So j goes 1, 5, 9... but j < 9, so j=1,5.
     * At j=5, we process columns 5,6,7,8. Right neighbour of col 8 is col 9 = n-2+1? n=12, n-2=10, so col 9 <= 10, ok. Left of col 5 is col 4 >= 1, ok.
     * If n-2 = 7, (n-2)&-4 = 4, rax = 5. j goes 1,5... j<5 so j=1. Process cols 1,2,3,4. Left of 1 is 0, which is border! That's wrong.
     *
     * Actually, let me think again. The plan says the vector part loads from column j-1, j, j+1 for each of the 4 elements. If we use YMM registers to hold 4 doubles, and we want to compute for columns j, j+1, j+2, j+3, we need:
     * - Centre: columns j..j+3 (load from row pointer + 8*j)
     * - Left: columns j-1..j+2 (load from row pointer + 8*(j-1))
     * - Right: columns j+1..j+4 (load from row pointer + 8*(j+1))
     * - Up: columns j..j+3 from row i-1
     * - Down: columns j..j+3 from row i+1
     *
     * So we need j-1 >= 1, meaning j >= 2. And j+4 <= n-1 (since right neighbour of j+3 is j+4, which must be <= n-1 for it to be interior or border... wait, right neighbour of column j+3 is column j+4. For column j+3 to be interior, j+3 <= n-2, so j+4 <= n-1. The right neighbour at column j+4 can be at the border (column n-1 is the last interior... no, border is 0 and n-1).
     *
     * Interior columns: 1 to n-2.
     * Right neighbour of column c is c+1. For c <= n-2, c+1 <= n-1, which is the last column (border). That's fine, we're just reading it.
     * Left neighbour of column c is c-1. For c >= 1, c-1 >= 0, which is the first column (border). Fine.
     *
     * So the constraint is: the 4 columns j..j+3 must all be interior, i.e., j >= 1 and j+3 <= n-2.
     * So j >= 1 and j <= n-5.
     *
     * With step 4 starting from j=1: j = 1, 5, 9, ...
     * We need j <= n-5.
     *
     * The plan's formula rax = 1 + ((n-2) & -4) seems off. Let me just compute the number of vector iterations directly.
     *
     * Actually, I think the plan meant: process columns in groups of 4 starting from column 1. The vector iteration covers 4 columns at a time. The maximum j (first column of a group) such that all 4 columns are interior: j+3 <= n-2, so j <= n-5.
     * Number of groups = floor((n-2 - 1) / 4) + 1 if n-2 >= 1... this is getting complicated.
     *
     * Let me just use a simple approach: vector loop while j + 3 < n-1, i.e., j <= n-4... no.
     *
     * Let me define: n_int = n - 2 (number of interior columns)
     * Vector iterations: while 4*j + 3 < n_int, i.e., j < (n_int - 3) / 4...
     *
     * Simpler: just loop with j starting at 1, step 4, while j + 3 <= n - 2.
     * Condition: j <= n - 5.
     */

    /* r10 = src row i, rbx = src row i-1, r12 = src row i+1, r11 = dst row i */
    /* rsi = n */

    /*
     * Vector part:
     * Start at j = 1
     * While j + 3 <= n - 2 (i.e., j <= n - 5)
     */
    lea     -5(%rsi), %rax     /* rax = n - 5 */
    mov     $1, %r9            /* r9 = j = 1 */

    /* Check if we can do vector: need n - 5 >= 1, i.e., n >= 6 */
    cmp     $1, %rax
    jl      .Lscalar_start

vector_loop:
    /*
     * j is in r9
     * Offset = 8 * j
     */
    lea     0(%rsi), %r10      /* temporary, we'll use lea with scaling */
    /*
     * Actually, let me compute offsets.
     * src row i pointer is r10. We need r10 + 8*j, r10 + 8*(j-1), r10 + 8*(j+1)
     * src row i-1 pointer is rbx. We need rbx + 8*j
     * src row i+1 pointer is r12. We need r12 + 8*j
     * dst row i pointer is r11. We need r11 + 8*j
     */

    /* offset = 8 * j */
    mov     %r9, %rax
    shl     $3, %rax           /* rax = 8*j */

    /* Load centre: [r10 + 8*j] to ymm0 */
    vmovupd (%r10,%rax), %ymm0

    /* Load left: [r10 + 8*(j-1)] = [r10 + 8*j - 8] to ymm1 */
    vmovupd -8(%r10,%rax), %ymm1

    /* Load right: [r10 + 8*(j+1)] = [r10 + 8*j + 8] to ymm2 */
    vmovupd 8(%r10,%rax), %ymm2

    /*
     * sum = ymm0 + ymm1 + ymm2
     */
    vaddpd  %ymm1, %ymm0, %ymm0   /* ymm0 = centre + left */
    vaddpd  %ymm2, %ymm0, %ymm0   /* ymm0 = centre + left + right */

    /* Load up: [rbx + 8*j] to ymm1 */
    vmovupd (%rbx,%rax), %ymm1
    /* Load down: [r12 + 8*j] to ymm2 */
    vmovupd (%r12,%rax), %ymm2

    /* Add up and down */
    vaddpd  %ymm1, %ymm0, %ymm0   /* ymm0 += up */
    vaddpd  %ymm2, %ymm0, %ymm0   /* ymm0 += down */

    /* Multiply by 0.2 */
    vmulpd  %ymm15, %ymm0, %ymm0

    /* Store to dst: [r11 + 8*j] */
    vmovupd %ymm0, (%r11,%rax)

    /* Advance j by 4 */
    add     $4, %r9
    cmp     %rax, %r9              /* compare j with n-5 */
    jle     .Lvector_check_end

.Lvector_check_end:
    /* Check if next j + 3 <= n-2, i.e., j <= n-5 */
    lea     -5(%rsi), %rax
    cmp     %rax, %r9
    jle     .Lvector_loop_body

    jmp     .Lscalar_start

.Lvector_loop_body:
    /*
     * j is in r9
     * offset = 8 * j
     */
    mov     %r9, %rax
    shl     $3, %rax

    vmovupd (%r10,%rax), %ymm0
    vmovupd -8(%r10,%rax), %ymm1
    vmovupd 8(%r10,%rax), %ymm2

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0

    vmovupd (%rbx,%rax), %ymm1
    vmovupd (%r12,%rax), %ymm2

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0

    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rax)

    add     $4, %r9
    lea     -5(%rsi), %rax
    cmp     %rax, %r9
    jle     .Lvector_loop_body

.Lscalar_start:
    /*
     * Scalar part: process remaining interior columns.
     * j starts at whatever it is now (either 1 if no vector part, or after the last vector group).
     * Loop while j < n - 1, i.e., j <= n - 2.
     */

    /* If we did vector part, r9 is the next j. If not, r9 = 1. */
    /* But wait, if we didn't enter vector loop, r9 = 1. Good. */
    /* If we did enter, r9 is the first j where j > n-5, which means j + 3 > n-2.
       But we need to make sure r9 is at least 1 and we haven't overshot. */

    /* Actually, the vector loop exits when r9 > n-5. But the last valid vector j was r9-4.
       So the next scalar j should be r9-4+4 = r9? No, the vector group at j=r9-4 processed columns r9-4..r9-1.
       So the next unprocessed column is r9. That's correct. */

    /* But we need to handle the case where we never entered the vector loop.
       In that case, r9 = 1. */

    /*
     * Scalar loop: while r9 < n-1
     */
.Lscalar_loop:
    lea     -1(%rsi), %rax
    cmp     %rax, %r9
    jge     .Lrow_done

    /*
     * offset = 8 * r9
     */
    mov     %r9, %rax
    shl     $3, %rax

    /*
     * centre = [r10 + offset]
     * left   = [r10 + offset - 8]
     * right  = [r10 + offset + 8]
     * up     = [rbx + offset]
     * down   = [r12 + offset]
     */
    movsd   (%r10,%rax), %xmm0
    movsd   -8(%r10,%rax), %xmm1
    movsd   8(%r10,%rax), %xmm2

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0

    movsd   (%rbx,%rax), %xmm1
    movsd   (%r12,%rax), %xmm2

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0

    mulsd   0x18(%rip), %xmm0   /* multiply by 0.2 */

    movsd   %xmm0, (%r11,%rax)

    add     $1, %r9
    jmp     .Lscalar_loop

.Lrow_done:
    /*
     * Advance to next row.
     */
    lea     (%rdx,%rsi,8), %rax  /* 8*n */
    add     %rax, %rbx
    add     %rax, %r10
    add     %rax, %r12
    add     %rax, %r11

    add     $1, %r8

    lea     -1(%rsi), %rax
    cmp     %rax, %r8
    jl      .Lrow_loop_body

    jmp     .Lhalf_step_done

.Lrow_loop_body:
    /*
     * Reset j for the next row.
     * We need to re-determine where to start.
     * For simplicity, always restart from j=1 for each row.
     * This is correct because every row has the same structure.
     */
    mov     $1, %r9

    /* Check if vector part is possible */
    lea     -5(%rsi), %rax
    cmp     $1, %rax
    jl      .Lscalar_loop

    /* Vector loop for this row */
.Lrow_vector:
    lea     -5(%rsi), %rax
    mov     %r9, %rcx
    shl     $3, %rcx

    vmovupd (%r10,%rcx), %ymm0
    vmovupd -8(%r10,%rcx), %ymm1
    vmovupd 8(%r10,%rcx), %ymm2

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0

    vmovupd (%rbx,%rcx), %ymm1
    vmovupd (%r12,%rcx), %ymm2

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0

    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rcx)

    add     $4, %r9
    cmp     %rax, %r9
    jle     .Lrow_vector

    jmp     .Lscalar_loop

.Lhalf_step_done:
    /* Swap source and destination */
    xchg    %rdx, %rcx

    /* Check if more half-steps */
    dec     %rdi
    jne     .Lhalf_step_body

    /* Done */
    vzeroupper
    pop     %r12
    pop     %rbx
    ret

.Lhalf_step_body:
    /*
     * Re-initialize row pointers for the next half-step.
     * rdx = src, rcx = dst
     */
    /* rsi = n */
    lea     0(%rsi,%rsi,7), %rax
    shl     $3, %rax            /* rax = 8*n */

    lea     (%rdx,%rax), %r10
    lea     (%rcx,%rax), %r11
    lea     (%rdx), %rbx
    lea     (%rdx,%rax,2), %r12

    mov     $1, %r8
    lea     -1(%rsi), %r9

    jmp     .Lrow_loop

    .section .rodata
    .align 8
.Lzero_point_two:
    .double 0.2

    .size jacobi2d, .-jacobi2d
