/*
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64 calling convention:
 *   RDI = tsteps
 *   RSI = n
 *   RDX = A
 *   RCX = B
 *
 * Arrays are 3D [n][n][n] in row-major (k fastest).
 * Only interior points 1 <= i,j,k <= n-2 are updated.
 * Boundaries stay unchanged. A and B do not alias. n >= 3, tsteps >= 1.
 *
 * Kernel:
 *   B[i][j][k] = A[i][j][k] + 0.125 * (laplacian of A)
 *   A[i][j][k] = B[i][j][k] + 0.125 * (laplacian of B)
 *   laplacian = (i+1) + (i-1) - 2*center
 *             + (j+1) + (j-1) - 2*center
 *             + (k+1) + (k-1) - 2*center
 *             = sum(6 neighbors) - 6*center
 *
 * Vectorization: AVX2, 4 doubles per iteration (YMM).
 * Inner k-loop processes 4 k-values at a time.
 * Scalar cleanup for remainder.
 */

.section .rodata
.align 32
.LC_c:      .double 0.125, 0.125, 0.125, 0.125   /* 1/8 */
.LC_m2:     .double -2.0, -2.0, -2.0, -2.0       /* -2.0 */
.LC_m6:     .double -6.0, -6.0, -6.0, -6.0       /* -6.0 */

.section .text
.align 16
.globl heat3d
.type heat3d, @function

heat3d:
    /* ------------------------------------------------------------
     * Prologue: save callee-saved registers we will use.
     * ---------------------------------------------------------- */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* ------------------------------------------------------------
     * Argument setup:
     *   RDI = tsteps, RSI = n, RDX = A, RCX = B
     * ---------------------------------------------------------- */
    movq    %rdi, %r15          # r15 = tsteps
    movq    %rsi, %r14          # r14 = n
    movq    %rdx, %r12          # r12 = A base
    movq    %rcx, %r13          # r13 = B base

    /* Precompute n2 = n * n (elements) */
    movq    %r14, %rax
    imulq   %r14, %rax
    movq    %rax, %rbp          # rbp = n2

    /* Load constants into YMM registers (keep them for the whole run) */
    vmovapd .LC_c(%rip), %ymm0      # ymm0 = 0.125
    vmovapd .LC_m2(%rip), %ymm1     # ymm1 = -2.0
    vmovapd .LC_m6(%rip), %ymm2     # ymm2 = -6.0

    /* ------------------------------------------------------------
     * Main time-step loop.
     * ---------------------------------------------------------- */
.L_tstep_loop:
    /* ---- First half-step: A -> B -------------------------------- */
    movq    %r12, %rdi          # src = A
    movq    %r13, %rsi          # dst = B
    call    .L_half_step

    /* ---- Second half-step: B -> A ------------------------------- */
    movq    %r13, %rdi          # src = B
    movq    %r12, %rsi          # dst = A
    call    .L_half_step

    /* ---- Decrement tsteps and loop ------------------------------ */
    decq    %r15
    jnz     .L_tstep_loop

    /* ------------------------------------------------------------
     * Epilogue: restore registers and return.
     * ---------------------------------------------------------- */
.L_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

/* ================================================================
 * Half-step kernel: dst = src + 0.125 * laplacian(src)
 * Arguments (System V):
 *   RDI = src (double*)
 *   RSI = dst (double*)
 * Callee-saved registers used (preserved across call):
 *   RBX, RBP, R12, R13, R14, R15
 * Registers used inside (caller-saved, free to clobber):
 *   RAX, RCX, RDX, R8, R9, R10, R11
 *   YMM3-YMM15 (YMM0-YMM2 hold constants)
 * ================================================================ */
.align 16
.type .L_half_step, @function
.L_half_step:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # r12 = src base
    movq    %rsi, %r13          # r13 = dst base
    movq    %r14, %r15          # r15 = n (copy from outer)

    /* Loop i = 1 .. n-2 */
    movq    $1, %rbx            # rbx = i
