/*
 * 3D heat diffusion kernel (x86-64, AVX2, System V AMD64 ABI)
 * -----------------------------------------------------------
 *  void heat3d(long tsteps, long n,
 *              double *restrict A, double *restrict B);
 *
 *  Each array is n x n x n stored row-major:
 *     element (i,j,k)  ->  ((i*n) + j)*n + k
 *  Only interior points (1 .. n-2) are updated.
 *
 *  The computation consists of two symmetric sub-steps per time step:
 *      B <- update(A) ;  A <- update(B)
 *  The inner update is a 7-point stencil:
 *      u[i,j,k] += 0.125 * (u[i±1,j,k] + u[i,j±1,k] + u[i,j,k±1] - 6*u[i,j,k])
 *
 *  AVX2 implementation processes 4 doubles (one YMM register) per inner-loop
 *  iteration. The stride-1 'k' dimension is vectorised, the outer 'i' and 'j'
 *  loops are scalar.
 */
.file   "heat3d.S"
.text
.section .rodata
.balign 32
.LC0125: .double 0.125
.LC025:  .double 0.25
.LC6:    .double 6.0

.section .text
.balign 32
.globl  heat3d
.type   heat3d,@function

heat3d:
    /* ------------------------------------------------------------
     *  Prologue / argument setup
     * ----------------------------------------------------------*/
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    movq    %rdi, %r13          /* r13 = tsteps (callee-saved) */
    movq    %rsi, %r11          /* r11 = n (elements, caller-saved, keep for kernel) */
    movq    %rdx, %r14          /* r14 = A (callee-saved) */
    movq    %rcx, %r12          /* r12 = B (callee-saved) */

    /* Pre-compute strides in bytes */
    movq    %r11, %rax
    imulq   %r11, %rax          /* n^2 */
    movq    %rax, %r8           /* r8 = n^2 (elements) */
    salq    $3, %r11            /* r11 = n*8 (row stride in bytes) */
    salq    $3, %r8             /* r8 = n^2*8 (plane stride in bytes) */
    leaq    (%r11,%r11), %r9    /* r9 = 2*n*8 */
    leaq    (%r8,%r8), %r10     /* r10 = 2*n^2*8 */

    /* Broadcast constants */
    vbroadcastsd .LC0125(%rip), %ymm15   /* ymm15 = 0.125 */
    vbroadcastsd .LC025(%rip),  %ymm14   /* ymm14 = 0.25 */

    /* ------------------------------------------------------------
     *  Main time-step loop
     * ----------------------------------------------------------*/
.L_tsteps_loop:
    /* ---- Phase 1 : B <- update(A) ---- */
    movq    %r14, %rdi          /* src = A */
    movq    %r12, %rsi          /* dst = B */
    call    .L_update_kernel

    /* ---- Phase 2 : A <- update(B) ---- */
    movq    %r12, %rdi          /* src = B */
    movq    %r14, %rsi          /* dst = A */
    call    .L_update_kernel

    decq    %r13
    jnz     .L_tsteps_loop

    /* ------------------------------------------------------------
     *  Epilogue
     * ----------------------------------------------------------*/
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

/* ===============================================================
 *  .L_update_kernel : performs one stencil update
 *    rdi = src pointer (double *)
 *    rsi = dst pointer (double *)
 *    Uses read-only (preserved across call):
 *      r8  = n^2*8 (plane stride bytes)
 *      r9  = 2*n*8
 *      r10 = 2*n^2*8
 *      r11 = n*8 (row stride bytes)
 *      r12 = B base (callee-saved, not used here)
 *      r13 = tsteps (callee-saved, not used here)
 *      r14 = A base (callee-saved, not used here)
 *      ymm14 = 0.25, ymm15 = 0.125
 *    Clobbers: rax, rbx, rcx, rdx, rsi, rdi, r8-r11, ymm0-ymm13
 * =============================================================*/
.balign 32
.L_update_kernel:
    /* Save callee-saved registers we modify: rbx, rbp, r12-r15 */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    /* Save caller-saved registers that heat3d needs preserved: r8,r9,r10,r11 */
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11
    /* Save vector constants */
    subq    $64, %rsp
    vmovupd %ymm14, (%rsp)
    vmovupd %ymm15, 32(%rsp)

    movq    %rdi, %r13          /* src base */
    movq    %rsi, %r14          /* dst base */

    /* Stack layout relative to %rbp after pushes:
     *  0(%rbp)  : old %rbp
     *  8(%rbp)  : old %rbx
     * 16(%rbp)  : old %r12
     * 24(%rbp)  : old %r13
     * 32(%rbp)  : old %r14
     * 40(%rbp)  : old %r15 (row_stride = n*8)
     * 48(%rbp)  : old %r8  (plane_stride = n^2*8)
     * 56(%rbp)  : old %r9  (2*n*8)
     * 64(%rbp)  : old %r10 (2*n^2*8)
     * 72(%rbp)  : old %r11 (n elements)
     */
    movq    40(%rbp), %r15      /* row_stride (n*8) */
    movq    48(%rbp), %r8       /* plane_stride (n^2*8) */
    movq    72(%rbp), %r11      /* n (elements) */

    /* i loop: i = 1 .. n-2 */
    movq    %r11, %rbp
    subq    $2, %rbp            /* rbp = n-2 (iteration count) */
    jle     .L_kernel_restore

    /* base_i for i=1: src + 1 * plane_stride */
    leaq    (%r13,%r8), %rbx    /* rbx = base_i */

