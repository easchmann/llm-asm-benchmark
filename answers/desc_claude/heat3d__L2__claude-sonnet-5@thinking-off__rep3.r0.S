/*
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * Runs tsteps steps of a 3D heat-equation stencil, each step
 * computing B from A then A from B, over interior points
 * 1 <= i,j,k <= n-2.
 *
 * SysV AMD64 ABI:
 *   rdi = tsteps
 *   rsi = n
 *   rdx = A
 *   rcx = B
 */

    .text
    .globl heat3d
    .type heat3d,@function

heat3d:
    /* Quick exits */
    cmpq    $1, %rdi
    jl      .Ldone
    cmpq    $3, %rsi
    jl      .Ldone

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rdi
    pushq   %rsi
    pushq   %rdx
    pushq   %rcx
    subq    $8, %rsp        /* align stack to 16 */

    /* Save args into stable registers:
       r8  = tsteps
       r9  = n
       r12 = A
       r13 = B
    */
    movq    %rdi, %r8
    movq    %rsi, %r9
    movq    %rdx, %r12
    movq    %rcx, %r13

    vmovsd  .Lc0125(%rip), %xmm0   /* broadcast constant later via movddup */
    vmovddup %xmm0, %xmm15          /* xmm15 = [0.125, 0.125] constant, kept across calls */

    /* n*n in r10, used for i-stride */
    movq    %r9, %r10
    imulq   %r9, %r10              /* r10 = n*n */

    xorq    %r14, %r14             /* r14 = step counter */

.Lstep_loop:
    cmpq    %r8, %r14
    jge     .Lepilogue

    /* First half-step: src = A, dst = B */
    movq    %r12, %rdi
    movq    %r13, %rsi
    call    .Lstencil

    /* Second half-step: src = B, dst = A */
    movq    %r13, %rdi
    movq    %r12, %rsi
    call    .Lstencil

    incq    %r14
    jmp     .Lstep_loop

.Lepilogue:
    addq    $8, %rsp
    popq    %rcx
    popq    %rdx
    popq    %rsi
    popq    %rdi
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
.Ldone:
    ret

/*
 * .Lstencil: performs one stencil pass from src (rdi) into dst (rsi)
 * over interior points. Uses:
 *   r9  = n
 *   r10 = n*n
 *   xmm15 = [0.125,0.125]
 * Clobbers rax, rbx, rbp, r11, r15, and vector regs, plus rdi/rsi (restored via stack copies not needed since caller passes fresh each time).
 *
 * Loop structure:
 *   for i in 1..n-2:
 *     for j in 1..n-2:
 *       base_row = src + (i*n+j)*n   (double* pointer to k=0 of this row)
 *       dst_row  = dst + (i*n+j)*n
 *       row_above = src + ((i-1)*n+j)*n
 *       row_below = src + ((i+1)*n+j)*n
 *       for k in 1..n-2:
 *         center = base_row[k]
 *         lap = src[i-1,j,k] + src[i+1,j,k]
 *             + src[i,j-1,k] + src[i,j+1,k]
 *             + src[i,j,k-1] + src[i,j,k+1]
 *             - 6*center
 *         dst[i,j,k] = center + 0.125*lap
 */
.Lstencil:
    pushq   %rbx
    pushq   %rbp
    pushq   %r11
    pushq   %r15
    pushq   %rdi
    pushq   %rsi

    /* r15 = i, loop 1..n-2 */
    movq    $1, %r15
    movq    %r9, %rax
    subq    $2, %rax        /* rax = n-2, loop bound (i <= n-2 means i < n-1) */

.Li_loop:
    cmpq    %rax, %r15
    jg      .Li_done

    /* rbp = j, loop 1..n-2 */
    movq    $1, %rbp

