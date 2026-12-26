.section .rodata
.align 32
const_0_125: .double 0.125
const_0_25:  .double 0.25

.section .text
.globl heat3d
.type heat3d, @function
heat3d:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B
    movq    %rdi, %r14          # r14 = tsteps
    movq    %rsi, %r15          # r15 = n
    movq    %rdx, %r12          # r12 = A base (src for first half-step)
    movq    %rcx, %r13          # r13 = B base (dst for first half-step)

    # Compute n_sq = n * n
    movq    %r15, %rax
    imulq   %r15, %rax
    movq    %rax, %rbx          # rbx = n_sq

    # n-2 for loop bounds
    movq    %r15, %rbp
    subq    $2, %rbp            # rbp = n-2

    # Broadcast constants using RIP-relative addressing via a register
    leaq    const_0_125(%rip), %rax
    vbroadcastsd (%rax), %ymm14   # 0.125
    leaq    const_0_25(%rip), %rax
    vbroadcastsd (%rax), %ymm15   # 0.25
    vxorpd   %ymm13, %ymm13, %ymm13          # zero register

    # half_steps = 2 * tsteps
    shlq    $1, %r14

    # Main loop over half-steps (each half-step does one stencil update)
    testq   %r14, %r14
    jle     .Lend_half_steps

.Lhalf_step_loop:
    # r12 = src base, r13 = dst base for this half-step

    # i loop from 1 to n-2
    movq    $1, %r10            # i = 1
    movq    %rbx, %r9           # i_n_sq = i * n_sq (for i=1, it's n_sq)
.L_i_loop:
    # j loop from 1 to n-2
    movq    $1, %r11            # j = 1
.L_j_loop:
    # Save i and j (r10, r11) to free them for pointer arithmetic and counters
    pushq   %r10
    pushq   %r11

    # Compute plane bases for current i
    # plane_curr_src = src + i_n_sq
    leaq    (%r12, %r9), %r8
    # plane_next_src = plane_curr_src + n_sq
    leaq    (%r8, %rbx), %rcx
    # plane_prev_src = plane_curr_src - n_sq
    movq    %r8, %rax
    subq    %rbx, %rax
    # plane_curr_dst = dst + i_n_sq
    leaq    (%r13, %r9), %rdx

    # Compute j * n in r10 (r11 holds j, r15 holds n)
    imulq   %r15, %r11, %r10    # r10 = j * n

    # Compute row pointers for k=1 (interior start)
    # up_src = plane_curr_src + (j-1)*n + 8
    leaq    8(%r8, %r10), %rsi
    subq    %r15, %rsi
    # down_src = plane_curr_src + (j+1)*n + 8
    leaq    8(%r8, %r10), %rdi
    addq    %r15, %rdi
    # curr_src = plane_curr_src + j*n + 8
    leaq    8(%r8, %r10), %r8
    # im1_src = plane_prev_src + j*n + 8
    leaq    8(%rax, %r10), %rax
    # ip1_src = plane_next_src + j*n + 8
    leaq    8(%rcx, %r10), %rcx
    # curr_dst = plane_curr_dst + j*n + 8
    leaq    8(%rdx, %r10), %rdx

    # Now pointers: r8=curr_src, rsi=up_src, rdi=down_src, rax=im1_src, rcx=ip1_src, rdx=curr_dst
    # r10 and r11 are free for loop counters

    # Determine vector iteration count (process 4 doubles per iteration)
    # Safe vector iterations require k+4 <= n-1 => k <= n-5.
    # Number of interior points = n-2 (in rbp). vec_iters = max(0, (rbp - 4) / 4 + 1) for rbp>=4.
    xorq    %r10, %r10          # vec_counter = 0
    movq    %rbp, %r11          # rem = n-2
    cmpq    $4, %rbp
    jl      .Lskip_vector
    movq    %rbp, %rax
    subq    $4, %rax
    shrq    $2, %rax
    incq    %rax                # rax = vec_iters
    movq    %rax, %r10          # vec_counter
    shlq    $2, %rax            # 4 * vec_iters
    subq    %rax, %r11          # rem = (n-2) - 4*vec_iters
.Lskip_vector:

    # Vector loop
    testq   %r10, %r10
    jz      .Lscalar_loop

    # Load v_prev (k=0) from curr_src - 8 (since curr_src points to k=1)
    vmovupd -8(%r8), %ymm5