.L_i_loop:
    /* Row pointers for j=1 (k=0 element) */
    leaq    (%rbx,%r15), %rax           /* rax = row_c     (i,   j=1) */
    leaq    (%rbx,%r8), %rcx            /* rcx = base_ip1 */
    leaq    (%rcx,%r15), %rcx           /* rcx = row_c_ip1 (i+1, j=1) */
    leaq    (%rbx,%r15), %rdx
    subq    %r8, %rdx                   /* rdx = row_c_im1 (i-1, j=1) */
    leaq    (%rbx,%r15,2), %rsi         /* rsi = row_jp1   (i,   j=2) */
    movq    %rbx, %rdi                  /* rdi = row_jm1   (i,   j=0) */
    leaq    (%r14,%r8), %r10            /* r10 = dst_base + plane_stride (i=1 plane) */
    leaq    (%r10,%r15), %r10           /* r10 = dst_row   (i,   j=1) */

    /* j loop: j = 1 .. n-2 */
    movq    %r11, %r9
    subq    $2, %r9             /* r9 = n-2 (j iteration count) */
    jle     .L_next_i

.L_j_loop:
    /* Pointers for k=1 (first interior k), offset +8 bytes from row start */
    leaq    8(%rax), %r12
    leaq    8(%rcx), %r13
    leaq    8(%rdx), %r14
    leaq    8(%rsi), %r15
    leaq    8(%rdi), %r8
    leaq    8(%r10), %r11

    /* k loop: k = 1 .. n-2, vectorized by 4 */
    movq    %r11, %rax          /* n from stack? r11 is dst_row_k1. Use saved n. */
    movq    72(%rbp), %rax      /* n */
    subq    $2, %rax            /* n-2 */
    movq    %rax, %rcx
    shrq    $2, %rcx            /* rcx = vector iteration count */
    testq   %rcx, %rcx
    jz      .L_k_scalar

.L_k_vector_loop:
    /* Load 7 YMM registers */
    vmovupd (%r12), %ymm0               /* center */
    vmovupd -8(%r12), %ymm1             /* left   */
    vmovupd 32(%r12), %ymm2             /* right  */
    vmovupd (%r15), %ymm3               /* up     */
    vmovupd (%r8),  %ymm4               /* down   */
    vmovupd (%r13), %ymm5               /* front  */
    vmovupd (%r14), %ymm6               /* back   */

    /* Compute: center + 0.125*(left+right+up+down+front+back - 6*center) */
    vaddpd  %ymm1, %ymm2, %ymm7
    vaddpd  %ymm3, %ymm7, %ymm7
    vaddpd  %ymm4, %ymm7, %ymm7
    vaddpd  %ymm5, %ymm7, %ymm7
    vaddpd  %ymm6, %ymm7, %ymm7         /* ymm7 = sum of 6 neighbors */

    vmovapd %ymm0, %ymm1
    vmulpd  .LC6(%rip), %ymm1, %ymm1    /* ymm1 = 6*center */
    vsubpd  %ymm1, %ymm7, %ymm7         /* ymm7 = sum - 6*center */
    vmulpd  32(%rsp), %ymm7, %ymm7      /* ymm7 *= 0.125 */
    vaddpd  %ymm0, %ymm7, %ymm0         /* ymm0 = new center */
    vmovupd %ymm0, (%r11)               /* store to dst */

    /* Advance k pointers by 32 bytes (4 doubles) */
    addq    $32, %r12
    addq    $32, %r13
    addq    $32, %r14
    addq    $32, %r15
    addq    $32, %r8
    addq    $32, %r11

    decq    %rcx
    jnz     .L_k_vector_loop

.L_k_scalar:
    /* Remaining k elements (0..3) */
    movq    %rax, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    jz      .L_j_next

.L_k_scalar_loop:
    vmovsd  (%r12), %xmm0
    vmovsd  -8(%r12), %xmm1
    vmovsd  8(%r12), %xmm2
    vmovsd  (%r15), %xmm3
    vmovsd  (%r8),  %xmm4
    vmovsd  (%r13), %xmm5
    vmovsd  (%r14), %xmm6

    vaddsd  %xmm1, %xmm2, %xmm7
    vaddsd  %xmm3, %xmm7, %xmm7
    vaddsd  %xmm4, %xmm7, %xmm7
    vaddsd  %xmm5, %xmm7, %xmm7
    vaddsd  %xmm6, %xmm7, %xmm7

    vmovapd %xmm0, %xmm1
    vmulsd  .LC6(%rip), %xmm1, %xmm1
    vsubsd  %xmm1, %xmm7, %xmm7
    vmulsd  32(%rsp), %xmm7, %xmm7
    vaddsd  %xmm0, %xmm7, %xmm0
    vmovsd  %xmm0, (%r11)

    addq    $8, %r12
    addq    $8, %r13
    addq    $8, %r14
    addq    $8, %r15
    addq    $8, %r8
    addq    $8, %r11

    decq    %rcx
    jnz     .L_k_scalar_loop

.L_j_next:
    /* Advance row pointers for next j (add row_stride = n*8) */
    addq    40(%rbp), %rax
    addq    40(%rbp), %rcx
    addq    40(%rbp), %rdx
    addq    40(%rbp), %rsi
    addq    40(%rbp), %rdi
    addq    40(%rbp), %r10

    decq    %r9
    jnz     .L_j_loop

.L_next_i:
    /* Advance plane base for next i (add plane_stride = n^2*8) */
    addq    48(%rbp), %rbx
    decq    %rbp
    jnz     .L_i_loop

.L_kernel_restore:
    addq    $64, %rsp
    vmovupd (%rsp), %ymm14
    vmovupd 32(%rsp), %ymm15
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

.size heat3d, .-heat3d
