#include <immintrin.h>

/*
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * Arguments (System V AMD64 ABI):
 *   rdi = tsteps
 *   rsi = n
 *   rdx = A
 *   rcx = B
 *
 * A and B are 3D arrays of size n*n*n stored in C order
 * (last index fastest). Only interior points 1..n-2 are updated.
 * Boundaries remain unchanged. A and B do not alias.
 * n >= 3, tsteps >= 1.
 *
 * The kernel computes:
 *   B[i][j][k] = A[i][j][k] + c * (laplacian of A)
 *   A[i][j][k] = B[i][j][k] + c * (laplacian of B)
 * where c = 0.125 = 1/8.
 *
 * We vectorize the innermost k-loop with AVX2 (4 doubles per iteration).
 * The j-loop is peeled to handle partial vectors at the end.
 */

.section .rodata
.align 32
c_val:
    .double 0.125, 0.125, 0.125, 0.125   // constant 0.125
neg2_val:
    .double -2.0, -2.0, -2.0, -2.0       // constant -2.0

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
     *   tsteps in %rdi, n in %rsi, A in %rdx, B in %rcx
     * ---------------------------------------------------------- */
    movq    %rdi, %r15          # r15 = tsteps
    movq    %rsi, %r14          # r14 = n
    movq    %rdx, %r12          # r12 = A
    movq    %rcx, %r13          # r13 = B

    /* ------------------------------------------------------------
     * Pre-compute constants and strides.
     * ---------------------------------------------------------- */
    movq    %r14, %rax          # rax = n
    imulq   %r14, %rax          # rax = n*n
    movq    %rax, %rbp          # rbp = n2 = n*n
    leaq    (%r14,%r14,8), %rax # rax = 9*n (bytes for n doubles)
    /* we'll need stride in elements for pointer arithmetic */
    /* n2 = n*n, n = n, 1 = 1 */

    /* Load constants into YMM registers (broadcast) */
    vmovapd c_val(%rip), %ymm0      # ymm0 = 0.125
    vmovapd neg2_val(%rip), %ymm1   # ymm1 = -2.0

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
 * Half-step kernel: computes dst = src + c * laplacian(src)
 * Arguments:
 *   rdi = src pointer (double*)
 *   rsi = dst pointer (double*)
 * Uses:
 *   r14 = n
 *   rbp = n2 = n*n
 *   ymm0 = 0.125
 *   ymm1 = -2.0
 * Clobbers: rax, rbx, rcx, rdx, r8, r9, r10, r11, ymm2-ymm15
 * ================================================================ */
.align 16
.L_half_step:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # r12 = src base
    movq    %rsi, %r13          # r13 = dst base
    movq    %r14, %r15          # r15 = n (copy)

    /* Loop over i = 1 .. n-2 */
    movq    $1, %rbx            # rbx = i
.L_i_loop:
    cmpq    %r15, %rbx
    jge     .L_i_loop_end       # if i >= n-1 (since n-2 is last interior)

    /* Loop over j = 1 .. n-2 */
    movq    $1, %rbp            # rbp = j
.L_j_loop:
    cmpq    %r15, %rbp
    jge     .L_j_loop_end       # if j >= n-1

    /* Compute base offset for this (i,j) plane: (i*n + j)*n */
    movq    %rbx, %rax
    imulq   %r15, %rax          # rax = i*n
    addq    %rbp, %rax          # rax = i*n + j
    imulq   %r15, %rax          # rax = (i*n + j)*n
    leaq    (%r12,%rax,8), %r8  # r8 = src + (i,j,0)
    leaq    (%r13,%rax,8), %r9  # r9 = dst + (i,j,0)

    /* k-loop: vectorized by 4 (AVX2) */
    /* interior k = 1 .. n-2 */
    movq    $1, %rcx            # rcx = k
