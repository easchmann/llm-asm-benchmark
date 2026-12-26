.section .rodata
.align 8
const_0_125:    .double 0.125
const_minus_0_5: .double -0.5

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

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Compute n_squared = n * n
    movq    %rsi, %r8
    imulq   %rsi, %r8           # r8 = n^2
    # Compute n_bytes = n * 8
    movq    %rsi, %r9
    shlq    $3, %r9             # r9 = n * 8
    # Compute n_squared_bytes = n^2 * 8
    movq    %r8, %r13
    shlq    $3, %r13            # r13 = n^2 * 8
    # Compute n_minus_2 = n - 2
    movq    %rsi, %r14
    subq    $2, %r14            # r14 = n - 2
    # Compute vector loop limit: n_minus_2 - 3
    movq    %r14, %r15
    subq    $3, %r15            # r15 = n - 5 (limit for vectorized k loop)

    # Load constants into YMM registers
    vbroadcastsd  const_0_125(%rip), %ymm8      # ymm8 = 0.125
    vbroadcastsd  const_minus_0_5(%rip), %ymm9  # ymm9 = -0.5

    # Initialize base pointers for i=1
    # base_i_src = src_base + 1 * n_squared_bytes
    leaq    (%rdx, %r13), %rbx    # rbx = rdx + r13
    # base_i_dst = dst_base + 1 * n_squared_bytes
    leaq    (%rcx, %r13), %r12    # r12 = rcx + r13

    # Main time-step loop
    testq   %rdi, %rdi
    jz      end_tsteps
tstep_loop:
    # i loop (1 .. n-2)
    movq    $1, %r10            # r10 = i
i_loop:
    # Initialize base pointers for j=1
    # base_ptr_src = base_i_src + 1 * n_bytes
    leaq    (%rbx, %r9), %rax   # rax = rbx + r9 (temporary)
    movq    %rax, %rbx          # rbx = base_ptr_src for j=1
    # base_ptr_dst = base_i_dst + 1 * n_bytes
    leaq    (%r12, %r9), %rax   # rax = r12 + r9
    movq    %rax, %r12          # r12 = base_ptr_dst for j=1

    # j loop (1 .. n-2)
    movq    $1, %r11            # r11 = j
j_loop:
    # Vectorized k loop (process 4 doubles per iteration)
    movq    $1, %rax            # rax = k
    cmpq    %r15, %rax
    jg      scalar_k_loop       # skip vector loop if n_minus_2 < 4
vector_k_loop:
    # Load km1 (k-1) and kp1 (k+1) using constant displacements
    vmovupd (%rbx, %rax, 8), %ymm0        # center (will be overwritten, load later)
    # Actually we need km1 and kp1 first. Let's load km1 and kp1 into ymm0 and ymm1.
    vmovupd -8(%rbx, %rax, 8), %ymm0      # km1
    vmovupd 8(%rbx, %rax, 8), %ymm1       # kp1
    vaddpd  %ymm1, %ymm0, %ymm0           # ymm0 = km1 + kp1

    # im1 (i-1 plane)
    leaq    (%rbx, %r13, -1), %r8         # r8 = rbx - r13
    vmovupd (%r8, %rax, 8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    # ip1 (i+1 plane)
    leaq    (%rbx, %r13), %r8             # r8 = rbx + r13
    vmovupd (%r8, %rax, 8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    # jm1 (j-1 plane)
    leaq    (%rbx, %r9, -1), %r8          # r8 = rbx - r9
    vmovupd (%r8, %rax, 8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    # jp1 (j+1 plane)
    leaq    (%rbx, %r9), %r8              # r8 = rbx + r9
    vmovupd (%r8, %rax, 8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0           # ymm0 = sum of six neighbors

    # Multiply by 0.125
    vmulpd  %ymm8, %ymm0, %ymm0           # ymm0 = 0.125 * sum_neighbors

    # Load center and multiply by -0.5
    vmovupd (%rbx, %rax, 8), %ymm1        # center
    vmulpd  %ymm9, %ymm1, %ymm1           # ymm1 = -0.5 * center

    # B = 0.125*sum_neighbors - 0.5*center
    vaddpd  %ymm1, %ymm0, %ymm0

    # Store to destination
    vmovupd %ymm0, (%r12, %rax, 8)

    # Increment k by 4
    addq    $4, %rax
    cmpq    %r15, %rax
    jle     vector_k_loop

scalar_k_loop:
    # Scalar loop for remaining k (rax already holds next k)
    cmpq    %r14, %rax
    jg      end_k_loop

scalar_loop_body:
    # Load center
    movsd   (%rbx, %rax, 8), %xmm0
    # Load km1
    movsd   -8(%rbx, %rax, 8), %xmm1
    # Load kp1
    movsd   8(%rbx, %rax, 8), %xmm2
    addsd   %xmm2, %xmm1                  # xmm1 = km1 + kp1

    # im1
    leaq    (%rbx, %r13, -1), %r8
    movsd   (%r8, %rax, 8), %xmm2
    addsd   %xmm2, %xmm1

    # ip1
    leaq    (%rbx, %r13), %r8
    movsd   (%r8, %rax, 8), %xmm2
    addsd   %xmm2, %xmm1

    # jm1
    leaq    (%rbx, %r9, -1), %r8
    movsd   (%r8, %rax, 8), %xmm2
    addsd   %xmm2, %xmm1

    # jp1
    leaq    (%rbx, %r9), %r8
    movsd   (%r8, %rax, 8), %xmm2
    addsd   %xmm2, %xmm1                  # xmm1 = sum of six neighbors

    mulsd   %xmm8, %xmm1                  # *0.125
    mulsd   %xmm9, %xmm0                  # *-0.5
    addsd   %xmm0, %xmm1                  # result

    movsd   %xmm1, (%r12, %rax, 8)        # store

    incq    %rax
    cmpq    %r14, %rax
    jle     scalar_loop_body

end_k_loop:
    # Advance j pointers
    addq    %r9, %rbx
    addq    %r9, %r12
    incq    %r11
    cmpq    %r14, %r11
    jle     j_loop

    # Advance i pointers
    addq    %r13, %rbx
    addq    %r13, %r12
    incq    %r10
    cmpq    %r14, %r10
    jle     i_loop

    # Swap src and dst for next time step
    movq    %rdx, %rax
    movq    %rcx, %rdx
    movq    %rax, %rcx

    # Decrement tsteps and loop
    decq    %rdi
    jnz     tstep_loop

end_tsteps:
    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size heat3d, .-heat3d
