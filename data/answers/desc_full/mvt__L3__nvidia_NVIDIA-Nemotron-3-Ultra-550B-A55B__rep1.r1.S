.section .text
.global mvt
.type mvt, @function

mvt:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments (System V AMD64):
    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    movq    %rdi, %rbx        # rbx = n
    movq    %rsi, %rbp        # rbp = x1
    movq    %rdx, %r12        # r12 = x2
    movq    %rcx, %r13        # r13 = y_1
    movq    %r8,  %r14        # r14 = y_2
    movq    %r9,  %r15        # r15 = A

    # Precompute stride = n * 8 (bytes per row)
    movq    %rbx, %r10
    salq    $3, %r10          # r10 = n * 8

    # Vector limit for inner loops (largest multiple of 4 <= n)
    movq    %rbx, %r11
    andq    $-4, %r11         # r11 = n & ~3

    ################################################################
    # Part 1: x1 += A * y_1
    # For each row i: x1[i] += dot(A[i,:], y_1)
    ################################################################
    xorq    %rax, %rax        # i = 0
    movq    %r15, %rdi        # row_ptr = A (current row)

.loop_i_x1:
    cmpq    %rbx, %rax
    jge     .done_x1

    # Clear vector accumulator (ymm0)
    vxorpd  %ymm0, %ymm0, %ymm0

    xorq    %rcx, %rcx        # j = 0
    .p2align 4
.loop_j_x1_vec:
    cmpq    %r11, %rcx
    jge     .loop_j_x1_scalar

    # Load 4 doubles from A[row_ptr + j*8]
    vmovupd (%rdi,%rcx,8), %ymm1
    # Load 4 doubles from y_1[j]
    vmovupd (%r13,%rcx,8), %ymm2
    # Multiply and accumulate
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %rcx
    jmp     .loop_j_x1_vec

.loop_j_x1_scalar:
    cmpq    %rbx, %rcx
    jge     .horizontal_sum_x1

    # Store the 4 partial sums from ymm0 to stack (red zone)
    vmovupd %ymm0, -32(%rsp)

    # Scalar remainder: add each product to the correct lane
    .p2align 4
.scalar_loop_x1:
    cmpq    %rbx, %rcx
    jge     .reload_acc_x1

    movsd   (%rdi,%rcx,8), %xmm1
    mulsd   (%r13,%rcx,8), %xmm1

    # Determine lane: rcx & 3
    movq    %rcx, %r8
    andq    $3, %r8

    # Add to the appropriate lane in the stack array
    movsd   -32(%rsp,%r8,8), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, -32(%rsp,%r8,8)

    incq    %rcx
    jmp     .scalar_loop_x1

.reload_acc_x1:
    # Reload accumulated sums from stack
    vmovupd -32(%rsp), %ymm0

.horizontal_sum_x1:
    # Horizontal sum of ymm0 (4 doubles) -> xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0   # low 64 bits now contain total sum

    # Add to x1[i]
    vmovsd  (%rbp,%rax,8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rbp,%rax,8)

    # Next row
    addq    %r10, %rdi            # row_ptr += n*8
    incq    %rax
    jmp     .loop_i_x1

.done_x1:

    ################################################################
    # Part 2: x2 += A^T * y_2
    # Equivalent to: for each row j of A, x2 += y_2[j] * A[j,:]
    ################################################################
    xorq    %rax, %rax        # j = 0
    movq    %r15, %rdi        # row_ptr = A (current row)

.loop_j_x2:
    cmpq    %rbx, %rax
    jge     .done_x2

    # Broadcast y_2[j] to all lanes of ymm0
    vbroadcastsd (%r14,%rax,8), %ymm0

    xorq    %rcx, %rcx        # i = 0
    .p2align 4
.loop_i_x2_vec:
    cmpq    %r11, %rcx
    jge     .loop_i_x2_scalar

    # Load 4 doubles from A[row_ptr + i*8]
    vmovupd (%rdi,%rcx,8), %ymm1
    # Multiply by broadcast scalar
    vmulpd  %ymm0, %ymm1, %ymm1
    # Load 4 doubles from x2[i]
    vmovupd (%r12,%rcx,8), %ymm2
    # Add and store back
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r12,%rcx,8)

    addq    $4, %rcx
    jmp     .loop_i_x2_vec

.loop_i_x2_scalar:
    cmpq    %rbx, %rcx
    jge     .next_row_x2

    # Scalar remainder
    movsd   (%rdi,%rcx,8), %xmm1
    mulsd   %xmm0, %xmm1        # xmm0 holds broadcast scalar (low lane)
    addsd   (%r12,%rcx,8), %xmm1
    movsd   %xmm1, (%r12,%rcx,8)
    incq    %rcx
    jmp     .loop_i_x2_scalar

.next_row_x2:
    addq    %r10, %rdi            # row_ptr += n*8
    incq    %rax
    jmp     .loop_j_x2

.done_x2:

    # Restore callee-saved registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mvt, .-mvt