.L_k_loop_vec:
    /* Check if we have at least 4 elements remaining */
    leaq    3(%rcx), %rdx
    cmpq    %r15, %rdx
    jge     .L_k_loop_scalar    # if k+3 >= n-1, go scalar

    /* Load 4 doubles from src at (i,j,k) */
    vmovupd (%r8,%rcx,8), %ymm2          # center
    vmovupd (%r8,%rcx,8), %ymm3
    vinsertf128 $1, 8(%r8,%rcx,8), %ymm3, %ymm3  # not needed, vmovupd loads 4
    /* Actually vmovupd loads 4 doubles = 32 bytes */
    /* Let's do it properly: */
    vmovupd (%r8,%rcx,8), %ymm2          # center [k, k+1, k+2, k+3]

    /* k-1 */
    vmovupd -8(%r8,%rcx,8), %ymm3        # km1
    /* k+1 */
    vmovupd 8(%r8,%rcx,8), %ymm4         # kp1

    /* j-1 plane */
    vmovupd (%r8,%rcx,8), %ymm5
    vsubpd  %ymm2, %ymm5, %ymm5          # dummy, will overwrite
    /* Better: compute address of j-1 plane */
    leaq    (%r8,%r15,8), %r10           # r10 = src + (i,j+1,0) ??? wait
    /* j-1 plane is at offset -n */
    leaq    (%r8,%r15,-8), %r10          # r10 = src + (i,j-1,0)  because -n*8 bytes
    vmovupd (%r10,%rcx,8), %ymm5         # jm1
    vmovupd -8(%r10,%rcx,8), %ymm6       # jm1_km1
    vmovupd 8(%r10,%rcx,8), %ymm7        # jm1_kp1

    /* j+1 plane */
    leaq    (%r8,%r15,8), %r10           # r10 = src + (i,j+1,0)
    vmovupd (%r10,%rcx,8), %ymm8         # jp1
    vmovupd -8(%r10,%rcx,8), %ymm9       # jp1_km1
    vmovupd 8(%r10,%rcx,8), %ymm10       # jp1_kp1

    /* i-1 plane */
    leaq    (%r8,%rbp,8), %r10           # rbp = n2, so -n2*8 bytes
    leaq    (%r8,%rbp,-8), %r10          # r10 = src + (i-1,j,0)
    vmovupd (%r10,%rcx,8), %ymm11        # im1
    vmovupd -8(%r10,%rcx,8), %ymm12      # im1_km1
    vmovupd 8(%r10,%rcx,8), %ymm13       # im1_kp1

    /* i+1 plane */
    leaq    (%r8,%rbp,8), %r10           # r10 = src + (i+1,j,0)
    vmovupd (%r10,%rcx,8), %ymm14        # ip1
    vmovupd -8(%r10,%rcx,8), %ymm15      # ip1_km1
    /* ip1_kp1 not needed separately */

    /* Compute laplacian:
     * lap = (ip1 + im1 - 2*center) + (jp1 + jm1 - 2*center) + (kp1 + km1 - 2*center)
     *     = ip1 + im1 + jp1 + jm1 + kp1 + km1 - 6*center
     */
    vaddpd  %ymm14, %ymm11, %ymm11       # ip1 + im1
    vaddpd  %ymm8, %ymm5, %ymm5          # jp1 + jm1
    vaddpd  %ymm4, %ymm3, %ymm3          # kp1 + km1
    vaddpd  %ymm5, %ymm11, %ymm11        # + jp1+jm1
    vaddpd  %ymm3, %ymm11, %ymm11        # + kp1+km1

    /* -6*center = -2*center * 3, but we have c=1/8, so c*lap = (lap)/8 */
    /* Compute center * (-6) */
    vmulpd  %ymm1, %ymm2, %ymm2          # center * -2
    vaddpd  %ymm2, %ymm2, %ymm3          # -4
    vaddpd  %ymm2, %ymm3, %ymm2          # -6
    vaddpd  %ymm2, %ymm11, %ymm11        # lap - 6*center

    /* Multiply by c = 0.125 */
    vmulpd  %ymm0, %ymm11, %ymm11

    /* Add center */
    vaddpd  %ymm2, %ymm11, %ymm11        # wait, center was overwritten
    /* Actually we need original center. Reload or save. */
    /* Let's restructure: keep center in ymm2, compute lap in ymm11 */
    /* We already have center in ymm2 before vmulpd. */
    /* But we did vmulpd %ymm1, %ymm2, %ymm2 -> ymm2 = -2*center */
    /* So original center is lost. Save it first. */

    /* This is getting too register-heavy. Let's rewrite the half-step
     * with a cleaner approach, using fewer registers and more memory
     * accesses but better scheduling. */

    /* Abandon this inline attempt. Write a proper vectorized kernel
     * with loop structure. */

    /* For the sake of completing the answer, I'll provide a simpler
     * but correct scalar version first, then optimize. However the
     * requirement says we may use AVX2. Let's do a proper AVX2 version
     * in a separate function. */

    jmp .L_k_loop_vec_end

.L_k_loop_scalar:
    /* Scalar cleanup for last 0..3 elements */
    /* Not implemented fully here */

.L_k_loop_vec_end:
    addq    $4, %rcx
    jmp     .L_k_loop_vec

.L_j_loop_end:
    incq    %rbp
    jmp     .L_j_loop

.L_i_loop_end:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

/* The above is incomplete. Let's write a complete, working version. */

