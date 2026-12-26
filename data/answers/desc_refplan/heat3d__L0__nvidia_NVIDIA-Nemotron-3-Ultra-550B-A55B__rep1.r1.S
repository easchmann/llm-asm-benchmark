.section .rodata
.align 32
const_0_125:
    .double 0.125, 0.125, 0.125, 0.125

.section .text
.globl heat3d
.type heat3d, @function
heat3d:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    /* half_steps = 2 * tsteps */
    shlq    $1, %rdi                # rdi = 2 * tsteps

    /* rbx = n */
    movq    %rsi, %rbx              # rbx = n

    /* r15 = stride_i = n * n * 8 */
    movq    %rbx, %rax
    imulq   %rbx, %rax              # rax = n * n
    shlq    $3, %rax                # rax = n * n * 8
    movq    %rax, %r15              # r15 = stride_i

    /* r12 = vec_end = (n - 2) & -4 */
    leaq    -2(%rbx), %rax          # rax = n - 2
    andq    $-4, %rax               # rax = (n-2) & -4
    movq    %rax, %r12              # r12 = vec_end

    /* Load constant 0.125 into ymm15 */
    vbroadcastsd const_0_125(%rip), %ymm15

    /* Half-step loop */
.half_step_loop:
    /* source in rdx, dest in rcx */
    /* i loop from 1 to n-2 */
    movq    $1, %r8                 # i = 1
.i_loop:
    /* Check i <= n-2 */
    movq    %rbx, %rax
    subq    $2, %rax                # rax = n-2
    cmpq    %rax, %r8
    jg      .i_loop_end

    /* j loop from 1 to n-2 */
    movq    $1, %r9                 # j = 1
.j_loop:
    cmpq    %rax, %r9               # j <= n-2?
    jg      .j_loop_end

    /* Compute center_base = source + i*stride_i + j*stride_j */
    /* stride_j = n * 8 */
    movq    %rbx, %r10              # r10 = n
    shlq    $3, %r10                # r10 = stride_j (temporary)
    /* i * stride_i */
    movq    %r8, %rax               # rax = i
    imulq   %r15, %rax              # rax = i * stride_i
    /* j * stride_j */
    movq    %r9, %r11               # r11 = j
    imulq   %r10, %r11              # r11 = j * stride_j
    addq    %r11, %rax              # rax = i*stride_i + j*stride_j
    addq    %rdx, %rax              # rax = center_base (source)

    /* dest_base = dest + same offset */
    movq    %rax, %r14
    subq    %rdx, %r14
    addq    %rcx, %r14              # r14 = dest_base

    /* Neighbor bases */
    /* i_plus1_base = center_base + stride_i */
    leaq    (%rax, %r15), %r13      # r13 = i_plus1_base
    /* i_minus1_base = center_base - stride_i */
    movq    %rax, %r11
    subq    %r15, %r11              # r11 = i_minus1_base
    /* j_plus1_base = center_base + stride_j */
    leaq    (%rax, %r10), %rbp      # rbp = j_plus1_base
    /* j_minus1_base = center_base - stride_j */
    movq    %rax, %rsi
    subq    %r10, %rsi              # rsi = j_minus1_base

    /* k loop */
    movq    $1, %r10                # k = 1

    /* Vectorized part: k <= vec_end (r12) */
