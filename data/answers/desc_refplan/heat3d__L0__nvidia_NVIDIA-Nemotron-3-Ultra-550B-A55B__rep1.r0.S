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

    /* n in rsi */
    movq    %rsi, %rbx              # rbx = n (save n)
    /* stride_j = n * 8 */
    leaq    (%rsi,%rsi,2), %r12     # r12 = 3*n
    leaq    (%r12,%rsi,4), %r12     # r12 = 3n + 4n = 7n? Wait, better: n*8 = n<<3
    /* Actually compute stride_j = n * 8 */
    movq    %rsi, %r12
    shlq    $3, %r12                # r12 = n * 8 (bytes per j step)

    /* stride_i = n * n * 8 */
    imulq   %rsi, %rsi              # rsi = n * n
    movq    %rsi, %r15
    shlq    $3, %r15                # r15 = n*n*8 (bytes per i plane)
    /* Restore n in rsi */
    movq    %rbx, %rsi

    /* vector_limit = 1 + ((n - 2) & -4) */
    leaq    -2(%rsi), %r11          # r11 = n - 2
    andq    $-4, %r11               # r11 = (n-2) & -4
    addq    $1, %r11                # r11 = 1 + ((n-2) & -4)

    /* Load constant 0.125 into ymm15 */
    vbroadcastsd const_0_125(%rip), %ymm15

    /* half-step loop */
.half_step_loop:
    /* source in rdx, dest in rcx */
    /* i loop from 1 to n-2 */
    movq    $1, %r8                 # i = 1
.i_loop:
    cmpq    %rbx, %r8               # compare i with n
    jge     .i_loop_end             # if i >= n, exit (but we need i < n-1, so i <= n-2)
    /* Actually we want i < n-1, so i <= n-2. Since n in rbx, condition: i < rbx - 1 */
    leaq    -1(%rbx), %rbp          # rbp = n - 1
    cmpq    %rbp, %r8
    jge     .i_loop_end

    /* j loop from 1 to n-2 */
    movq    $1, %r9                 # j = 1
.j_loop:
    cmpq    %rbp, %r9               # j < n-1?
    jge     .j_loop_end

    /* Compute base_src = source + i*stride_i + j*stride_j */
    movq    %rdx, %rax              # rax = source
    imulq   %r15, %r8, %rbx         # rbx = i * stride_i
    addq    %rbx, %rax
    imulq   %r12, %r9, %rbx         # rbx = j * stride_j
    addq    %rbx, %rax              # rax = base_src (center line for current i,j)

    /* Compute base_dest = dest + i*stride_i + j*stride_j */
    movq    %rcx, %r14              # r14 = dest
    addq    %rbx, %r14              # r14 = base_dest (since rbx already has j*stride_j, but we added i*stride_i? Wait, we used rbx for j*stride_j after using it for i*stride_i? We overwrote rbx. Let's recompute carefully.)
    /* Better: use separate registers for i*stride_i and j*stride_j. */
    /* We have r8=i, r9=j. Let's use rbp for n-1, but we need it. Let's use r13 for temporary. */
    /* Actually we can compute base_dest similarly. */
    /* We'll recompute: */
    movq    %rcx, %r14
    imulq   %r15, %r8, %rbx         # rbx = i * stride_i
    addq    %rbx, %r14
    imulq   %r12, %r9, %rbx         # rbx = j * stride_j
    addq    %rbx, %r14              # r14 = base_dest

    /* Now set up line pointers for source:
       center = rax
       i_plus1 = rax + r15
       i_minus1 = rax - r15
       j_plus1 = rax + r12
       j_minus1 = rax - r12
    */
    /* We'll keep rax as center. We'll compute others on the fly in the k loop using offsets. */

    /* Vectorized k loop: k from 1 to vector_limit-1, step 4 */
    movq    $1, %r10                # k = 1