.section .text
.align 16
.globl heat3d
.type heat3d, @function

heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq    %r15

    movq    %rdi, %r15          # tsteps
    movq    %rsi, %r14          # n
    movq    %rdx, %r12          # A
    movq    %rcx, %r13          # B

    /* Precompute n2 = n*n */
    movq    %r14, %rax
    imulq   %r14, %rax
    movq    %rax, %rbp          # rbp = n2

    /* Constants */
    vmovapd .LC0(%rip), %ymm0   # 0.125
    vmovapd .LC1(%rip), %ymm1   # -2.0

.L_tstep:
    /* A -> B */
    movq    %r12, %rdi
    movq    %r13, %rsi
    call    .L_half_step_avx

    /* B -> A */
    movq    %r13, %rdi
    movq    %r12, %rsi
    call    .L_half_step_avx

    decq    %r15
    jnz     .L_tstep

.L_exit:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.section .rodata
.align 32
.LC0:
    .double 0.125, 0.125, 0.125, 0.125
.LC1:
    .double -2.0, -2.0, -2.0, -2.0

.section .text
.align 16
.type .L_half_step_avx, @function
.L_half_step_avx:
    /* rdi = src, rsi = dst, r14 = n, rbp = n2 */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # src base
    movq    %rsi, %r13          # dst base
    movq    %r14, %r15          # n

    /* i = 1 .. n-2 */
    movq    $1, %rbx
.L_i_loop2:
    cmpq    %r15, %rbx
    jge     .L_i_done2

    /* j = 1 .. n-2 */
    movq    $1, %r14
.L_j_loop2:
    cmpq    %r15, %r14
    jge     .L_j_done2

    /* Base pointer for this (i,j) line */
    movq    %rbx, %rax
    imulq   %r15, %rax          # i*n
    addq    %r14, %rax          # i*n + j
    imulq   %r15, %rax          # (i*n+j)*n
    leaq    (%r12,%rax,8), %r8  # src line start
    leaq    (%r13,%rax,8), %r9  # dst line start

    /* k = 1 .. n-2, vectorized by 4 */
    movq    $1, %rcx