.Lvec_loop:
    # Load current vectors
    vmovupd (%r8), %ymm0       # v_curr
    vmovupd (%rsi), %ymm1      # v_up
    vmovupd (%rdi), %ymm2      # v_down
    vmovupd (%rax), %ymm3      # v_im1
    vmovupd (%rcx), %ymm4      # v_ip1

    # Load next 64 bits (1 double) for right neighbor (k+4) safely
    vxorpd  %xmm6, %xmm6, %xmm6
    vmovsd  32(%r8), %xmm6
    vinsertf128 $1, %xmm13, %ymm6, %ymm6   # ymm6 = [k+4, 0, 0, 0]

    # Left neighbor: [k-1, k, k+1, k+2] = alignr 24(v_prev, v_curr)
    vpalignr $24, %ymm0, %ymm5, %ymm7

    # Right neighbor: [k+1, k+2, k+3, k+4] = alignr 8(v_next128, v_curr)
    vpalignr $8, %ymm6, %ymm0, %ymm8

    # Update v_prev for next iteration
    vmovaps %ymm0, %ymm5

    # Sum neighbors: up + down + im1 + ip1 + left + right
    vaddpd  %ymm1, %ymm2, %ymm9
    vaddpd  %ymm3, %ymm4, %ymm10
    vaddpd  %ymm7, %ymm8, %ymm11
    vaddpd  %ymm9, %ymm10, %ymm9
    vaddpd  %ymm11, %ymm9, %ymm9    # ymm9 = sum_neighbors

    # result = 0.125 * sum_neighbors + 0.25 * v_curr
    vmulpd  %ymm14, %ymm9, %ymm9    # 0.125 * sum
    vmulpd  %ymm15, %ymm0, %ymm0    # 0.25 * curr
    vaddpd  %ymm0, %ymm9, %ymm0     # result in ymm0

    # Store result
    vmovupd %ymm0, (%rdx)

    # Advance pointers by 32 bytes (4 doubles)
    addq    $32, %r8
    addq    $32, %rsi
    addq    $32, %rdi
    addq    $32, %rax
    addq    $32, %rcx
    addq    $32, %rdx

    # Decrement vector counter
    decq    %r10
    jnz     .Lvec_loop

# Scalar loop for remaining elements
.Lscalar_loop:
    testq   %r11, %r11
    jz      .Lend_k_loop

.Lscalar_loop_body:
    # Load neighbors (scalar)
    vmovsd  (%r8), %xmm0       # curr
    vmovsd  (%rsi), %xmm1      # up
    vmovsd  (%rdi), %xmm2      # down
    vmovsd  (%rax), %xmm3      # im1
    vmovsd  (%rcx), %xmm4      # ip1
    vmovsd  -8(%r8), %xmm5     # left
    vmovsd  8(%r8), %xmm6      # right

    # sum = up + down + im1 + ip1 + left + right
    vaddsd  %xmm1, %xmm2, %xmm7
    vaddsd  %xmm3, %xmm4, %xmm8
    vaddsd  %xmm5, %xmm6, %xmm9
    vaddsd  %xmm7, %xmm8, %xmm7
    vaddsd  %xmm9, %xmm7, %xmm7

    # result = 0.125 * sum + 0.25 * curr
    vmulsd  %xmm14, %xmm7, %xmm7
    vmulsd  %xmm15, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm7, %xmm0

    # Store result
    vmovsd  %xmm0, (%rdx)

    # Advance pointers by 8 bytes (1 double)
    addq    $8, %r8
    addq    $8, %rsi
    addq    $8, %rdi
    addq    $8, %rax
    addq    $8, %rcx
    addq    $8, %rdx

    decq    %r11
    jnz     .Lscalar_loop_body

.Lend_k_loop:
    # Restore j and i
    popq    %r11
    popq    %r10

    # Next j
    incq    %r11
    cmpq    %rbp, %r11
    jle     .L_j_loop

    # Next i: update i_n_sq
    addq    %rbx, %r9
    incq    %r10
    cmpq    %rbp, %r10
    jle     .L_i_loop

    # Swap src and dst for next half-step
    xchgq   %r12, %r13

    # Decrement half_steps
    decq    %r14
    jnz     .Lhalf_step_loop

.Lend_half_steps:
    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
