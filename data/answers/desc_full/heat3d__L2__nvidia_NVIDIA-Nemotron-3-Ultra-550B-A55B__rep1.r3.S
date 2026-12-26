.section .rodata
.align 16
const_0_125_2x: .double 0.125, 0.125
const_0_25_2x:  .double 0.25,  0.25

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

    # Load constants into xmm registers (128-bit, two doubles each)
    vmovapd const_0_125_2x(%rip), %xmm14   # 0.125
    vmovapd const_0_25_2x(%rip),  %xmm15   # 0.25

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

    # Determine vector iteration count (process 2 doubles per iteration)
    # Number of interior points = n-2 (in rbp). vec_iters = (rbp) / 2, rem = rbp % 2.
    movq    %rbp, %r10          # total interior points
    shrq    $1, %r10            # vec_iters = (n-2)/2
    movq    %rbp, %r11
    andq    $1, %r11            # rem = (n-2) % 2

    # Vector loop (128-bit, 2 doubles per iteration)
    testq   %r10, %r10
    jz      .Lscalar_loop

.Lvec_loop:
    # Load current vectors (2 doubles each)
    vmovupd (%r8), %xmm0       # v_curr (k, k+1)
    vmovupd (%rsi), %xmm1      # v_up
    vmovupd (%rdi), %xmm2      # v_down
    vmovupd (%rax), %xmm3      # v_im1
    vmovupd (%rcx), %xmm4      # v_ip1
    # Left neighbor: (k-1, k)
    vmovupd -8(%r8), %xmm5
    # Right neighbor: (k+1, k+2)
    vmovupd 8(%r8), %xmm6

    # Sum neighbors: up + down + im1 + ip1 + left + right
    vaddpd  %xmm1, %xmm2, %xmm7
    vaddpd  %xmm3, %xmm4, %xmm8
    vaddpd  %xmm5, %xmm6, %xmm9
    vaddpd  %xmm7, %xmm8, %xmm7
    vaddpd  %xmm9, %xmm7, %xmm7    # xmm7 = sum_neighbors

    # result = 0.125 * sum_neighbors + 0.25 * v_curr
    vmulpd  %xmm14, %xmm7, %xmm7    # 0.125 * sum
    vmulpd  %xmm15, %xmm0, %xmm0    # 0.25 * curr
    vaddpd  %xmm0, %xmm7, %xmm0     # result in xmm0

    # Store result
    vmovupd %xmm0, (%rdx)

    # Advance pointers by 16 bytes (2 doubles)
    addq    $16, %r8
    addq    $16, %rsi
    addq    $16, %rdi
    addq    $16, %rax
    addq    $16, %rcx
    addq    $16, %rdx

    # Decrement vector counter
    decq    %r10
    jnz     .Lvec_loop

# Scalar loop for remaining element (0 or 1)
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