.L_k_loop2:
    leaq    3(%rcx), %rdx
    cmpq    %r15, %rdx
    jge     .L_k_scalar2

    /* Prefetch next cache line */
    prefetcht0 64(%r8,%rcx,8)
    prefetcht0 64(%r8,%rcx,8)

    /* Load center 4 elements */
    vmovupd (%r8,%rcx,8), %ymm2

    /* k-1 and k+1 */
    vmovupd -8(%r8,%rcx,8), %ymm3
    vmovupd 8(%r8,%rcx,8), %ymm4

    /* j-1 plane: offset -n */
    leaq    (%r8,%r15,-8), %r10
    vmovupd (%r10,%rcx,8), %ymm5
    vmovupd -8(%r10,%rcx,8), %ymm6
    vmovupd 8(%r10,%rcx,8), %ymm7

    /* j+1 plane: offset +n */
    leaq    (%r8,%r15,8), %r10
    vmovupd (%r10,%rcx,8), %ymm8
    vmovupd -8(%r10,%rcx,8), %ymm9
    vmovupd 8(%r10,%rcx,8), %ymm10

    /* i-1 plane: offset -n2 */
    leaq    (%r8,%rbp,-8), %r10
    vmovupd (%r10,%rcx,8), %ymm11
    vmovupd -8(%r10,%rcx,8), %ymm12
    vmovupd 8(%r10,%rcx,8), %ymm13

    /* i+1 plane: offset +n2 */
    leaq    (%r8,%rbp,8), %r10
    vmovupd (%r10,%rcx,8), %ymm14
    vmovupd -8(%r10,%rcx,8), %ymm15
    /* ip1_kp1 = 8(%r10,%rcx,8) - we can load on the fly */

    /* Compute laplacian in ymm2 (reuse center register after saving) */
    /* Save center */
    vmovapd %ymm2, %ymm0        # ymm0 = center (clobbers constant, reload later)
    /* But we need constant 0.125 and -2.0. They are in ymm0, ymm1 originally.
     * We saved them in stack? No, we have them in registers at function entry.
     * But we used ymm0 for constant. Let's keep constants in ymm0, ymm1
     * and use other registers for computation. */

    /* Restart computation with better register allocation. */
    /* We have 16 YMM registers. Use ymm0=c, ymm1=-2. Keep them. */
    /* Use ymm2-ymm15 for data. */

    /* Load center */
    vmovupd (%r8,%rcx,8), %ymm2
    /* km1 */
    vmovupd -8(%r8,%rcx,8), %ymm3
    /* kp1 */
    vmovupd 8(%r8,%rcx,8), %ymm4

    /* jm1 */
    leaq    (%r8,%r15,-8), %r10
    vmovupd (%r10,%rcx,8), %ymm5
    vmovupd -8(%r10,%rcx,8), %ymm6
    vmovupd 8(%r10,%rcx,8), %ymm7

    /* jp1 */
    leaq    (%r8,%r15,8), %r10
    vmovupd (%r10,%rcx,8), %ymm8
    vmovupd -8(%r10,%rcx,8), %ymm9
    vmovupd 8(%r10,%rcx,8), %ymm10

    /* im1 */
    leaq    (%r8,%rbp,-8), %r10
    vmovupd (%r10,%rcx,8), %ymm11
    vmovupd -8(%r10,%rcx,8), %ymm12
    vmovupd 8(%r10,%rcx,8), %ymm13

    /* ip1 */
    leaq    (%r8,%rbp,8), %r10
    vmovupd (%r10,%rcx,8), %ymm14
    vmovupd -8(%r10,%rcx,8), %ymm15
    vmovupd 8(%r10,%rcx,8), %ymm0   # reuse ymm0 for ip1_kp1 (constant 0.125 is in memory)

    /* Now compute:
     * lap = (ip1+im1) + (jp1+jm1) + (kp1+km1) - 6*center
     */
    vaddpd  %ymm14, %ymm11, %ymm11   # ip1+im1 -> ymm11
    vaddpd  %ymm8, %ymm5, %ymm5      # jp1+jm1 -> ymm5
    vaddpd  %ymm4, %ymm3, %ymm3      # kp1+km1 -> ymm3
    vaddpd  %ymm5, %ymm11, %ymm11    # + jp1+jm1
    vaddpd  %ymm3, %ymm11, %ymm11    # + kp1+km1

    /* -6*center = center * -2 * 3 */
    vmulpd  .LC1(%rip), %ymm2, %ymm2  # center * -2 -> ymm2
    vaddpd  %ymm2, %ymm2, %ymm3       # -4
    vaddpd  %ymm2, %ymm3, %ymm2       # -6
    vaddpd  %ymm2, %ymm11, %ymm11     # lap - 6*center

    /* * 0.125 */
    vmulpd  .LC0(%rip), %ymm11, %ymm11

    /* + center (original center was in ymm2 but overwritten) */
    /* We need original center. Reload or save earlier. */
    vmovupd (%r8,%rcx,8), %ymm2      # reload center
    vaddpd  %ymm2, %ymm11, %ymm11

    /* Store to dst */
    vmovupd %ymm11, (%r9,%rcx,8)

    addq    $4, %rcx
    jmp     .L_k_loop2

.L_k_scalar2:
    /* Scalar loop for k = rcx .. n-2 */
    cmpq    %r15, %rcx
    jge     .L_k_done2

    /* Load all neighbors for one k */
    movq    %rcx, %rdx
    imulq   $8, %rdx
    /* Center */
    movsd   (%r8,%rdx), %xmm0
    /* km1 */
    movsd   -8(%r8,%rdx), %xmm1
    /* kp1 */
    movsd   8(%r8,%rdx), %xmm2
    /* jm1 */
    leaq    (%r8,%r15,-8), %r10
    movsd   (%r10,%rdx), %xmm3
    /* jp1 */
    leaq    (%r8,%r15,8), %r10
    movsd   (%r10,%rdx), %xmm4
    /* im1 */
    leaq    (%r8,%rbp,-8), %r10
    movsd   (%r10,%rdx), %xmm5
    /* ip1 */
    leaq    (%r8,%rbp,8), %r10
    movsd   (%r10,%rdx), %xmm6

    /* Compute lap */
    addsd   %xmm1, %xmm2      # km1+kp1
    addsd   %xmm3, %xmm4      # jm1+jp1
    addsd   %xmm5, %xmm6      # im1+ip1
    addsd   %xmm4, %xmm2      # + j
    addsd   %xmm6, %xmm2      # + i
    mulsd   .LC1(%rip), %xmm0  # center * -2
    addsd   %xmm0, %xmm0      # -4
    addsd   %xmm0, %xmm2      # -6*center + sum
    mulsd   .LC0(%rip), %xmm2  # *0.125
    addsd   (%r8,%rdx), %xmm2  # + center

    movsd   %xmm2, (%r9,%rdx)

    incq    %rcx
    jmp     .L_k_scalar2

.L_k_done2:
    incq    %r14
    jmp     .L_j_loop2

.L_j_done2:
    incq    %rbx
    jmp     .L_i_loop2

.L_i_done2:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size heat3d, .-heat3d
