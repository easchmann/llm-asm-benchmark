/* heat3d - 3D heat equation stencil, tsteps iterations between n x n x n arrays A and B.
 *
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64, GNU assembler (AT&T syntax), AVX1 only.
 *
 * Register allocation:
 *   rbx  = timestep counter
 *   r12  = current source array base (A or B)
 *   rdx  = delta = dst_base - src_base (store address = src_ptr + delta);
 *          toggled by negation each pass
 *   r15  = n (during prologue), then pass counter (2 per timestep)
 *   r13  = m = n - 2 (interior count per axis)
 *   r14  = plane stride in bytes (n*n*8)
 *   rbp  = row stride in bytes (n*8)
 *   rax  = -plane stride (used to address the i-1 plane)
 *   r8   = -row stride    (used to address the j-1 row)
 *   r9   = current source plane base (i)
 *   r11  = current source row base (i,j)
 *   r10  = running element pointer (k) within the current row
 *   rcx  = vector block counter, then scalar tail counter
 *   rdi  = i counter, rsi = j counter
 *   ymm6 = broadcast 0.125
 *
 * Per point: B = A + 0.125*((Aip - 2A) + Aim) + 0.125*((Ajp - 2A) + Ajm)
 *              + 0.125*((Akp - 2A) + Akm)
 * evaluated left-to-right, i-axis first, then j, then k, matching the
 * ordinary C evaluation of the written expression.
 * (The original plan's "(plus+minus) - 2*center" grouping rounds
 * differently from the written expression; the code below fixes that.)
 */

    .text
    .globl  heat3d
    .type   heat3d, @function
heat3d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    movq    %rdx, %r12          /* r12 = A (initial source base)        */
    movq    %rdi, %rbx          /* rbx = tsteps                          */
    movq    %rsi, %r15          /* r15 = n                               */

    movq    %r15, %r14          /* plane stride = n*n*8                  */
    imulq   %r15, %r14
    shlq    $3, %r14

    movq    %r15, %rbp          /* row stride = n*8                      */
    shlq    $3, %rbp

    movq    %r14, %rax          /* rax = -plane stride                   */
    negq    %rax
    movq    %rbp, %r8           /* r8  = -row stride                     */
    negq    %r8

    leaq    -2(%r15), %r13      /* r13 = m = n - 2                       */

    subq    %rdx, %rcx          /* rdx = delta = B - A                   */
    movq    %rcx, %rdx

    vbroadcastsd .Lc125(%rip), %ymm6

.Ltime:
    movq    $2, %r15            /* two passes per timestep               */
.Lpass:
    movq    %r12, %r9           /* plane base for i = 1                  */
    addq    %r14, %r9
    movq    %r13, %rdi          /* i counter                             */
.Li_loop:
    movq    %r9, %r11           /* row base for j = 1                    */
    addq    %rbp, %r11
    movq    %r13, %rsi          /* j counter                             */
.Lj_loop:
    movq    %r11, %r10          /* element pointer at k = 1              */
    addq    $8, %r10

    movq    %r13, %rcx          /* vector block count q = m >> 2         */
    shrq    $2, %rcx
    testq   %rcx, %rcx
    je      .Ltail

    /* Vector body: 4 doubles per iteration. */
.Lvec:
    vmovupd (%r10), %ymm0       /* center                                */
    vaddpd  %ymm0, %ymm0, %ymm1 /* 2*center                              */

    /* i axis: (A[i+1] - 2A) + A[i-1] */
    vmovupd (%r10,%r14), %ymm2
    vmovupd (%r10,%rax), %ymm3
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm3, %ymm2, %ymm2
    vmulpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    /* j axis: (A[j+1] - 2A) + A[j-1] */
    vmovupd (%r10,%rbp), %ymm2
    vmovupd (%r10,%r8), %ymm3
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm3, %ymm2, %ymm2
    vmulpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    /* k axis: (A[k+1] - 2A) + A[k-1] */
    vmovupd 8(%r10), %ymm2
    vmovupd -8(%r10), %ymm3
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm3, %ymm2, %ymm2
    vmulpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    vmovupd %ymm0, (%r10,%rdx)  /* dst address = src pointer + delta     */
    addq    $32, %r10
    decq    %rcx
    jne     .Lvec

    /* Scalar tail: t = m & 3 elements.  Scalar processing keeps every
       access inside the array even for short rows. */
.Ltail:
    movq    %r13, %rcx
    andq    $3, %rcx
    je      .Ljn

.Lsc:
    movsd   (%r10), %xmm0       /* center                                */
    vaddsd  %xmm0, %xmm0, %xmm1 /* 2*center                              */

    movsd   (%r10,%r14), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r10,%rax), %xmm2, %xmm2
    vmulsd  %xmm6, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    movsd   (%r10,%rbp), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r10,%r8), %xmm2, %xmm2
    vmulsd  %xmm6, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    movsd   8(%r10), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  -8(%r10), %xmm2, %xmm2
    vmulsd  %xmm6, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    vmovsd  %xmm0, (%r10,%rdx)
    addq    $8, %r10
    decq    %rcx
    jne     .Lsc

.Ljn:
    addq    %rbp, %r11          /* next row (j += 1)                     */
    decq    %rsi
    jne     .Lj_loop

    addq    %r14, %r9           /* next plane (i += 1)                   */
    decq    %rdi
    jne     .Li_loop

    /* End of pass: src becomes old dst; delta flips sign. */
    addq    %rdx, %r12
    negq    %rdx
    decq    %r15
    jne     .Lpass

    decq    %rbx
    jne     .Ltime

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .section .rodata
    .align 32
.Lc125:
    .double 0.125

    .size   heat3d, .-heat3d
