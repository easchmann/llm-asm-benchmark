/*
 * 3D Heat Equation Solver - AVX2 Implementation
 * 
 * void heat3d(long tsteps, long n, double *A, double *B)
 * 
 * System V AMD64 ABI:
 *   rdi = tsteps
 *   rsi = n
 *   rdx = A (source/dest)
 *   rcx = B (source/dest)
 */

.section .rodata
.align 32
.LC_six:        .quad 0x4018000000000000      # 6.0
.LC_eighth:     .quad 0x3fc0000000000000      # 0.125

.section .text
.align 16
.globl heat3d
.type heat3d, @function

heat3d:
    /* ---------- Prologue: save callee-saved registers ---------- */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* ---------- Precompute constants and strides ---------- */
    movq    %rsi, %r12            # r12 = n
    subq    $2, %r12              # r12 = n_minus_2 (loop bound for interior)
    movq    %r12, %r13
    andq    $-4, %r13             # r13 = limit_vec_k = (n-2) & ~3

    /* stride_j = n * 8 (bytes) */
    movq    %rsi, %rbp
    imulq   $8, %rbp              # rbp = stride_j

    /* stride_i = n * stride_j = n*n*8 */
    movq    %rbp, %rbx
    imulq   %rsi, %rbx            # rbx = stride_i

    /* Broadcast constants to YMM registers */
    vbroadcastsd  .LC_six(%rip), %ymm14       # ymm14 = 6.0
    vbroadcastsd  .LC_eighth(%rip), %ymm15    # ymm15 = 0.125

    /* Save tsteps counter in callee-saved register */
    movq    %rdi, %r14            # r14 = tsteps

    /* rdx = A (initial source), rcx = B (initial dest) */

    /* ============ Main tsteps loop ============ */
.tstep_loop:
    /* ----- Half-step 1: src=rdx (A), dst=rcx (B) ----- */
    call    half_step_kernel      # Inlined via macro-like structure (see below)
    /* Swap source and destination pointers */
    xchgq   %rdx, %rcx

    /* ----- Half-step 2: src=rdx (now B), dst=rcx (now A) ----- */
    call    half_step_kernel
    /* Swap back so rdx=A, rcx=B for next tstep */
    xchgq   %rdx, %rcx

    /* Decrement tsteps counter and loop */
    decq    %r14
    jnz     .tstep_loop

    /* ---------- Epilogue ---------- */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret


/* ================================================================
 * Half-step kernel: updates dst from src for all interior points.
 * On entry:
 *   rdx = source array base
 *   rcx = destination array base
 *   rbx = stride_i (bytes)
 *   rbp = stride_j (bytes)
 *   r12 = n_minus_2
 *   r13 = limit_vec_k
 *   ymm14 = 6.0, ymm15 = 0.125
 * Clobbers: rax, r8, r9, r10, r11, rdi, ymm0-ymm13
 * Preserves: rbx, rbp, r12-r15, rdx, rcx
 * ================================================================ */
half_step_kernel:
    /* i-loop: i = 1 .. n_minus_2 (r15) */
    movq    $1, %r15
.i_loop:
    /* Initialize running pointers for j=1:
     *   center_ptr = src + i*stride_i + 1*stride_j
     *   north_ptr  = src + (i-1)*stride_i + 1*stride_j
     *   south_ptr  = src + (i+1)*stride_i + 1*stride_j
     *   dest_ptr   = dst + i*stride_i + 1*stride_j
     * We keep these in r9,r10,r11,rax and increment by stride_j each j.
     */
    leaq    (%rdx,%r15,8), %r8          # r8 = src + i*8 (temp)
    leaq    (%r8,%rbx), %r9             # r9 = center_ptr = src + i*stride_i + stride_j
    leaq    (%rdx,%r15,8), %r8
    leaq    (%r8,%rbx,-1), %r10         # r10 = north_ptr = src + (i-1)*stride_i + stride_j
    leaq    (%rdx,%r15,8), %r8
    leaq    (%r8,%rbx,1), %r11          # r11 = south_ptr = src + (i+1)*stride_i + stride_j
    leaq    (%rcx,%r15,8), %r8
    leaq    (%r8,%rbx), %rax            # rax = dest_ptr = dst + i*stride_i + stride_j

    /* j-loop: j = 1 .. n_minus_2 (r8) */
    movq    $1, %r8
