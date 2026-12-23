/*
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * GNU assembler, AT&T syntax, x86-64 System V.
 * Performs the two-phase Jacobi 5-point stencil tsteps times.
 * Only interior elements (1 <= i, j <= n-2) of both arrays are written.
 *
 * Register usage:
 *   rbp - remaining tsteps
 *   r12 - n
 *   r13 - source array (swapped with r14 between the two passes)
 *   r14 - destination array
 *   r10 - scalar tail count, (n-2) & 3
 *   r9  - pass counter (2 passes per time step)
 *   r8  - row counter (n-2 rows per pass)
 *   rsi - pointer to 'up'    neighbor  (src row i-1, current column)
 *   rdx - pointer to center            (src row i,   current column)
 *   rdi - pointer to 'down'  neighbor  (src row i+1, current column)
 *   rcx - destination store pointer              (dst row i,   current column)
 *   rax - scalar inner loop counter
 *   r15 - vector loop counter
 *   ymm14 - broadcast constant 0.2
 */
    .text
    .p2align 4
    .globl jacobi2d
    .type jacobi2d, @function
jacobi2d:
    push %rbp
    mov  %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %rbp              /* tsteps */
    mov %rsi, %r12              /* n */
    mov %rdx, %r13              /* src = A */
    mov %rcx, %r14              /* dst = B */

    /* scalar tail count = (n - 2) & 3 (same for every pass/row) */
    mov %r12, %r10
    sub $2, %r10
    and $3, %r10

    vbroadcastsd .Ltwo_tenths(%rip), %ymm14

.Ltime_loop:
    mov $2, %r9                 /* two passes per time step */

.Lpass_loop:
    /*
     * Initialize per-row pointers at interior column 1.
     *   up    = &src[0][1]
     *   mid   = &src[1][1]
     *   down  = &src[2][1]
     *   store = &dst[1][1]
     */
    lea 8(%r13), %rsi
    lea 8(%r13,%r12,8), %rdx
    lea (%rdx,%r12,8), %rdi
    lea 8(%r14,%r12,8), %rcx

    mov %r12, %r8
    sub $2, %r8                 /* number of interior rows */

.Lrow_loop:
    /* vector count = (n - 2) / 4 */
    mov %r12, %r15
    sub $2, %r15
    shr $2, %r15
    test %r15, %r15
    je .Lscalar

    /* vector loop: 4 columns per iteration */
.Lvec_loop:
    vmovupd (%rsi), %ymm2       /* up[j .. j+3]        */
    vmovupd (%rdi), %ymm4       /* down[j .. j+3]      */
    vmovupd -8(%rdx), %ymm3     /* mid[j-1 .. j+2]     */
    vmovupd (%rdx), %ymm0       /* mid[j .. j+3]       */
    vmovupd 8(%rdx), %ymm1      /* mid[j+1 .. j+4]     */
    vaddpd %ymm0, %ymm3, %ymm0  /* + left  */
    vaddpd %ymm1, %ymm0, %ymm0  /* + right */
    vaddpd %ymm2, %ymm0, %ymm0  /* + up    */
    vaddpd %ymm4, %ymm0, %ymm0  /* + down  */
    vmulpd %ymm14, %ymm0, %ymm0 /* * 0.2   */
    vmovupd %ymm0, (%rcx)
    add $32, %rsi
    add $32, %rdx
    add $32, %rdi
    add $32, %rcx
    dec %r15
    jne .Lvec_loop

.Lscalar:
    test %r10, %r10
    je .Lrow_end
    mov %r10, %rax

    /* scalar loop: remaining 1-3 columns */
.Lscalar_loop:
    vmovsd -8(%rdx), %xmm0      /* left  */
    vmovsd (%rdx),  %xmm1       /* center */
    vmovsd 8(%rdx), %xmm2       /* right */
    vmovsd (%rsi),  %xmm3       /* up    */
    vmovsd (%rdi),  %xmm4       /* down  */
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    vaddsd %xmm3, %xmm0, %xmm0
    vaddsd %xmm4, %xmm0, %xmm0
    vmulsd .Ltwo_tenths(%rip), %xmm0, %xmm0
    vmovsd %xmm0, (%rcx)
    add $8, %rsi
    add $8, %rdx
    add $8, %rdi
    add $8, %rcx
    dec %rax
    jne .Lscalar_loop

.Lrow_end:
    /*
     * Advance all pointers to column 1 of the next row.
     * After processing, each pointer sits at column n-1 of its row,
     * i.e. at linear index (r+1)*n - 1.  Column 1 of row r+1 is at
     * (r+1)*n + 1, which is only 16 bytes ahead in memory (column n-1
     * of row r is immediately followed by row r+1 in the row-major
     * layout), so NO row-stride is added here.
     */
    lea 16(%rsi), %rsi
    lea 16(%rdx), %rdx
    lea 16(%rdi), %rdi
    lea 16(%rcx), %rcx
    dec %r8
    jne .Lrow_loop

    /* swap source and destination for the second (B -> A) pass */
    xchg %r13, %r14
    dec %r9
    jne .Lpass_loop

    dec %rbp
    jne .Ltime_loop

    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
    .size jacobi2d, .-jacobi2d

    .section .rodata
    .p2align 3
.Ltwo_tenths:
    .double 0.2
