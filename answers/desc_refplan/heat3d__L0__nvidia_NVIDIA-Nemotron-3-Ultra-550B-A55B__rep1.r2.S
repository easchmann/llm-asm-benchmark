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

    /* Arguments: rdi = tsteps, rsi = n, rdx = A, rcx = B */
    /* r15 = half_steps = 2 * tsteps */
    movq    %rdi, %r15
    shlq    $1, %r15

    /* Compute vec_end = 1 + ((n-2) & -4) in rdi */
    movq    %rsi, %rdi            # rdi = n
    leaq    -2(%rdi), %rdi        # rdi = n-2
    andq    $-4, %rdi             # rdi = (n-2) & -4
    incq    %rdi                  # rdi = vec_end

    /* Compute stride_i = 8*n*n in r10 */
    movq    %rsi, %r10            # r10 = n
    imulq   %rsi, %r10            # r10 = n*n
    shlq    $3, %r10              # r10 = 8*n*n (stride_i)

    /* Compute stride_j = 8*n in rsi */
    shlq    $3, %rsi              # rsi = 8*n (stride_j)

    /* rdx = src_base (A), rcx = dst_base (B) */
    /* r8 = i = 1, r9 = j = 1 */
    movq    $1, %r8
    movq    $1, %r9

    /* Load constant 0.125 into ymm15 */
    vbroadcastsd const_0_125(%rip), %ymm15

/* Half-step loop */
.half_step_loop:
    /* i loop from 1 to n-2 */
.i_loop:
    /* Compute n-2 in rax for loop limit */
    movq    %rsi, %rax
    shrq    $3, %rax              # rax = n
    subq    $2, %rax              # rax = n-2
    cmpq    %rax, %r8
    jg      .i_loop_end

    /* j loop from 1 to n-2 */
    movq    $1, %r9
.j_loop:
    /* Compute n-2 in rax for loop limit */
    movq    %rsi, %rax
    shrq    $3, %rax
    subq    $2, %rax              # rax = n-2
    cmpq    %rax, %r9
    jg      .j_loop_end

    /* Compute vec_end = 1 + ((n-2) & -4) from rax (which holds n-2) */
    movq    %rax, %rdi
    andq    $-4, %rdi
    incq    %rdi                  # rdi = vec_end

    /* Compute center_base = src_base + i*stride_i + j*stride_j -> rax */
    movq    %rdx, %rax            # rax = src_base
    movq    %r8, %r11
    imulq   %r10, %r11            # r11 = i*stride_i
    addq    %r11, %rax
    movq    %r9, %r11
    imulq   %rsi, %r11            # r11 = j*stride_j
    addq    %r11, %rax            # rax = center_base

    /* Compute dest_base = dst_base + i*stride_i + j*stride_j -> rbx */
    movq    %rcx, %rbx            # rbx = dst_base
    movq    %r8, %r11
    imulq   %r10, %r11            # r11 = i*stride_i
    addq    %r11, %rbx
    movq    %r9, %r11
    imulq   %rsi, %r11            # r11 = j*stride_j
    addq    %r11, %rbx            # rbx = dest_base

    /* Compute neighbor pointers */
    leaq    (%rax, %r10), %rbp    # rbp = i_plus1_base = center_base + stride_i
    movq    %rax, %r12
    subq    %r10, %r12            # r12 = i_minus1_base = center_base - stride_i
    leaq    (%rax, %rsi), %r13    # r13 = j_plus1_base = center_base + stride_j
    movq    %rax, %r14
    subq    %rsi, %r14            # r14 = j_minus1_base = center_base - stride_j

    /* k loop */
    movq    $1, %r11              # k = 1

