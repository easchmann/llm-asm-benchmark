.section .text
.globl trmm
.type trmm, @function
trmm:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    # rdi = m (elements)
    # rsi = n (elements)
    # xmm0 = alpha
    # rdx = A (const double*)
    # rcx = B (double*)

    # Broadcast alpha to ymm0
    vbroadcastsd    %xmm0, %ymm0

    # Compute byte strides
    movq    %rdi, %r8
    shlq    $3, %r8              # r8 = stride_A = m * 8
    movq    %rsi, %r9
    shlq    $3, %r9              # r9 = stride_B = n * 8

    # n_vec = n & -4 (elements)
    movq    %rsi, %r10
    andq    $-4, %r10            # r10 = n_vec

    # Outer loop: i from m-1 down to 0
    movq    %rdi, %rbx
    decq    %rbx                 # rbx = m-1
    jmp     .L_outer_check

.L_outer_loop:
    # i in rbx (elements)
    # B_i = B + i * stride_B
    movq    %rbx, %r15
    imulq   %r9, %r15            # r15 = i * stride_B
    addq    %rcx, %r15           # r15 = B_i (byte pointer)

    # A_ki_start = A + (i+1)*stride_A + i*8
    leaq    1(%rbx), %r13
    imulq   %r8, %r13            # r13 = (i+1)*stride_A
    addq    %rdx, %r13           # r13 = A + (i+1)*stride_A
    leaq    (%r13,%rbx,8), %r13  # r13 = &A[i+1][i]

    # Vector loop over j (chunks of 4)
    xorq    %r12, %r12           # r12 = j = 0
    jmp     .L_vec_check

.L_vec_loop:
    # Load B[i][j:j+4] into ymm1
    vmovupd (%r15,%r12,8), %ymm1

    # Number of k iterations = m - i - 1
    movq    %rdi, %r11
    subq    %rbx, %r11
    decq    %r11                 # r11 = m - i - 1
    jz      .L_k_done_vec

    # Set up pointers for k loop
    movq    %r13, %r14           # r14 = A_ki_ptr (running)
    leaq    (%r15,%r12,8), %rax  # rax = B_i + j*8
    addq    %r9, %rax            # rax = B_{i+1} + j*8

.L_k_loop_vec:
    vbroadcastsd (%r14), %ymm2
    vmovupd      (%rax), %ymm3
    vmulpd       %ymm3, %ymm2, %ymm2
    vaddpd       %ymm2, %ymm1, %ymm1
    addq         %r8, %r14
    addq         %r9, %rax
    decq         %r11
    jnz          .L_k_loop_vec

.L_k_done_vec:
    # Multiply by alpha
    vmulpd   %ymm0, %ymm1, %ymm1

    # Store result
    vmovupd  %ymm1, (%r15,%r12,8)

    # Next j chunk
    addq     $4, %r12

.L_vec_check:
    cmpq     %r10, %r12
    jb       .L_vec_loop

    # Scalar remainder loop (j from n_vec to n-1)
    movq     %rsi, %r11
    subq     %r10, %r11         # r11 = n - n_vec
    jz       .L_outer_next

.L_scalar_loop:
    # Load B[i][j]
    movsd    (%r15,%r12,8), %xmm1

    # k loop scalar
    movq     %rdi, %r10
    subq     %rbx, %r10
    decq     %r10               # r10 = m - i - 1
    jz       .L_scalar_k_done

    # A_ki_ptr = A_ki_start
    movq     %r13, %r14
    # B_kj_ptr = B_i + stride_B + j*8
    leaq     (%r15,%r12,8), %rax
    addq     %r9, %rax

.L_scalar_k_loop:
    movsd    (%r14), %xmm2
    movsd    (%rax), %xmm3
    mulsd    %xmm3, %xmm2
    addsd    %xmm2, %xmm1
    addq     %r8, %r14
    addq     %r9, %rax
    decq     %r10
    jnz      .L_scalar_k_loop

.L_scalar_k_done:
    mulsd    %xmm0, %xmm1
    movsd    %xmm1, (%r15,%r12,8)

    incq     %r12
    decq     %r11
    jnz      .L_scalar_loop

.L_outer_next:
    decq     %rbx

.L_outer_check:
    jns      .L_outer_loop

    # Restore registers and return
    popq     %r15
    popq     %r14
    popq     %r13
    popq     %r12
    popq     %rbp
    popq     %rbx
    ret

.size trmm, .-trmm
