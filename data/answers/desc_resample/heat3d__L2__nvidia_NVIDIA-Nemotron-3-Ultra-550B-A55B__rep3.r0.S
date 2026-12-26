.section .text
.globl heat3d
.type heat3d, @function
# void heat3d(long tsteps, long n, double *A, double *B)
# Performs 2*tsteps half-steps of a 3D heat equation stencil.
# Each half-step: dst = 0.25*src + 0.125*(left+right+up+down+front+back)
# Arrays A and B are n x n x n with last index fastest.
# Interior indices 1..n-2 updated; boundaries read but never written.
heat3d:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments: rdi = tsteps, rsi = n, rdx = A, rcx = B
    movq %rdi, %rbx           # rbx = tsteps
    addq %rbx, %rbx           # rbx = 2 * tsteps (total half-steps)
    movq %rsi, %r12           # r12 = n
    movq %rdx, %r11           # r11 = src = A
    movq %rcx, %r10           # r10 = dst = B

    # Compute n8 = n * 8 (byte stride for j)
    movq %r12, %r13
    salq $3, %r13             # r13 = n8

    # Compute n_sq = n * n
    movq %r12, %rax
    imulq %r12, %rax          # rax = n*n
    # Compute n_sq8 = n_sq * 8 (byte stride for i)
    movq %rax, %r14
    salq $3, %r14             # r14 = n_sq8

    # Compute vec_iters = (n-2) / 4, remainder = (n-2) % 4
    movq %r12, %rax
    subq $2, %rax             # n-2
    movq %rax, %rcx
    shrq $2, %rcx             # vec_iters
    movq %rcx, %r9            # r9 = vec_iters
    andq $3, %rax             # remainder
    movq %rax, %r8            # r8 = remainder

    # Load constants 0.125 and 0.25 into vector registers
    vbroadcastsd .LC0(%rip), %ymm15   # 0.125
    vbroadcastsd .LC1(%rip), %ymm14   # 0.25

    # Main loop over half-steps (2 * tsteps)
.L_half_step_loop:
    # Loop i = 1 .. n-2
    movq $1, %rbp
.L_i_loop:
    # Loop j = 1 .. n-2
    movq $1, %r15
.L_j_loop:
    # Compute base offset = i * n_sq8 + j * n8
    movq %rbp, %rax
    imulq %r14, %rax          # i * n_sq8
    movq %r15, %rdx
    imulq %r13, %rdx          # j * n8
    addq %rdx, %rax           # total offset
    leaq (%r11, %rax), %rsi   # src_base
    leaq (%r10, %rax), %rdi   # dst_base

    # Initialize pointers for first interior k (k=1)
    leaq 8(%rsi), %rax        # center_ptr = src_base + 8
    leaq 8(%rdi), %rdi        # dst_ptr = dst_base + 8

    # Vectorized k loop (process 4 doubles per iteration)
    movq %r9, %rcx            # vec_iters
    testq %rcx, %rcx
    jz .L_scalar_loop

.L_vec_loop:
    vmovupd (%rax), %ymm0           # center [k, k+1, k+2, k+3]
    vmovupd -8(%rax), %ymm1         # left   [k-1, k, k+1, k+2]
    vmovupd 8(%rax), %ymm2          # right  [k+1, k+2, k+3, k+4]

    # up (j-1)
    movq %rax, %rdx
    subq %r13, %rdx
    vmovupd (%rdx), %ymm3

    # down (j+1)
    movq %rax, %rdx
    addq %r13, %rdx
    vmovupd (%rdx), %ymm4

    # front (i-1)
    movq %rax, %rdx
    subq %r14, %rdx
    vmovupd (%rdx), %ymm5

    # back (i+1)
    movq %rax, %rdx
    addq %r14, %rdx
    vmovupd (%rdx), %ymm6

    # Sum six neighbors
    vaddpd %ymm1, %ymm2, %ymm1      # left + right
    vaddpd %ymm3, %ymm4, %ymm3      # up + down
    vaddpd %ymm5, %ymm6, %ymm5      # front + back
    vaddpd %ymm1, %ymm3, %ymm1      # + up+down
    vaddpd %ymm1, %ymm5, %ymm1      # + front+back

    vmulpd %ymm15, %ymm1, %ymm1     # * 0.125
    vmulpd %ymm14, %ymm0, %ymm0     # center * 0.25
    vaddpd %ymm1, %ymm0, %ymm0      # result

    vmovupd %ymm0, (%rdi)           # store

    addq $32, %rax                  # advance center_ptr by 4 doubles
    addq $32, %rdi                  # advance dst_ptr
    decq %rcx
    jnz .L_vec_loop

.L_scalar_loop:
    movq %r8, %rcx                  # remainder
    testq %rcx, %rcx
    jz .L_end_k

.L_scalar_loop_body:
    vmovsd (%rax), %xmm0            # center
    vmovsd -8(%rax), %xmm1          # left
    vmovsd 8(%rax), %xmm2           # right

    # up
    movq %rax, %rdx
    subq %r13, %rdx
    vmovsd (%rdx), %xmm3

    # down
    movq %rax, %rdx
    addq %r13, %rdx
    vmovsd (%rdx), %xmm4

    # front
    movq %rax, %rdx
    subq %r14, %rdx
    vmovsd (%rdx), %xmm5

    # back
    movq %rax, %rdx
    addq %r14, %rdx
    vmovsd (%rdx), %xmm6

    # Sum six neighbors
    vaddsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm3, %xmm4, %xmm3
    vaddsd %xmm5, %xmm6, %xmm5
    vaddsd %xmm1, %xmm3, %xmm1
    vaddsd %xmm1, %xmm5, %xmm1

    vmulsd %xmm15, %xmm1, %xmm1     # * 0.125
    vmulsd %xmm14, %xmm0, %xmm0     # center * 0.25
    vaddsd %xmm1, %xmm0, %xmm0      # result

    vmovsd %xmm0, (%rdi)            # store

    addq $8, %rax
    addq $8, %rdi
    decq %rcx
    jnz .L_scalar_loop_body

.L_end_k:
    # Next j
    incq %r15
    leaq -2(%r12), %rax             # n-2
    cmpq %rax, %r15
    jle .L_j_loop

    # Next i
    incq %rbp
    leaq -2(%r12), %rax
    cmpq %rax, %rbp
    jle .L_i_loop

    # Swap src and dst for next half-step
    movq %r11, %rax
    movq %r10, %r11
    movq %rax, %r10

    # Next half-step
    decq %rbx
    jnz .L_half_step_loop

    # Restore callee-saved registers and return
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.section .rodata
.LC0:
    .double 0.125
.LC1:
    .double 0.25
