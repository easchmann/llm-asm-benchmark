.section .text
.global gesummv
.type gesummv, @function
gesummv:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load pointer arguments from stack (7th and 8th args)
    # After 6 pushes, original RSP = current RSP + 48
    # x at original RSP + 8  -> 56(%rsp)
    # y at original RSP + 16 -> 64(%rsp)
    movq    56(%rsp), %r13          # x
    movq    64(%rsp), %r14          # y

    # Register setup
    movq    %rdi, %r12              # n (loop limit)
    movq    %r9,  %r15              # tmp
    movq    %rcx, %rax              # A_row_ptr (current row of A)
    movq    %r8,  %rdx              # B_row_ptr (current row of B)
    xorq    %rbx, %rbx              # row index i = 0

    # Compute row stride in bytes: n * 8
    movq    %r12, %r11
    salq    $3, %r11                # r11 = n * 8

    # Broadcast alpha and beta to YMM registers for vector use
    vbroadcastsd    %xmm0, %ymm0    # ymm0 = alpha
    vbroadcastsd    %xmm1, %ymm1    # ymm1 = beta

.outer_loop:
    cmpq    %r12, %rbx
    jge     .done                   # if i >= n, exit

    # Zero accumulators for A*x and B*x
    vxorpd  %ymm4, %ymm4, %ymm4     # acc_A = 0
    vxorpd  %ymm5, %ymm5, %ymm5     # acc_B = 0

    # Vectorized inner loop limit (multiple of 4)
    movq    %r12, %r10
    andq    $-4, %r10               # r10 = n & ~3
    xorq    %rbp, %rbp              # column index j = 0

.vector_loop:
    cmpq    %r10, %rbp
    jge     .remainder_loop         # if j >= vector_limit, handle remainder

    # Load 4 elements of x
    vmovupd (%r13,%rbp,8), %ymm6
    # Load 4 elements of A[i], FMA into acc_A
    vmovupd (%rax,%rbp,8), %ymm7
    vfmadd231pd     %ymm6, %ymm7, %ymm4
    # Load 4 elements of B[i], FMA into acc_B
    vmovupd (%rdx,%rbp,8), %ymm7
    vfmadd231pd     %ymm6, %ymm7, %ymm5

    addq    $4, %rbp
    jmp     .vector_loop

.remainder_loop:
    cmpq    %r12, %rbp
    jge     .inner_done             # if j >= n, done with row

    # Scalar remainder: load x[j], FMA into low lane of acc_A/acc_B
    vmovsd  (%r13,%rbp,8), %xmm6
    vfmadd231sd     (%rax,%rbp,8), %xmm6, %xmm4
    vfmadd231sd     (%rdx,%rbp,8), %xmm6, %xmm5

    incq    %rbp
    jmp     .remainder_loop

.inner_done:
    # Horizontal sum of acc_A (ymm4) -> xmm4
    vextractf128    $1, %ymm4, %xmm6
    vaddpd          %xmm6, %xmm4, %xmm4
    vhaddpd         %xmm4, %xmm4, %xmm4
    vmovsd          %xmm4, (%r15)           # tmp[i] = sum_A

    # Horizontal sum of acc_B (ymm5) -> xmm5
    vextractf128    $1, %ymm5, %xmm6
    vaddpd          %xmm6, %xmm5, %xmm5
    vhaddpd         %xmm5, %xmm5, %xmm5

    # y[i] = alpha * tmp[i] + beta * sum_B
    vmulsd          %xmm0, %xmm4, %xmm4     # alpha * tmp[i]
    vmulsd          %xmm1, %xmm5, %xmm5     # beta * sum_B
    vaddsd          %xmm4, %xmm5, %xmm5
    vmovsd          %xmm5, (%r14)           # y[i] = result

    # Advance to next row
    addq    %r11, %rax              # A_row_ptr += n*8
    addq    %r11, %rdx              # B_row_ptr += n*8
    addq    $8, %r15                # tmp_ptr += 8
    addq    $8, %r14                # y_ptr += 8
    incq    %rbx                    # i++
    jmp     .outer_loop

.done:
    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size gesummv, .-gesummv