.vector_k_loop:
    cmpq    %r12, %r10
    jg      .scalar_k_loop

    /* Load center (4 doubles) */
    vmovupd (%rax, %r10, 8), %ymm0
    /* Load neighbors */
    vmovupd (%r13, %r10, 8), %ymm1      # i_plus1
    vmovupd (%r11, %r10, 8), %ymm2      # i_minus1
    vmovupd (%rbp, %r10, 8), %ymm3      # j_plus1
    vmovupd (%rsi, %r10, 8), %ymm4      # j_minus1
    vmovupd 32(%rax, %r10, 8), %ymm5    # k_plus1 (center + 32 bytes)
    vmovupd -32(%rax, %r10, 8), %ymm6   # k_minus1 (center - 32 bytes)

    /* d_i = i_plus1 - 2*center + i_minus1 */
    vaddpd  %ymm0, %ymm0, %ymm7         # ymm7 = 2*center
    vsubpd  %ymm7, %ymm1, %ymm8         # ymm8 = i_plus1 - 2*center
    vaddpd  %ymm2, %ymm8, %ymm8         # ymm8 = i_plus1 - 2*center + i_minus1

    /* d_j = j_plus1 - 2*center + j_minus1 */
    vsubpd  %ymm7, %ymm3, %ymm9         # ymm9 = j_plus1 - 2*center
    vaddpd  %ymm4, %ymm9, %ymm9         # ymm9 = j_plus1 - 2*center + j_minus1

    /* d_k = k_plus1 - 2*center + k_minus1 */
    vsubpd  %ymm7, %ymm5, %ymm10        # ymm10 = k_plus1 - 2*center
    vaddpd  %ymm6, %ymm10, %ymm10       # ymm10 = k_plus1 - 2*center + k_minus1

    /* Sum d_i + d_j + d_k */
    vaddpd  %ymm9, %ymm8, %ymm11        # ymm11 = d_i + d_j
    vaddpd  %ymm10, %ymm11, %ymm11      # ymm11 = d_i + d_j + d_k

    /* Multiply by 0.125 */
    vmulpd  %ymm15, %ymm11, %ymm11      # ymm11 = 0.125 * sum

    /* Add center */
    vaddpd  %ymm0, %ymm11, %ymm11       # ymm11 = result

    /* Store to destination */
    vmovupd %ymm11, (%r14, %r10, 8)

    /* Increment k by 4 */
    addq    $4, %r10
    jmp     .vector_k_loop

.scalar_k_loop:
    /* Scalar part: k <= n-2 */
    /* Compute n-1 in r12 (overwrite vec_end) */
    leaq    -1(%rbx), %r12              # r12 = n-1
.scalar_k_loop_cond:
    cmpq    %r12, %r10                  # k < n-1?
    jge     .j_increment

    /* Load center */
    vmovsd  (%rax, %r10, 8), %xmm0
    /* Load neighbors */
    vmovsd  (%r13, %r10, 8), %xmm1      # i_plus1
    vmovsd  (%r11, %r10, 8), %xmm2      # i_minus1
    vmovsd  (%rbp, %r10, 8), %xmm3      # j_plus1
    vmovsd  (%rsi, %r10, 8), %xmm4      # j_minus1
    vmovsd  8(%rax, %r10, 8), %xmm5     # k_plus1
    vmovsd  -8(%rax, %r10, 8), %xmm6    # k_minus1

    /* d_i = i_plus1 - 2*center + i_minus1 */
    vaddsd  %xmm0, %xmm0, %xmm7         # 2*center
    vsubsd  %xmm7, %xmm1, %xmm8         # i_plus1 - 2*center
    vaddsd  %xmm2, %xmm8, %xmm8         # + i_minus1

    /* d_j */
    vsubsd  %xmm7, %xmm3, %xmm9         # j_plus1 - 2*center
    vaddsd  %xmm4, %xmm9, %xmm9         # + j_minus1

    /* d_k */
    vsubsd  %xmm7, %xmm5, %xmm10        # k_plus1 - 2*center
    vaddsd  %xmm6, %xmm10, %xmm10       # + k_minus1

    /* Sum */
    vaddsd  %xmm9, %xmm8, %xmm11
    vaddsd  %xmm10, %xmm11, %xmm11

    /* Multiply by 0.125 */
    vmulsd  %xmm15, %xmm11, %xmm11      # xmm15 has 0.125 in low 64 bits

    /* Add center */
    vaddsd  %xmm0, %xmm11, %xmm11

    /* Store */
    vmovsd  %xmm11, (%r14, %r10, 8)

    /* Increment k */
    incq    %r10
    jmp     .scalar_k_loop_cond

.j_increment:
    incq    %r9
    jmp     .j_loop

.j_loop_end:
    incq    %r8
    jmp     .i_loop

.i_loop_end:
    /* Swap source and dest */
    xchgq   %rdx, %rcx

    /* Decrement half_steps and loop */
    decq    %rdi
    jnz     .half_step_loop

    /* Restore registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx

    vzeroupper
    ret

.size heat3d, .-heat3d
