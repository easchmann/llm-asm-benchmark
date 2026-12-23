.section .rodata
.align 32
c0_25:   .double 0.25
c0_125:  .double 0.125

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

    # Load arguments
    movq    %rdi, %r10          # tsteps
    movq    %rsi, %r11          # n
    movq    %rdx, %r13          # A (src_array)
    movq    %rcx, %r14          # B (dst_array)

    # Compute strides
    movq    %r11, %rbx
    imulq   $8, %rbx            # stride_j = n * 8
    movq    %rbx, %r15
    imulq   %r11, %r15          # stride_i = n * n * 8

    # Compute n-1
    movq    %r11, %r12
    decq    %r12                # n-1

    # Compute vec_count = (n-2)/4, remainder = (n-2)%4
    movq    %r11, %rax
    subq    $2, %rax            # n-2
    movq    %rax, %rdx
    shrq    $2, %rdx            # vec_count
    andq    $3, %rax            # remainder
    movq    %rdx, %r9           # vec_count
    movq    %rax, %r8           # remainder

    # Load constants
    vmovddup c0_25(%rip), %ymm0     # 0.25
    vmovddup c0_125(%rip), %ymm1    # 0.125

    # Outer loop over tsteps
.tsteps_loop:
    testq   %r10, %r10
    jz      .end_tsteps

    movq    $2, %rdi            # phase counter (2 phases per tstep)

.phase_loop:
    pushq   %rdi                # save phase counter, free %rdi for inner loops

    # i loop (1 to n-2)
    movq    $1, %rbp            # i = 1
    movq    %r15, %rax          # i_stride = stride_i (since i=1)

.i_loop:
    cmpq    %r12, %rbp          # i < n-1?
    jge     .i_loop_end

    # j loop (1 to n-2)
    movq    $1, %rsi            # j = 1
    movq    %rbx, %rdx          # j_stride = stride_j (since j=1)

.j_loop:
    cmpq    %r12, %rsi          # j < n-1?
    jge     .j_loop_end

    # Vectorized k loop
    xorq    %rcx, %rcx          # k_vec_index = 0
    testq   %r9, %r9
    jz      .vector_loop_end

.vector_loop:
    # Compute base_src_vec = src + i_stride + j_stride + 8 + k_vec_index*32
    leaq    (%r13, %rax), %rdi
    addq    %rdx, %rdi
    addq    $8, %rdi
    leaq    (%rdi, %rcx, 32), %rdi

    # Load center and neighbors
    vmovupd (%rdi), %ymm2               # center
    vmovupd 8(%rdi), %ymm3              # k+1
    vmovupd -8(%rdi), %ymm4             # k-1
    vmovupd (%rdi, %r15), %ymm5         # i+1
    vmovupd (%rdi, %r15, -1), %ymm6     # i-1 (using negative displacement)
    vmovupd (%rdi, %rbx), %ymm7         # j+1
    vmovupd (%rdi, %rbx, -1), %ymm8     # j-1

    # Sum neighbors
    vaddpd  %ymm6, %ymm5, %ymm9         # i+1 + i-1
    vaddpd  %ymm8, %ymm7, %ymm10        # j+1 + j-1
    vaddpd  %ymm4, %ymm3, %ymm11        # k+1 + k-1
    vaddpd  %ymm10, %ymm9, %ymm9        # sum i and j
    vaddpd  %ymm11, %ymm9, %ymm9        # sum all six

    # Multiply neighbors by 0.125
    vmulpd  %ymm1, %ymm9, %ymm9

    # Multiply center by 0.25
    vmulpd  %ymm0, %ymm2, %ymm2

    # Add
    vaddpd  %ymm9, %ymm2, %ymm2

    # Store to dst
    leaq    (%r14, %rax), %rdi
    addq    %rdx, %rdi
    addq    $8, %rdi
    leaq    (%rdi, %rcx, 32), %rdi
    vmovupd %ymm2, (%rdi)

    # Next vector
    incq    %rcx
    cmpq    %r9, %rcx
    jl      .vector_loop

.vector_loop_end:
    # Scalar remainder loop
    testq   %r8, %r8
    jz      .remainder_done

    # Compute base pointers for first scalar element
    leaq    (%r13, %rax), %rdi
    addq    %rdx, %rdi
    addq    $8, %rdi
    leaq    (%r14, %rax), %r9
    addq    %rdx, %r9
    addq    $8, %r9

    # Add vec_count*32 offset
    movq    %r9, %rcx           # temporarily use %rcx for vec_count
    shlq    $5, %rcx            # vec_count * 32
    addq    %rcx, %rdi
    addq    %rcx, %r9

    movq    %r8, %rcx           # remainder counter
.scalar_loop:
    # Load scalar values
    vmovsd  (%rdi), %xmm2               # center
    vmovsd  8(%rdi), %xmm3              # k+1
    vmovsd  -8(%rdi), %xmm4             # k-1
    vmovsd  (%rdi, %r15), %xmm5         # i+1
    vmovsd  (%rdi, %r15, -1), %xmm6     # i-1
    vmovsd  (%rdi, %rbx), %xmm7         # j+1
    vmovsd  (%rdi, %rbx, -1), %xmm8     # j-1

    # Compute
    vaddsd  %xmm6, %xmm5, %xmm9
    vaddsd  %xmm8, %xmm7, %xmm10
    vaddsd  %xmm4, %xmm3, %xmm11
    vaddsd  %xmm10, %xmm9, %xmm9
    vaddsd  %xmm11, %xmm9, %xmm9
    vmulsd  %xmm1, %xmm9, %xmm9         # *0.125
    vmulsd  %xmm0, %xmm2, %xmm2         # *0.25
    vaddsd  %xmm9, %xmm2, %xmm2

    # Store
    vmovsd  %xmm2, (%r9)

    # Next element
    addq    $8, %rdi
    addq    $8, %r9
    decq    %rcx
    jnz     .scalar_loop

.remainder_done:
    # Next j
    incq    %rsi
    addq    %rbx, %rdx          # j_stride += stride_j
    jmp     .j_loop

.j_loop_end:
    # Next i
    incq    %rbp
    addq    %r15, %rax          # i_stride += stride_i
    jmp     .i_loop

.i_loop_end:
    # Swap src and dst for next phase
    xchgq   %r13, %r14

    popq    %rdi                # restore phase counter
    decq    %rdi
    jnz     .phase_loop

    decq    %r10
    jnz     .tsteps_loop

.end_tsteps:
    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size heat3d, .-heat3d
