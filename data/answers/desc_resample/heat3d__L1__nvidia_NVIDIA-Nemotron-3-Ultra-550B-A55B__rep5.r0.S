.section .rodata
.align 16
const_0_125:
    .double 0.125
const_0_25:
    .double 0.25

.section .text
.globl heat3d
.type heat3d, @function
heat3d:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp            # space for vec_count (8) and remainder (8)

    # Arguments: rdi = tsteps, rsi = n, rdx = A, rcx = B
    movq    %rsi, %rbx           # rbx = n
    movq    %rdx, %r13           # r13 = src base (A)
    movq    %rcx, %r14           # r14 = dst base (B)
    movq    %rdi, %r15           # r15 = tsteps
    salq    $1, %r15             # r15 = 2 * tsteps (number of half-steps)

    # Compute n2 = n*n
    movq    %rbx, %rax
    imulq   %rbx, %rax           # rax = n2
    movq    %rax, %r12           # r12 = n2 (temporary)

    # Compute n_bytes = n*8, n2_bytes = n2*8
    leaq    (%rbx,%rbx,3), %r8   # r8 = n*8
    leaq    (%r12,%r12,3), %r9   # r9 = n2*8

    # Compute vec_count = (n-2)/4, remainder = (n-2)%4
    movq    %rbx, %rax
    subq    $2, %rax             # rax = n-2
    movq    %rax, %rbx           # rbx = n-2 (loop limit for i and j)
    movq    %rax, %rcx
    shrq    $2, %rcx             # rcx = vec_count
    andq    $3, %rax             # rax = remainder
    movq    %rcx, (%rsp)         # store vec_count
    movq    %rax, 8(%rsp)        # store remainder

    # Prepare negative strides for addressing modes
    movq    %r8, %rbp
    negq    %rbp                 # rbp = -n_bytes
    movq    %r9, %r12
    negq    %r12                 # r12 = -n2_bytes

    # Broadcast constants 0.125 and 0.25 to ymm0, ymm1
    vmovsd  const_0_125(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0    # ymm0 = 0.125
    vmovsd  const_0_25(%rip), %xmm1
    vbroadcastsd %xmm1, %ymm1    # ymm1 = 0.25

.pass_loop:
    # i loop (1 .. n-2)
    movq    $1, %r10             # r10 = i
.i_loop:
    cmpq    %rbx, %r10
    jg      .i_loop_end

    # src_base_i = r13 + i * n2_bytes
    movq    %r10, %rax
    imulq   %r9, %rax
    addq    %r13, %rax           # rax = src_base_i
    # dst_base_i = r14 + i * n2_bytes
    movq    %r10, %rdi
    imulq   %r9, %rdi
    addq    %r14, %rdi           # rdi = dst_base_i

    # j loop (1 .. n-2)
    movq    $1, %r11             # r11 = j
.j_loop:
    cmpq    %rbx, %r11
    jg      .j_loop_end

    # src_base_ij = src_base_i + j * n_bytes
    movq    %r11, %rsi
    imulq   %r8, %rsi
    addq    %rax, %rsi           # rsi = src_base_ij
    # dst_base_ij = dst_base_i + j * n_bytes
    movq    %r11, %rdx
    imulq   %r8, %rdx
    addq    %rdi, %rdx           # rdx = dst_base_ij

    # Advance to first interior k (k=1)
    addq    $8, %rsi             # rsi = src_ptr (center)
    addq    $8, %rdx             # rdx = dst_ptr

    # Vectorized k loop
    movq    (%rsp), %rcx         # rcx = vec_count
    testq   %rcx, %rcx
    jz      .scalar_loop

.vector_loop:
    # Load center and six neighbors, compute sum
    vmovupd (%rsi), %ymm3                # center -> ymm3
    vmovupd %ymm3, %ymm2                 # ymm2 = center (accumulator)
    vaddpd  -8(%rsi), %ymm2, %ymm2       # + km1
    vaddpd  8(%rsi), %ymm2, %ymm2        # + kp1
    vaddpd  (%rsi,%rbp,1), %ymm2, %ymm2  # + jm1 (rsi - n_bytes)
    vaddpd  (%rsi,%r8,1), %ymm2, %ymm2   # + jp1 (rsi + n_bytes)
    vaddpd  (%rsi,%r12,1), %ymm2, %ymm2  # + im1 (rsi - n2_bytes)
    vaddpd  (%rsi,%r9,1), %ymm2, %ymm2   # + ip1 (rsi + n2_bytes)

    # sum * 0.125
    vmulpd  %ymm0, %ymm2, %ymm2
    # center * 0.25
    vmulpd  %ymm1, %ymm3, %ymm3
    # result = sum*0.125 + center*0.25
    vaddpd  %ymm3, %ymm2, %ymm2
    # Store result
    vmovupd %ymm2, (%rdx)

    # Next vector (4 doubles = 32 bytes)
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jnz     .vector_loop

.scalar_loop:
    movq    8(%rsp), %rcx        # rcx = remainder
    testq   %rcx, %rcx
    jz      .j_loop_next

.scalar_iter:
    # Scalar version for 1-3 remaining elements
    vmovsd  (%rsi), %xmm3                # center
    vmovsd  %xmm3, %xmm2                 # xmm2 = center (accumulator)
    vaddsd  -8(%rsi), %xmm2, %xmm2       # + km1
    vaddsd  8(%rsi), %xmm2, %xmm2        # + kp1
    vaddsd  (%rsi,%rbp,1), %xmm2, %xmm2  # + jm1
    vaddsd  (%rsi,%r8,1), %xmm2, %xmm2   # + jp1
    vaddsd  (%rsi,%r12,1), %xmm2, %xmm2  # + im1
    vaddsd  (%rsi,%r9,1), %xmm2, %xmm2   # + ip1

    vmulsd  %xmm0, %xmm2, %xmm2          # sum * 0.125
    vmulsd  %xmm1, %xmm3, %xmm3          # center * 0.25
    vaddsd  %xmm3, %xmm2, %xmm2          # result
    vmovsd  %xmm2, (%rdx)                # store

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .scalar_iter

.j_loop_next:
    incq    %r11
    jmp     .j_loop

.j_loop_end:
    incq    %r10
    jmp     .i_loop

.i_loop_end:
    # Swap src and dst for next half-step
    xchgq   %r13, %r14
    decq    %r15
    jnz     .pass_loop

    # Restore stack and callee-saved registers
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size heat3d, .-heat3d