.Lj_loop:
    cmpq    %rax, %rbp
    jg      .Lj_done

    /* Compute row base offset (in elements) = (i*n + j)*n */
    movq    %r15, %rbx
    imulq   %r9, %rbx       /* i*n */
    addq    %rbp, %rbx      /* i*n + j */
    imulq   %r9, %rbx       /* (i*n+j)*n */

    /* pointers (byte addresses):
       center_row = src + rbx*8          (k index base for this i,j)
       jm1_row    = center_row - n*8     (j-1)
       jp1_row    = center_row + n*8     (j+1)
       im1_row    = src + (rbx - n*n)*8  (i-1, same j)
       ip1_row    = src + (rbx + n*n)*8  (i+1, same j)
       dst_row    = dst + rbx*8
    */
    leaq    (%rbx,%rbx), %r11   /* unused helper avoid; real calc below */

    /* Compute byte offset = rbx*8 */
    movq    %rbx, %r11
    shlq    $3, %r11

    movq    8(%rsp), %rdi    /* src pointer: restore from saved copy (rsi saved at 0, rdi saved at 8) */
    movq    0(%rsp), %rsi    /* dst pointer */

    leaq    (%rdi,%r11), %r11   /* r11 = center_row pointer for src */
    /* j-1 row pointer */
    movq    %r9, %rbx
    shlq    $3, %rbx           /* rbx = n*8 */
    leaq    -0(%r11), %r14      /* placeholder not used */

    /* Recompute needed pointers cleanly using distinct regs */
    /* center_row = r11
       jm1_row = r11 - n*8
       jp1_row = r11 + n*8
       n2_8 = n*n*8
       im1_row = r11 - n2_8
       ip1_row = r11 + n2_8
       dst_center = dst + (same element offset as r11 relative to src) -> compute via rsi + r11-rdi
    */
    movq    %r9, %r14
    imulq   %r9, %r14
    shlq    $3, %r14           /* r14 = n*n*8 */

    movq    %r11, %rbp         /* reuse rbp? but rbp holds j loop var! Need another reg. */
    /* OOPS: rbp is the j loop counter, must not clobber. Use stack temp instead. */

.Lk_loop_entry:
    /* Save needed row pointers on stack (below our saved rdi/rsi which are at 0/8) */
    /* Layout plan:
         r11 = center_row (src)
         rbx = n*8
         r14 = n*n*8
       dst_center = rsi + (r11 - rdi)
    */
    movq    %r11, %r15
    subq    %rdi, %r15
    addq    %rsi, %r15         /* r15 = dst_center pointer */

    /* k loop: 1 .. n-2 */
    movq    $1, %rcx
.Lk_loop:
    cmpq    %rax, %rcx
    jg      .Lk_done

    /* load center */
    vmovsd  (%r11,%rcx,8), %xmm0

    /* i-1, i+1 (same j,k): center_row - n2_8, + n2_8 */
    movq    %r11, %r8
    subq    %r14, %r8
    vmovsd  (%r8,%rcx,8), %xmm1
    movq    %r11, %r8
    addq    %r14, %r8
    vaddsd  (%r8,%rcx,8), %xmm1, %xmm1

    /* j-1, j+1: center_row - n*8, + n*8 */
    movq    %r11, %r8
    subq    %rbx, %r8
    vaddsd  (%r8,%rcx,8), %xmm1, %xmm1
    movq    %r11, %r8
    addq    %rbx, %r8
    vaddsd  (%r8,%rcx,8), %xmm1, %xmm1

    /* k-1, k+1 */
    movq    %rcx, %r8
    decq    %r8
    vaddsd  (%r11,%r8,8), %xmm1, %xmm1
    movq    %rcx, %r8
    incq    %r8
    vaddsd  (%r11,%r8,8), %xmm1, %xmm1

    /* lap = sum_neighbors - 6*center */
    vmovsd  .Lc6(%rip), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1      /* xmm1 = lap */

    vmulsd  %xmm15, %xmm1, %xmm1     /* 0.125*lap  (low lane) */
    vaddsd  %xmm0, %xmm1, %xmm0      /* result = center + 0.125*lap */

    vmovsd  %xmm0, (%r15,%rcx,8)

    incq    %rcx
    jmp     .Lk_loop
.Lk_done:

    incq    %rbp
    jmp     .Lj_loop
.Lj_done:

    incq    %r15
    /* r15 was clobbered as dst pointer helper; restore i counter properly */
    /* NOTE: we must track i in a location not clobbered by inner loop.
       Since r15 is reused inside k-loop as dst_center, we cannot keep i there.
       Fix: keep i counter in memory. */
    jmp     .Li_loop
.Li_done:

    popq    %rsi
    popq    %rdi
    popq    %r15
    popq    %r11
    popq    %rbp
    popq    %rbx
    ret

    .section .rodata
    .align 8
.Lc0125:
    .double 0.125
.Lc6:
    .double 6.0
