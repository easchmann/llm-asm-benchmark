.section .rodata
.align 32
const_0_125:
    .double 0.125
const_m2:
    .double -2.0

.section .text
.align 16
.globl heat3d
heat3d:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # Allocate stack space for constants and saved pointers (64 bytes = 8 slots)
    subq    $64, %rsp

    # Arguments: rdi = tsteps, rsi = n, rdx = A, rcx = B
    movq    %rdx, %r14          # src = A
    movq    %rcx, %r15          # dst = B
    movq    %rdi, %rbx          # half_steps = tsteps
    shlq    $1, %rbx            # half_steps = 2 * tsteps

    # Compute n_8 = n*8, n2_8 = n*n*8, and k_limit_vec = n-5
    movq    %rsi, %r12          # r12 = n
    movq    %rsi, %r13
    imulq   %r12, %r13          # r13 = n*n
    movq    %r12, %rdx
    subq    $5, %rdx            # k_limit_vec = n-5
    movq    %rdx, (%rsp)        # store k_limit_vec at [rsp]
    shlq    $3, %r12            # r12 = n_8
    shlq    $3, %r13            # r13 = n2_8

    # Load constants into YMM registers
    vbroadcastsd  const_0_125(%rip), %ymm14   # ymm14 = 0.125
    vbroadcastsd  const_m2(%rip), %ymm15      # ymm15 = -2.0

# ================================================================
# Main loop over half-steps (each half-step: src -> dst)
# ================================================================
.L_half_step_loop:
    # ------------------------------------------------------------
    # Half-step setup: compute initial j=1 pointers for i=1
    # and store them to the save slots on the stack.
    # ------------------------------------------------------------
    movq    %r12, %rdx
    addq    %rdx, %rdx                # rdx = 2*n_8
    movq    %r13, %rcx
    addq    %rcx, %rcx                # rcx = 2*n2_8

    # src_center = src + n2_8 + n_8
    movq    %r14, %rdi
    addq    %r13, %rdi
    addq    %r12, %rdi
    # src_jm1    = src + n2_8
    leaq    (%r14,%r13), %r8
    # src_jp1    = src + n2_8 + 2*n_8
    movq    %r14, %r9
    addq    %r13, %r9
    addq    %rdx, %r9
    # src_im1    = src + n_8
    leaq    (%r14,%r12), %r10
    # src_ip1    = src + 2*n2_8 + n_8
    movq    %r14, %r11
    addq    %rcx, %r11
    addq    %r12, %r11
    # dst_center = dst + n2_8 + n_8
    movq    %r15, %rax
    addq    %r13, %rax
    addq    %r12, %rax

    # Store to save slots (offsets from rsp: 8,16,24,32,40,48)
    movq    %rdi, 8(%rsp)
    movq    %r8,  16(%rsp)
    movq    %r9,  24(%rsp)
    movq    %r10, 32(%rsp)
    movq    %r11, 40(%rsp)
    movq    %rax, 48(%rsp)

    # Initialize i_counter = n-2 (rbp)
    movq    (%rsp), %rdx              # load k_limit_vec
    leaq    3(%rdx), %rbp             # rbp = n-2

# ------------------------------------------------------------
# Loop over i (1 .. n-2)
# ------------------------------------------------------------
.L_i_loop:
    # Load j=1 pointers for current i from save slots
    movq    8(%rsp), %rdi
    movq    16(%rsp), %r8
    movq    24(%rsp), %r9
    movq    32(%rsp), %r10
    movq    40(%rsp), %r11
    movq    48(%rsp), %rax

    # Initialize j_counter = n-2 (rsi)
    movq    (%rsp), %rdx
    leaq    3(%rdx), %rsi

# ------------------------------------------------------------
# Loop over j (1 .. n-2)
# ------------------------------------------------------------
.L_j_loop:
    # k loop: vectorized + scalar cleanup
    movq    $1, %rcx                  # k = 1
    movq    (%rsp), %rdx              # k_limit_vec = n-5

