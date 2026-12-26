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

    /* Move array pointers to rsi (src) and rdi (dst) for kernel */
    movq    %rdx, %rsi            # rsi = A (initial source)
    movq    %rcx, %rdi            # rdi = B (initial dest)

    /* ============ Main tsteps loop ============ */
.tstep_loop:
    /* ----- Half-step 1: src=rsi (A), dst=rdi (B) ----- */
    call    half_step_kernel
    /* Swap source and destination pointers */
    xchgq   %rsi, %rdi

    /* ----- Half-step 2: src=rsi (now B), dst=rdi (now A) ----- */
    call    half_step_kernel
    /* Swap back so rsi=A, rdi=B for next tstep */
    xchgq   %rsi, %rdi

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
 *   rsi = source array base (clobbered)
 *   rdi = destination array base (clobbered)
 *   rbx = stride_i (bytes, preserved)
 *   rbp = stride_j (bytes, preserved)
 *   r12 = n_minus_2 (preserved)
 *   r13 = limit_vec_k (preserved)
 *   ymm14 = 6.0, ymm15 = 0.125 (preserved)
 * Clobbers: rax, rcx, rdx, r8, r9, r10, r11, rsi, rdi, ymm0-ymm13
 * Preserves: rbx, rbp, r12, r13, r14, r15
 * ================================================================ */
.align 16
half_step_kernel:
    /* Save r14, r15 to use as base pointers for i-loop */
    pushq   %r14
    pushq   %r15

    /* Initialize base pointers for i=1:
     *   r14 = src_base_i       = src + stride_i
     *   r15 = src_base_i_north = src
     *   r10 = src_base_i_south = src + 2*stride_i
     *   r11 = dst_base_i       = dst + stride_i
     */
    leaq    (%rsi,%rbx), %r14
    movq    %rsi, %r15
    leaq    (%rsi,%rbx,2), %r10
    leaq    (%rdi,%rbx), %r11

    /* i-loop counter in r12? r12 is n_minus_2 (callee-saved, preserved). Use r8 for i counter. */
    movq    $1, %r8             # i = 1

.i_loop:
    /* Initialize running pointers for j=1 from base pointers */
    /* center_ptr = src_base_i + stride_j */
    leaq    (%r14,%rbp), %rdx
    /* north_ptr = src_base_i_north + stride_j */
    leaq    (%r15,%rbp), %rcx
    /* south_ptr = src_base_i_south + stride_j */
    leaq    (%r10,%rbp), %rax
    /* west_ptr = center_ptr - stride_j */
    leaq    -8(%rdx,%rbp), %rsi
    /* east_ptr = center_ptr + stride_j */
    leaq    (%rdx,%rbp), %rdi
    /* dest_ptr = dst_base_i + stride_j */
    leaq    (%r11,%rbp), %r9

    /* j-loop counter */
    movq    $1, %r10            # j = 1 (reuse r10, base pointer not needed during j-loop)

.j_loop:
    /* ----- Vectorized k-loop (4 doubles per iteration) ----- */
    /* k from 1 to limit_vec_k (r13), step 4. Use r11 as k counter. */
    movq    $1, %r11
.k_vec_loop:
    /* Load 7 vectors: center, north, south, west, east, left, right */
    vmovupd (%rdx,%r11,8), %ymm0       # center = center[k .. k+3]
    vmovupd (%rcx,%r11,8), %ymm1       # north
    vmovupd (%rax,%r11,8), %ymm2       # south
    vmovupd (%rsi,%r11,8), %ymm3       # west
    vmovupd (%rdi,%r11,8), %ymm4       # east
    vmovupd -8(%rdx,%r11,8), %ymm5     # left   = center[k-1 .. k+2]
    vmovupd 8(%rdx,%r11,8), %ymm6      # right  = center[k+1 .. k+4]

    /* Compute laplacian = north + south + west + east + left + right - 6*center */
    vaddpd  %ymm2, %ymm1, %ymm7       # north + south
    vaddpd  %ymm4, %ymm3, %ymm3       # west + east
    vaddpd  %ymm3, %ymm7, %ymm7       # + west + east
    vaddpd  %ymm5, %ymm7, %ymm7       # + left
    vaddpd  %ymm6, %ymm7, %ymm7       # + right
    vmulpd  %ymm14, %ymm0, %ymm8      # 6 * center
    vsubpd  %ymm8, %ymm7, %ymm7       # laplacian

    /* Update: center + 0.125 * laplacian */
    vmulpd  %ymm15, %ymm7, %ymm7      # 0.125 * laplacian
    vaddpd  %ymm0, %ymm7, %ymm7       # result

    /* Store result */
    vmovupd %ymm7, (%r9,%r11,8)

    /* Next vector chunk */
    addq    $4, %r11
    cmpq    %r13, %r11
    jle     .k_vec_loop

    /* ----- Scalar cleanup loop (k = limit_vec_k+1 .. n_minus_2) ----- */
    leaq    1(%r13), %r11              # k = limit_vec_k + 1
    cmpq    %r12, %r11
    jg      .j_loop_done              # no scalar work if limit_vec_k == n_minus_2

.k_scalar_loop:
    /* Load 7 doubles using scalar SSE2 */
    movsd   (%rdx,%r11,8), %xmm0       # center
    movsd   (%rcx,%r11,8), %xmm1       # north
    movsd   (%rax,%r11,8), %xmm2       # south
    movsd   (%rsi,%r11,8), %xmm3       # west
    movsd   (%rdi,%r11,8), %xmm4       # east
    movsd   -8(%rdx,%r11,8), %xmm5     # left
    movsd   8(%rdx,%r11,8), %xmm6      # right

    /* laplacian = north+south+west+east+left+right - 6*center */
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1
    addsd   %xmm6, %xmm1
    movsd   %xmm0, %xmm7
    mulsd   .LC_six(%rip), %xmm7      # 6*center
    subsd   %xmm7, %xmm1              # laplacian
    mulsd   .LC_eighth(%rip), %xmm1   # 0.125 * laplacian
    addsd   %xmm0, %xmm1              # result

    /* Store */
    movsd   %xmm1, (%r9,%r11,8)

    incq    %r11
    cmpq    %r12, %r11
    jle     .k_scalar_loop

.j_loop_done:
    /* Advance running pointers by stride_j for next j */
    addq    %rbp, %rdx
    addq    %rbp, %rcx
    addq    %rbp, %rax
    addq    %rbp, %rsi
    addq    %rbp, %rdi
    addq    %rbp, %r9

    incq    %r10
    cmpq    %r12, %r10
    jle     .j_loop

    /* Next i: update base pointers by adding stride_i */
    addq    %rbx, %r14
    addq    %rbx, %r15
    addq    %rbx, %r10   # r10 was src_base_i_south, now reused
    addq    %rbx, %r11   # r11 was dst_base_i, now reused

    incq    %r8
    cmpq    %r12, %r8
    jle     .i_loop

    /* Restore r14, r15 and return */
    popq    %r15
    popq    %r14
    ret


.size heat3d, .-heat3d