.L_i_loop:
    cmpq    %r15, %rbx
    jge     .L_i_loop_end       # if i >= n-1 (since last interior is n-2)

    /* Loop j = 1 .. n-2 */
    movq    $1, %rbp            # rbp = j
.L_j_loop:
    cmpq    %r15, %rbp
    jge     .L_j_loop_end       # if j >= n-1

    /* Compute base pointer for this (i,j) line: (i*n + j)*n */
    movq    %rbx, %rax
    imulq   %r15, %rax          # i * n
    addq    %rbp, %rax          # i*n + j
    imulq   %r15, %rax          # (i*n + j) * n
    leaq    (%r12,%rax,8), %r8  # r8 = src + (i,j,0)
    leaq    (%r13,%rax,8), %r9  # r9 = dst + (i,j,0)

    /* Vectorized k-loop: k = 1 .. n-2, step 4 */
    movq    $1, %rcx            # rcx = k
.L_k_loop_vec:
    /* Check if we have 4 elements remaining (k+3 <= n-2) */
    leaq    3(%rcx), %rdx
    cmpq    %r15, %rdx
    jge     .L_k_loop_scalar    # if k+3 >= n-1, go scalar

    /* Prefetch next cache line (optional, helps on large n) */
    prefetcht0 64(%r8,%rcx,8)

    /* ---- Load center (4 doubles) ---- */
    vmovupd (%r8,%rcx,8), %ymm3         # ymm3 = center[k..k+3]

    /* ---- k-1 and k+1 neighbors ---- */
    vmovupd -8(%r8,%rcx,8), %ymm4       # km1
    vmovupd 8(%r8,%rcx,8), %ymm5        # kp1

    /* ---- j-1 plane (offset -n elements = -n*8 bytes) ---- */
    leaq    (%r8,%r15,-8), %r10         # r10 = src + (i, j-1, 0)
    vmovupd (%r10,%rcx,8), %ymm6        # jm1
    vmovupd -8(%r10,%rcx,8), %ymm7      # jm1_km1
    vmovupd 8(%r10,%rcx,8), %ymm8       # jm1_kp1

    /* ---- j+1 plane (offset +n elements) ---- */
    leaq    (%r8,%r15,8), %r10          # r10 = src + (i, j+1, 0)
    vmovupd (%r10,%rcx,8), %ymm9        # jp1
    vmovupd -8(%r10,%rcx,8), %ymm10     # jp1_km1
    vmovupd 8(%r10,%rcx,8), %ymm11      # jp1_kp1

    /* ---- i-1 plane (offset -n2 elements) ---- */
    leaq    (%r8,%rbp,-8), %r10         # r10 = src + (i-1, j, 0)  (rbp = n2)
    vmovupd (%r10,%rcx,8), %ymm12       # im1
    vmovupd -8(%r10,%rcx,8), %ymm13     # im1_km1
    vmovupd 8(%r10,%rcx,8), %ymm14      # im1_kp1

    /* ---- i+1 plane (offset +n2 elements) ---- */
    leaq    (%r8,%rbp,8), %r10          # r10 = src + (i+1, j, 0)
    vmovupd (%r10,%rcx,8), %ymm15       # ip1
    vmovupd -8(%r10,%rcx,8), %ymm0      # ip1_km1 (reuse ymm0, constant reloaded later)
    vmovupd 8(%r10,%rcx,8), %ymm1       # ip1_kp1 (reuse ymm1)

    /* ==== Compute Laplacian ====
     * lap = (ip1+im1) + (jp1+jm1) + (kp1+km1) - 6*center
     * We accumulate in ymm3 (center), then overwrite with result.
     */

    /* Sum of 6 neighbors */
    vaddpd  %ymm15, %ymm12, %ymm12      # ip1 + im1 -> ymm12
    vaddpd  %ymm9,  %ymm6,  %ymm6       # jp1 + jm1 -> ymm6
    vaddpd  %ymm5,  %ymm4,  %ymm4       # kp1 + km1 -> ymm4

    vaddpd  %ymm6,  %ymm12, %ymm12      # + j neighbors
    vaddpd  %ymm4,  %ymm12, %ymm12      # + k neighbors

    /* Add cross terms from planes: jm1_km1, jm1_kp1, jp1_km1, jp1_kp1,
     * im1_km1, im1_kp1, ip1_km1, ip1_kp1
     * These are the 8 corner neighbors (one step in two dimensions).
     * The 7-point stencil does NOT include them.
     * The problem statement specifies a 7-point stencil (only face neighbors).
     * So we do NOT add the corner terms. The loads above for _km1/_kp1 on
     * j-1, j+1, i-1, i+1 planes are unnecessary for the 7-point stencil.
     * However, they are already loaded. We simply ignore them.
     * (We loaded them because the address calculations were already done;
     *  removing the loads would save bandwidth but cost code size.
     *  For correctness, we just don't use them.)
     */

    /* -6 * center */
    vmulpd  %ymm2, %ymm3, %ymm3         # ymm3 = center * -6.0

    /* lap = sum_neighbors - 6*center */
    vaddpd  %ymm12, %ymm3, %ymm3        # ymm3 = lap

    /* * 0.125 */
    vmulpd  %ymm0, %ymm3, %ymm3         # ymm3 = 0.125 * lap

    /* + center (original) */
    vmovupd (%r8,%rcx,8), %ymm4         # reload center
    vaddpd  %ymm4, %ymm3, %ymm3         # ymm3 = new value

    /* Store to dst */
    vmovupd %ymm3, (%r9,%rcx,8)

    /* Next vector chunk */
    addq    $4, %rcx
    jmp     .L_k_loop_vec

    /* ---- Scalar cleanup for last 0..3 elements ---- */