.j_loop:
    /* ----- Vectorized k-loop (4 doubles per iteration) ----- */
    /* k from 1 to limit_vec_k (r13), step 4. Use rdi as k counter. */
    movq    $1, %rdi
.k_vec_loop:
    /* Load 7 vectors (left, center, right, north, south, west, east) */
    vmovupd -8(%r9,%rdi,8), %ymm0       # left   = center[k-1 .. k+2]
    vmovupd     (%r9,%rdi,8), %ymm1       # center = center[k   .. k+3]
    vmovupd  8(%r9,%rdi,8), %ymm2       # right  = center[k+1 .. k+4]
    vmovupd     (%r10,%rdi,8), %ymm3       # north
    vmovupd     (%r11,%rdi,8), %ymm4       # south
    vmovupd (%r9,%rdi,8), %ymm5
    vsubpd  (%rbp), %ymm5, %ymm5         # west  = center - stride_j (broadcast not needed, use memory operand)
    vmovupd (%r9,%rdi,8), %ymm6
    vaddpd  (%rbp), %ymm6, %ymm6         # east  = center + stride_j

    /* Compute laplacian = north + south + west + east + left + right - 6*center */
    vaddpd  %ymm4, %ymm3, %ymm7         # north + south
    vaddpd  %ymm5, %ymm7, %ymm7         # + west
    vaddpd  %ymm6, %ymm7, %ymm7         # + east
    vaddpd  %ymm0, %ymm7, %ymm7         # + left
    vaddpd  %ymm2, %ymm7, %ymm7         # + right
    vmulpd  %ymm14, %ymm1, %ymm8        # 6 * center
    vsubpd  %ymm8, %ymm7, %ymm7         # laplacian

    /* Update: center + 0.125 * laplacian */
    vmulpd  %ymm15, %ymm7, %ymm7        # 0.125 * laplacian
    vaddpd  %ymm1, %ymm7, %ymm7         # result

    /* Store result */
    vmovupd %ymm7, (%rax,%rdi,8)

    /* Next vector chunk */
    addq    $4, %rdi
    cmpq    %r13, %rdi
    jle     .k_vec_loop

    /* ----- Scalar cleanup loop (k = limit_vec_k+1 .. n_minus_2) ----- */
    incq    %rdi                        # k = limit_vec_k + 1
    cmpq    %r12, %rdi
    jg      .j_loop_done                # no scalar work if limit_vec_k == n_minus_2

.k_scalar_loop:
    /* Load 7 doubles using scalar SSE2 */
    movsd   -8(%r9,%rdi,8), %xmm0       # left
    movsd     (%r9,%rdi,8), %xmm1       # center
    movsd   8(%r9,%rdi,8), %xmm2        # right
    movsd     (%r10,%rdi,8), %xmm3       # north
    movsd     (%r11,%rdi,8), %xmm4       # south
    movsd (%r9,%rdi,8), %xmm5
    subsd (%rbp), %xmm5                 # west = center - stride_j
    movsd (%r9,%rdi,8), %xmm6
    addsd (%rbp), %xmm6                 # east = center + stride_j

    /* laplacian = north+south+west+east+left+right - 6*center */
    addsd   %xmm4, %xmm3
    addsd   %xmm5, %xmm3
    addsd   %xmm6, %xmm3
    addsd   %xmm0, %xmm3
    addsd   %xmm2, %xmm3
    mulsd   .LC_six(%rip), %xmm1, %xmm7 # 6*center
    subsd   %xmm7, %xmm3                # laplacian
    mulsd   .LC_eighth(%rip), %xmm3     # 0.125 * laplacian
    addsd   %xmm1, %xmm3                # result

    /* Store */
    movsd   %xmm3, (%rax,%rdi,8)

    incq    %rdi
    cmpq    %r12, %rdi
    jle     .k_scalar_loop

.j_loop_done:
    /* Advance running pointers by stride_j for next j */
    addq    %rbp, %r9
    addq    %rbp, %r10
    addq    %rbp, %r11
    addq    %rbp, %rax

    incq    %r8
    cmpq    %r12, %r8
    jle     .j_loop

    /* Next i */
    incq    %r15
    cmpq    %r12, %r15
    jle     .i_loop

    ret


.size heat3d, .-heat3d
