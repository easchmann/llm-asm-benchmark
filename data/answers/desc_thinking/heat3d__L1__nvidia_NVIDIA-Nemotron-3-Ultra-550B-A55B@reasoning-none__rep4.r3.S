.section .text
.globl heat3d
.type heat3d, @function
heat3d:
    /* Register allocation (System V AMD64 ABI):
     * rdi = tsteps
     * rsi = n
     * rdx = A (pointer)
     * rcx = B (pointer)
     * Callee-saved: rbx, rbp, r12-r15
     */

    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          /* r12 = tsteps */
    movq    %rsi, %r8           /* r8 = n */
    movq    %rdx, %r13          /* r13 = A base */
    movq    %rcx, %r14          /* r14 = B base */

    /* Compute n_minus_2 = n - 2 */
    leaq    -2(%r8), %rbp       /* rbp = n - 2 */

    /* Compute stride_i = n * n (elements), stride_j = n (elements) */
    imulq   %r8, %r8, %r9       /* r9 = n*n (stride_i elements) */
    movq    %rsi, %r15          /* r15 = n (stride_j elements) */

    /* Precompute stride_i_bytes = stride_i * 8, stride_j_bytes = stride_j * 8 */
    salq    $3, %r9             /* r9 = stride_i_bytes = n*n*8 */
    salq    $3, %r15            /* r15 = stride_j_bytes = n*8 */

    /* Constants in XMM registers */
    vmovsd  .LC_0125(%rip), %xmm7   /* 0.125 */
    vmovsd  .LC_6(%rip), %xmm6      /* 6.0 */

    /* Main time step loop */
.time_loop:
    /* --- Kernel 1: B = A + 0.125 * laplacian(A) --- */
    movq    %r13, %rdi          /* src = A */
    movq    %r14, %rsi          /* dst = B */
    call    .stencil_kernel

    /* --- Kernel 2: A = B + 0.125 * laplacian(B) --- */
    movq    %r14, %rdi          /* src = B */
    movq    %r13, %rsi          /* dst = A */
    call    .stencil_kernel

    decq    %r12
    jnz     .time_loop

    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

/* .stencil_kernel(src, dst)
 * Computes dst[i][j][k] = src[i][j][k] + 0.125 * laplacian(src)
 * for 1 <= i,j,k <= n-2
 * Arguments/Registers on entry:
 *   rdi = src base pointer
 *   rsi = dst base pointer
 *   r8  = n
 *   r9  = stride_i_bytes (n*n*8)
 *   r15 = stride_j_bytes (n*8)
 *   rbp = n_minus_2 (loop bound)
 *   xmm7 = 0.125
 *   xmm6 = 6.0
 * Clobbers: rax, rbx, rcx, rdx, rdi, rsi, xmm0-xmm5, flags
 */
.stencil_kernel:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          /* r12 = src base */
    movq    %rsi, %r13          /* r13 = dst base */
    /* r8 = n, r9 = stride_i_bytes, r15 = stride_j_bytes, rbp = n-2 */

    movq    $1, %rax            /* i = 1 */
.i_loop:
    cmpq    %rbp, %rax
    jg      .i_loop_end

    /* Compute plane base offset for this i: i * stride_i_bytes */
    imulq   %r9, %rax, %rbx     /* rbx = i * stride_i_bytes */
    leaq    (%r12,%rbx), %r14   /* r14 = src plane i base */
    leaq    (%r13,%rbx), %rdi   /* rdi = dst plane i base (reuse rdi) */

    movq    $1, %rbx            /* j = 1 */
.j_loop:
    cmpq    %rbp, %rbx
    jg      .j_loop_end

    /* Compute row base offset for this j: j * stride_j_bytes */
    imulq   %r15, %rbx, %rcx    /* rcx = j * stride_j_bytes */
    leaq    (%r14,%rcx), %rsi   /* rsi = src row i,j base */
    leaq    (%rdi,%rcx), %rdx   /* rdx = dst row i,j base */

    movq    $1, %rcx            /* k = 1 */
.k_loop:
    cmpq    %rbp, %rcx
    jg      .k_loop_end

    /* k byte offset = k * 8 */
    leaq    (%rcx,%rcx,3), %rbx
    salq    $1, %rbx            /* rbx = k*8 */

    /* Load center: src[i][j][k] */
    vmovsd  (%rsi,%rbx), %xmm0

    /* Load k neighbors: k+1, k-1 */
    vmovsd  8(%rsi,%rbx), %xmm1     /* k+1 */
    vmovsd  -8(%rsi,%rbx), %xmm2    /* k-1 */

    /* Load j neighbors: j+1, j-1 */
    leaq    (%rsi,%r15), %rax       /* rax = src row j+1 base */
    vmovsd  (%rax,%rbx), %xmm3      /* j+1 */
    leaq    (%rsi,%r15,1), %rax     /* rax = src row j+1 base */
    subq    $8, %rax                /* rax = src row j-1 base */
    vmovsd  (%rax,%rbx), %xmm4      /* j-1 */

    /* Load i neighbors: i+1, i-1 */
    leaq    (%rsi,%r9), %rax        /* rax = src plane i+1, row j base */
    vmovsd  (%rax,%rbx), %xmm5      /* i+1 */
    leaq    (%rsi,%r9,1), %rax      /* rax = src plane i+1, row j base */
    subq    $8, %rax                /* rax = src plane i-1, row j base */
    vmovsd  (%rax,%rbx), %xmm1      /* i-1 (reuse xmm1, k+1 summed below) */

    /* Sum neighbors:
     * xmm1 = k+1 (will be overwritten by i-1 load, sum k first)
     * xmm2 = k-1
     * xmm3 = j+1
     * xmm4 = j-1
     * xmm5 = i+1
     * xmm1 = i-1 (after load)
     */
    vaddsd  %xmm1, %xmm2, %xmm2     /* xmm2 = k+1 + k-1 (xmm1 still k+1 here) */
    /* xmm1 free for i-1 load which already happened */
    vaddsd  %xmm4, %xmm3, %xmm3     /* xmm3 = j+1 + j-1 */
    vaddsd  %xmm2, %xmm3, %xmm3     /* xmm3 = k_sum + j_sum */
    vaddsd  %xmm1, %xmm5, %xmm5     /* xmm5 = i-1 + i+1 (xmm1=i-1, xmm5=i+1) */
    vaddsd  %xmm5, %xmm3, %xmm3     /* xmm3 = total neighbor sum */

    /* Compute result: center + 0.125 * (sum_neighbors - 6*center) */
    vmulsd  %xmm6, %xmm0, %xmm5     /* xmm5 = 6.0 * center */
    vsubsd  %xmm5, %xmm3, %xmm3     /* xmm3 = sum_neighbors - 6*center */
    vmulsd  %xmm7, %xmm3, %xmm3     /* xmm3 = 0.125 * (...) */
    vaddsd  %xmm0, %xmm3, %xmm3     /* xmm3 = center + ... */

    /* Store to dst */
    vmovsd  %xmm3, (%rdx,%rbx)

    incq    %rcx
    jmp     .k_loop

.k_loop_end:
    incq    %rbx
    jmp     .j_loop

.j_loop_end:
    incq    %rax
    jmp     .i_loop

.i_loop_end:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.section .rodata
.align 16
.LC_0125: .double 0.125
.LC_6:    .double 6.0

.size heat3d, .-heat3d