/* Vectorized part: k < vec_end (rdi) */
.vector_loop:
    cmpq    %rdi, %r11
    jge     .scalar_loop

    /* Load 4 doubles each */
    vmovupd (%rax, %r11, 8), %ymm0        # center
    vmovupd (%rbp, %r11, 8), %ymm1        # i_plus1
    vmovupd (%r12, %r11, 8), %ymm2        # i_minus1
    vmovupd (%r13, %r11, 8), %ymm3        # j_plus1
    vmovupd (%r14, %r11, 8), %ymm4        # j_minus1
    vmovupd 8(%rax, %r11, 8), %ymm5       # k_plus1
    vmovupd -8(%rax, %r11, 8), %ymm6      # k_minus1

    /* d_i = i_plus1 - 2*center + i_minus1 */
    vaddpd  %ymm0, %ymm0, %ymm7           # ymm7 = 2*center
    vsubpd  %ymm7, %ymm1, %ymm8           # ymm8 = i_plus1 - 2*center
    vaddpd  %ymm2, %ymm8, %ymm8           # ymm8 = d_i

    /* d_j = j_plus1 - 2*center + j_minus1 */
    vsubpd  %ymm7, %ymm3, %ymm9           # ymm9 = j_plus1 - 2*center
    vaddpd  %ymm4, %ymm9, %ymm9           # ymm9 = d_j

    /* d_k = k_plus1 - 2*center + k_minus1 */
    vsubpd  %ymm7, %ymm5, %ymm10          # ymm10 = k_plus1 - 2*center
    vaddpd  %ymm6, %ymm10, %ymm10         # ymm10 = d_k

    /* sum = d_i + d_j + d_k */
    vaddpd  %ymm9, %ymm8, %ymm11          # ymm11 = d_i + d_j
    vaddpd  %ymm10, %ymm11, %ymm11        # ymm11 = sum

    /* result = 0.125 * sum + center */
    vmulpd  %ymm15, %ymm11, %ymm11
    vaddpd  %ymm0, %ymm11, %ymm11

    /* Store to destination */
    vmovupd %ymm11, (%rbx, %r11, 8)

    /* Next vector (k += 4) */
    addq    $4, %r11
    jmp     .vector_loop

/* Scalar part: k < n-1 */
.scalar_loop:
    /* Compute n-1 in rdi */
    movq    %rsi, %rax
    shrq    $3, %rax
    decq    %rax
    movq    %rax, %rdi

.scalar_loop_cond:
    cmpq    %rdi, %r11
    jge     .j_increment

    /* Load one double each */
    vmovsd  (%rax, %r11, 8), %xmm0        # center
    vmovsd  (%rbp, %r11, 8), %xmm1        # i_plus1
    vmovsd  (%r12, %r11, 8), %xmm2        # i_minus1
    vmovsd  (%r13, %r11, 8), %xmm3        # j_plus1
    vmovsd  (%r14, %r11, 8), %xmm4        # j_minus1
    vmovsd  8(%rax, %r11, 8), %xmm5       # k_plus1
    vmovsd  -8(%rax, %r11, 8), %xmm6      # k_minus1

    /* d_i */
    vaddsd  %xmm0, %xmm0, %xmm7
    vsubsd  %xmm7, %xmm1, %xmm8
    vaddsd  %xmm2, %xmm8, %xmm8

    /* d_j */
    vsubsd  %xmm7, %xmm3, %xmm9
    vaddsd  %xmm4, %xmm9, %xmm9

    /* d_k */
    vsubsd  %xmm7, %xmm5, %xmm10
    vaddsd  %xmm6, %xmm10, %xmm10

    /* sum */
    vaddsd  %xmm9, %xmm8, %xmm11
    vaddsd  %xmm10, %xmm11, %xmm11

    /* result */
    vmulsd  %xmm15, %xmm11, %xmm11
    vaddsd  %xmm0, %xmm11, %xmm11

    /* Store */
    vmovsd  %xmm11, (%rbx, %r11, 8)

    /* Next k */
    incq    %r11
    jmp     .scalar_loop_cond

.j_increment:
    incq    %r9
    jmp     .j_loop

.j_loop_end:
    incq    %r8
    jmp     .i_loop

.i_loop_end:
    /* Swap source and destination */
    xchgq   %rdx, %rcx

    /* Decrement half_steps and loop */
    decq    %r15
    jnz     .half_step_loop

    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx

    vzeroupper
    ret

.size heat3d, .-heat3d