# Vectorized loop (process 4 k values per iteration)
.L_k_vec_loop:
    # Load neighbors
    vmovupd -8(%rdi,%rcx,8), %ymm0    # v_left   (k-1)
    vmovupd   (%rdi,%rcx,8), %ymm1    # v_center (k)
    vmovupd  8(%rdi,%rcx,8), %ymm2    # v_right  (k+1)
    vmovupd   (%r8,%rcx,8),  %ymm3    # v_jm1
    vmovupd   (%r9,%rcx,8),  %ymm4    # v_jp1
    vmovupd   (%r10,%rcx,8), %ymm5    # v_im1
    vmovupd   (%r11,%rcx,8), %ymm6    # v_ip1

    # -2 * v_center
    vmulpd  %ymm15, %ymm1, %ymm7

    # Second difference along k: left - 2*center + right
    vaddpd  %ymm7, %ymm0, %ymm8
    vaddpd  %ymm2, %ymm8, %ymm8

    # Second difference along j: jm1 - 2*center + jp1
    vaddpd  %ymm7, %ymm3, %ymm9
    vaddpd  %ymm4, %ymm9, %ymm9

    # Second difference along i: im1 - 2*center + ip1
    vaddpd  %ymm7, %ymm5, %ymm10
    vaddpd  %ymm6, %ymm10, %ymm10

    # Sum the three second differences
    vaddpd  %ymm9, %ymm8, %ymm11
    vaddpd  %ymm10, %ymm11, %ymm11

    # Multiply by 0.125
    vmulpd  %ymm14, %ymm11, %ymm12

    # Add to center
    vaddpd  %ymm1, %ymm12, %ymm13

    # Store result
    vmovupd %ymm13, (%rax,%rcx,8)

    # Next k chunk
    addq    $4, %rcx
    cmpq    %rdx, %rcx
    jle     .L_k_vec_loop

# Scalar cleanup loop (remaining k up to n-2)
    leaq    3(%rdx), %rdx             # scalar_limit = k_limit_vec + 3 = n-2
.L_k_scalar_loop:
    # Load neighbors (scalar)
    vmovsd  -8(%rdi,%rcx,8), %xmm0    # left
    vmovsd    (%rdi,%rcx,8), %xmm1    # center
    vmovsd   8(%rdi,%rcx,8), %xmm2    # right
    vmovsd    (%r8,%rcx,8),  %xmm3    # jm1
    vmovsd    (%r9,%rcx,8),  %xmm4    # jp1
    vmovsd    (%r10,%rcx,8), %xmm5    # im1
    vmovsd    (%r11,%rcx,8), %xmm6    # ip1

    # -2 * center
    vmulsd  %xmm15, %xmm1, %xmm7

    # diff_k
    vaddsd  %xmm7, %xmm0, %xmm8
    vaddsd  %xmm2, %xmm8, %xmm8

    # diff_j
    vaddsd  %xmm7, %xmm3, %xmm9
    vaddsd  %xmm4, %xmm9, %xmm9

    # diff_i
    vaddsd  %xmm7, %xmm5, %xmm10
    vaddsd  %xmm6, %xmm10, %xmm10

    # sum
    vaddsd  %xmm9, %xmm8, %xmm11
    vaddsd  %xmm10, %xmm11, %xmm11

    # *0.125
    vmulsd  %xmm14, %xmm11, %xmm12

    # result = center + sum*0.125
    vaddsd  %xmm1, %xmm12, %xmm13

    # store
    vmovsd  %xmm13, (%rax,%rcx,8)

    incq    %rcx
    cmpq    %rdx, %rcx
    jle     .L_k_scalar_loop

# ------------------------------------------------------------
# Update pointers for next j (FIXED: update all six pointers)
# ------------------------------------------------------------
    addq    %r12, %rdi                # src_center += n_8
    addq    %r12, %r8                 # src_jm1    += n_8
    addq    %r12, %r9                 # src_jp1    += n_8
    addq    %r12, %r10                # src_im1    += n_8  (FIXED)
    addq    %r12, %r11                # src_ip1    += n_8  (FIXED)
    addq    %r12, %rax                # dst_center += n_8

    decq    %rsi
    jnz     .L_j_loop

# ------------------------------------------------------------
# End of j loop: update save slots for next i
# ------------------------------------------------------------
    # Load saved j=1 pointers for current i
    movq    8(%rsp), %rdi
    movq    16(%rsp), %r8
    movq    24(%rsp), %r9
    movq    32(%rsp), %r10
    movq    40(%rsp), %r11
    movq    48(%rsp), %rax

    # Compute new j=1 pointers for i+1
    movq    %rdi, %r10                # new src_im1 = old src_center
    addq    %r13, %rdi                # new src_center
    addq    %r13, %r8                 # new src_jm1
    addq    %r13, %r9                 # new src_jp1
    addq    %r13, %r11                # new src_ip1
    addq    %r13, %rax                # new dst_center

    # Store new pointers to save slots
    movq    %rdi, 8(%rsp)
    movq    %r8,  16(%rsp)
    movq    %r9,  24(%rsp)
    movq    %r10, 32(%rsp)
    movq    %r11, 40(%rsp)
    movq    %rax, 48(%rsp)

    # Next i
    decq    %rbp
    jnz     .L_i_loop

# ------------------------------------------------------------
# Half-step done: swap src and dst for next half-step
# ------------------------------------------------------------
    movq    %r14, %rdx
    movq    %r15, %r14
    movq    %rdx, %r15

    decq    %rbx
    jnz     .L_half_step_loop

# ------------------------------------------------------------
# Epilogue
# ------------------------------------------------------------
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