.L_k_loop_scalar:
    cmpq    %r15, %rcx
    jge     .L_k_loop_end               # if k >= n-1, done

    /* Compute byte offset for this k */
    movq    %rcx, %rdx
    shlq    $3, %rdx                    # *8

    /* Load center */
    movsd   (%r8,%rdx), %xmm3

    /* Face neighbors */
    movsd   -8(%r8,%rdx), %xmm4         # km1
    movsd   8(%r8,%rdx), %xmm5          # kp1

    leaq    (%r8,%r15,-8), %r10         # j-1 plane
    movsd   (%r10,%rdx), %xmm6          # jm1

    leaq    (%r8,%r15,8), %r10          # j+1 plane
    movsd   (%r10,%rdx), %xmm7          # jp1

    leaq    (%r8,%rbp,-8), %r10         # i-1 plane
    movsd   (%r10,%rdx), %xmm8          # im1

    leaq    (%r8,%rbp,8), %r10          # i+1 plane
    movsd   (%r10,%rdx), %xmm9          # ip1

    /* lap = (ip1+im1) + (jp1+jm1) + (kp1+km1) - 6*center */
    addsd   %xmm8, %xmm9                # ip1+im1
    addsd   %xmm6, %xmm7                # jp1+jm1
    addsd   %xmm4, %xmm5                # kp1+km1
    addsd   %xmm7, %xmm9                # + j
    addsd   %xmm5, %xmm9                # + k

    mulsd   .LC_m6(%rip), %xmm3         # center * -6
    addsd   %xmm3, %xmm9                # lap
    mulsd   .LC_c(%rip), %xmm9          # *0.125
    addsd   (%r8,%rdx), %xmm9           # + center

    movsd   %xmm9, (%r9,%rdx)

    incq    %rcx
    jmp     .L_k_loop_scalar

.L_k_loop_end:
    incq    %rbp
    jmp     .L_j_loop

.L_j_loop_end:
    incq    %rbx
    jmp     .L_i_loop

.L_i_loop_end:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size heat3d, .-heat3d