.vector_k_loop:
    cmpq    %r11, %r10              # k < vector_limit?
    jge     .scalar_k_loop

    /* Load center (4 doubles) at rax + 8*k */
    vmovupd (%rax,%r10,8), %ymm0    # center
    /* Load i_plus1 at rax + r15 + 8*k */
    vmovupd (%rax,%r15,%r10,8), %ymm1
    /* Load i_minus1 at rax - r15 + 8*k */
    vmovupd (%rax,%r10,8), %ymm2    # temporarily center
    vsubpd  %ymm0, %ymm2, %ymm2     # ymm2 = center - center = 0? No, we need i_minus1.
    /* Better: load directly with offset. We can use base + offset addressing. */
    /* Since we have rax as center base, i_plus1 base = rax + r15, i_minus1 base = rax - r15.
       We can do: vmovupd (rax+r15,r10,8), %ymm1 etc. But AT&T syntax: disp(base,index,scale). */
    vmovupd %r15(%rax,%r10,8), %ymm1    # i_plus1
    vmovupd -%r15(%rax,%r10,8), %ymm2   # i_minus1
    vmovupd %r12(%rax,%r10,8), %ymm3    # j_plus1
    vmovupd -%r12(%rax,%r10,8), %ymm4   # j_minus1
    /* k_plus1 = center at k+1 => rax + 8*(k+1) = rax + 8*k + 32 */
    vmovupd 32(%rax,%r10,8), %ymm5      # k_plus1
    /* k_minus1 = center at k-1 => rax + 8*(k-1) = rax + 8*k - 32 */
    vmovupd -32(%rax,%r10,8), %ymm6     # k_minus1

    /* Compute d_i = i_plus1 - 2*center + i_minus1 */
    vmulpd  %ymm0, %ymm15, %ymm7        # ymm7 = 0.125 * center? No, we need 2*center.
    /* Actually compute 2*center: vaddpd %ymm0, %ymm0, %ymm7 */
    vaddpd  %ymm0, %ymm0, %ymm7         # ymm7 = 2*center
    vsubpd  %ymm7, %ymm1, %ymm8         # ymm8 = i_plus1 - 2*center
    vaddpd  %ymm2, %ymm8, %ymm8         # ymm8 = i_plus1 - 2*center + i_minus1

    /* Compute d_j = j_plus1 - 2*center + j_minus1 */
    vsubpd  %ymm7, %ymm3, %ymm9         # ymm9 = j_plus1 - 2*center
    vaddpd  %ymm4, %ymm9, %ymm9         # ymm9 = j_plus1 - 2*center + j_minus1

    /* Compute d_k = k_plus1 - 2*center + k_minus1 */
    vsubpd  %ymm7, %ymm5, %ymm10        # ymm10 = k_plus1 - 2*center
    vaddpd  %ymm6, %ymm10, %ymm10       # ymm10 = k_plus1 - 2*center + k_minus1

    /* Sum d_i + d_j + d_k */
    vaddpd  %ymm9, %ymm8, %ymm11        # ymm11 = d_i + d_j
    vaddpd  %ymm10, %ymm11, %ymm11      # ymm11 = d_i + d_j + d_k

    /* Multiply by 0.125 */
    vmulpd  %ymm15, %ymm11, %ymm11      # ymm11 = 0.125 * (d_i + d_j + d_k)

    /* Add center */
    vaddpd  %ymm0, %ymm11, %ymm11       # ymm11 = result

    /* Store to destination */
    vmovupd %ymm11, (%r14,%r10,8)

    /* Increment k by 4 */
    addq    $4, %r10
    jmp     .vector_k_loop

.scalar_k_loop:
    /* Scalar loop for remaining k from current r10 to n-2 (i.e., k < n-1) */
    cmpq    %rbp, %r10                  # k < n-1?
    jge     .j_increment

    /* Scalar computation for one k */
    /* Load center */
    vmovsd  (%rax,%r10,8), %xmm0
    /* Load neighbors */
    vmovsd  %r15(%rax,%r10,8), %xmm1    # i_plus1
    vmovsd  -%r15(%rax,%r10,8), %xmm2   # i_minus1
    vmovsd  %r12(%rax,%r10,8), %xmm3    # j_plus1
    vmovsd  -%r12(%rax,%r10,8), %xmm4   # j_minus1
    vmovsd  8(%rax,%r10,8), %xmm5       # k_plus1
    vmovsd  -8(%rax,%r10,8), %xmm6      # k_minus1

    /* Compute d_i = i_plus1 - 2*center + i_minus1 */
    vaddsd  %xmm0, %xmm0, %xmm7         # 2*center
    vsubsd  %xmm7, %xmm1, %xmm8         # i_plus1 - 2*center
    vaddsd  %xmm2, %xmm8, %xmm8         # + i_minus1

    /* Compute d_j */
    vsubsd  %xmm7, %xmm3, %xmm9         # j_plus1 - 2*center
    vaddsd  %xmm4, %xmm9, %xmm9         # + j_minus1

    /* Compute d_k */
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
    vmovsd  %xmm11, (%r14,%r10,8)

    /* Increment k */
    incq    %r10
    jmp     .scalar_k_loop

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
