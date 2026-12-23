    .text
    .globl jacobi2d
    .type jacobi2d, @function

/*
void jacobi2d(long tsteps, long n, double *A, double *B)
  rdi = tsteps
  rsi = n
  rdx = A
  rcx = B
*/

jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* rax = n - 2 (max interior index) */
    leaq    -2(%rsi), %rax

    /* vector iterations = (n-2) & ~3 */
    movq    %rax, %r9
    andq    $-4, %r9
    leaq    1(%r9), %r11        /* end vector index = 1 + vector_count */

    /* scalar remainder loop start = 1 + ((n-2) & -4) */
    /* already in r11 */

    /* broadcast 0.2 into ymm15 */
    movsd   .Lc0p2(%rip), %xmm15
    vbroadcastsd %xmm15, %ymm15

    /* r13 = 8 * n (bytes per row) */
    leaq    (%rsi,%rsi,8), %r13   /* 8*n = 8*n */

    /* total half-steps = 2 * tsteps */
    leaq    (%rdi,%rdi), %rdi    /* rdi = 2 * tsteps */

.Lhalf_step_loop:
    /* ---- setup for this half-step ---- */
    /* source row i=1 at src + 8*n */
    movq    %rdx, %r10
    addq    %r13, %r10            /* r10 = src + 8*n  (row i) */

    /* source row i-1 = src */
    movq    %rdx, %rbx            /* rbx = src + 0 (row i-1) */

    /* source row i+1 = src + 16*n */
    leaq    (%rdx,%r13,2), %r12   /* r12 = src + 16*n (row i+1) */

    /* destination row i = dst + 8*n */
    movq    %rcx, %r11
    addq    %r13, %r11            /* r11 = dst + 8*n (row i) */

    /* r8 = i = 1 */
    movq    $1, %r8

.Lrow_loop:
    /* compare i < n-1 */
    cmpq    %rax, %r8
    jge     .Lrow_done

    /* vector part: j from 1 to r11 (exclusive) */
    movq    $1, %r9
.Lvec_loop:
    cmpq    %r11, %r9
    jge     .Lscalar_loop

    /* load centre (row i, col j) = [r10 + 8*r9] */
    vmovupd (%r10,%r9,8), %ymm0
    /* load left (row i, col j-1) */
    vmovupd -8(%r10,%r9,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    /* load right (row i, col j+1) */
    vmovupd 8(%r10,%r9,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    /* load row i+1 (col j) */
    vmovupd (%r12,%r9,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    /* load row i-1 (col j) */
    vmovupd (%rbx,%r9,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    /* multiply by 0.2 */
    vmulpd  %ymm15, %ymm0, %ymm0
    /* store to dest (row i, col j) */
    vmovupd %ymm0, (%r11,%r9,8)

    addq    $4, %r9
    jmp     .Lvec_loop

.Lscalar_loop:
    /* scalar part: j from r9 while j < n-1 */
    cmpq    %rax, %r9
    jge     .Lnext_row

    /* sum = A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j] */
    movsd   (%r10,%r9,8), %xmm0
    addsd   -8(%r10,%r9,8), %xmm0
    addsd   8(%r10,%r9,8), %xmm0
    addsd   (%r12,%r9,8), %xmm0
    addsd   (%rbx,%r9,8), %xmm0
    mulsd   .Lc0p2(%rip), %xmm0
    movsd   %xmm0, (%r11,%r9,8)

    incq    %r9
    jmp     .Lscalar_loop

.Lnext_row:
    /* advance row pointers by 8*n */
    addq    %r13, %r10
    addq    %r13, %rbx
    addq    %r13, %r12
    addq    %r13, %r11
    incq    %r8
    jmp     .Lrow_loop

.Lrow_done:
    /* swap src and dst */
    xchgq   %rdx, %rcx

    decq    %rdi
    jnz     .Lhalf_step_loop

    /* epilogue */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .section .rodata
.Lc0p2:
    .double 0.2

    .text
    .size jacobi2d, .-jacobi2d
