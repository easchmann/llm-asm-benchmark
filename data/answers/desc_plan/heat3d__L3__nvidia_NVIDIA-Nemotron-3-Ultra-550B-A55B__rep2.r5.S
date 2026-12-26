/*
 * 3D Heat Equation Solver - AVX2 Implementation
 *
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64 ABI:
 *   rdi = tsteps
 *   rsi = n
 *   rdx = A
 *   rcx = B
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
    subq    $2, %r12              # r12 = n_minus_2 (interior loop bound)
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

    /* Save tsteps counter */
    movq    %rdi, %r14            # r14 = tsteps

    /* Array pointers: rsi = src, rdi = dst */
    movq    %rdx, %rsi            # rsi = A (initial source)
    movq    %rcx, %rdi            # rdi = B (initial dest)

    /* ============ Main tsteps loop ============ */
.tstep_loop:
    /* ----- Half-step 1: src=rsi, dst=rdi ----- */
    call    .half_step

    /* Swap source and destination pointers */
    xchgq   %rsi, %rdi

    /* ----- Half-step 2: src=rsi, dst=rdi ----- */
    call    .half_step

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
 *   rdi = source array base
 *   rsi = destination array base
 *   rbx = stride_i (bytes)
 *   rbp = stride_j (bytes)
 *   r12 = n_minus_2
 *   r13 = limit_vec_k
 *   ymm14 = 6.0, ymm15 = 0.125
 * Clobbers: rax, rcx, rdx, r8, r9, r10, r11, rdi, rsi, ymm0-ymm13
 * Preserves: rbx, rbp, r12, r13, r14, r15
 * ================================================================ */
.align 16
.half_step:
    pushq   %r14
    pushq   %r15

    /* r14 = i counter, r15 = j counter */
    movq    $1, %r14

.i_loop:
    /* Compute i_stride = i * stride_i */
    movq    %r14, %rax
    imulq   %rbx, %rax            # rax = i_stride

    /* Compute row pointers for j=1 */
    /* center_row = src + i_stride + stride_j */
    leaq    (%rdi,%rax,%rbp), %r8        # r8 = center_row
    /* north_row = src + i_stride - stride_i + stride_j */
    leaq    (%rdi,%rax), %rcx
    subq    %rbx, %rcx
    addq    %rbp, %rcx            # rcx = north_row
    /* south_row = src + i_stride + stride_i + stride_j */
    leaq    (%rdi,%rax), %rdx
    addq    %rbx, %rdx
    addq    %rbp, %rdx            # rdx = south_row
    /* west_row = src + i_stride */
    leaq    (%rdi,%rax), %r9              # r9 = west_row
    /* east_row = src + i_stride + 2*stride_j */
    leaq    (%rdi,%rax,%rbp,2), %r10       # r10 = east_row
    /* dest_row = dst + i_stride + stride_j */
    leaq    (%rsi,%rax,%rbp), %r11        # r11 = dest_row

    movq    $1, %r15            # j = 1

.j_loop:
    /* Vectorized k-loop: k from 1 to limit_vec_k step 4 */
    movq    $1, %rax            # k counter in rax

.k_vec_loop:
    /* Load center, left, right from center_row (r8) */
    vmovupd (%r8,%rax,8), %ymm0          # center[k..k+3]
    vmovupd -8(%r8,%rax,8), %ymm1        # left[k..k+3]
    vmovupd 8(%r8,%rax,8), %ymm2         # right[k..k+3]

    /* Load other planes */
    vmovupd (%rcx,%rax,8), %ymm3         # north
    vmovupd (%rdx,%rax,8), %ymm4         # south
    vmovupd (%r9,%rax,8), %ymm5          # west
    vmovupd (%r10,%rax,8), %ymm6         # east

    /* Compute laplacian = north+south+west+east+left+right - 6*center */
    vaddpd  %ymm4, %ymm3, %ymm7          # north + south
    vaddpd  %ymm6, %ymm5, %ymm5          # west + east
    vaddpd  %ymm5, %ymm7, %ymm7          # + west + east
    vaddpd  %ymm1, %ymm7, %ymm7          # + left
    vaddpd  %ymm2, %ymm7, %ymm7          # + right
    vmulpd  %ymm14, %ymm0, %ymm8         # 6 * center
    vsubpd  %ymm8, %ymm7, %ymm7          # laplacian

    /* Update: center + 0.125 * laplacian */
    vmulpd  %ymm15, %ymm7, %ymm7
    vaddpd  %ymm0, %ymm7, %ymm7

    /* Store result */
    vmovupd %ymm7, (%r11,%rax,8)

    addq    $4, %rax
    cmpq    %r13, %rax
    jle     .k_vec_loop

    /* ----- Scalar cleanup loop ----- */
    leaq    1(%r13), %rax         # k = limit_vec_k + 1
    cmpq    %r12, %rax
    jg      .k_scalar_done

.k_scalar_loop:
    /* Load 7 doubles */
    movsd   (%r8,%rax,8), %xmm0            # center
    movsd   (%rcx,%rax,8), %xmm1           # north
    movsd   (%rdx,%rax,8), %xmm2           # south
    movsd   (%r9,%rax,8), %xmm3            # west
    movsd   (%r10,%rax,8), %xmm4           # east
    movsd   -8(%r8,%rax,8), %xmm5          # left
    movsd   8(%r8,%rax,8), %xmm6           # right

    /* laplacian = north+south+west+east+left+right - 6*center */
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1
    addsd   %xmm6, %xmm1
    movsd   %xmm0, %xmm7
    mulsd   .LC_six(%rip), %xmm7
    subsd   %xmm7, %xmm1
    mulsd   .LC_eighth(%rip), %xmm1
    addsd   %xmm0, %xmm1

    /* Store */
    movsd   %xmm1, (%r11,%rax,8)

    incq    %rax
    cmpq    %r12, %rax
    jle     .k_scalar_loop

.k_scalar_done:
    /* Advance row pointers by stride_j for next j */
    addq    %rbp, %r8
    addq    %rbp, %rcx
    addq    %rbp, %rdx
    addq    %rbp, %r9
    addq    %rbp, %r10
    addq    %rbp, %r11

    incq    %r15
    cmpq    %r12, %r15
    jle     .j_loop

    /* Next i */
    incq    %r14
    cmpq    %r12, %r14
    jle     .i_loop

    popq    %r15
    popq    %r14
    ret

.size heat3d, .-heat3d
