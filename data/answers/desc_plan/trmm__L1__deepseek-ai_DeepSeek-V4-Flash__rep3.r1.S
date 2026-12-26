    .text
    .globl trmm
    .type trmm, @function

trmm:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    # Registers:
    # %rdi = m
    # %rsi = n
    # %xmm0 = alpha (scalar)
    # %rdx = A
    # %rcx = B

    # Broadcast alpha to ymm3 for vector use
    vbroadcastsd %xmm0, %ymm3

    # Outer loop over i (0 to m-1)
    xorl    %ebx, %ebx          # i = 0
.outer_loop:
    cmpq    %rdi, %rbx          # if i >= m, done
    jge     .done

    # Compute B_row_ptr = B + i*n*8
    movq    %rsi, %rax
    imulq   %rbx, %rax          # i*n
    shlq    $3, %rax            # i*n*8
    addq    %rcx, %rax          # B + i*n*8
    movq    %rax, %r14          # B_row

    # Compute A_col_ptr = A + i*8
    movq    %rbx, %r15
    shlq    $3, %r15
    addq    %rdx, %r15          # A_col_base = A + i*8

    # Middle loop over j in steps of 4
    xorl    %r12d, %r12d        # j = 0
    movq    %rsi, %r10
    andq    $-4, %r10           # r10 = n - (n%4)
.vector_middle:
    cmpq    %r10, %r12
    jge     .remainder_start

    # Initialize accumulator ymm2 = 0
    vxorpd  %ymm2, %ymm2, %ymm2

    # Inner loop over k from i+1 to m-1
    leaq    1(%rbx), %r13       # k = i+1

    # Prepare B_k_ptr = B + (i+1)*n*8 + j*8
    movq    %r13, %rax
    imulq   %rsi, %rax          # k*n
    shlq    $3, %rax            # k*n*8
    movq    %r12, %r11
    shlq    $3, %r11            # j*8
    addq    %rcx, %rax
    addq    %r11, %rax
    movq    %rax, %rbp          # B_k_ptr

    # Save current A_col_ptr for this inner loop (will restore for each j)
    movq    %r15, %r9

.inner_loop:
    cmpq    %rdi, %r13
    jge     .inner_done

    # Load A[k][i] scalar and broadcast
    movsd   (%r15), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # Load 4 consecutive B[k][j..j+3]
    vmovupd (%rbp), %ymm1

    # Accumulate: ymm2 += ymm0 * ymm1
    vfmadd231pd %ymm0, %ymm1, %ymm2

    # Advance A_col_ptr by m*8
    movq    %rdi, %rax
    shlq    $3, %rax
    addq    %rax, %r15

    # Advance B_k_ptr by n*8
    movq    %rsi, %rax
    shlq    $3, %rax
    addq    %rax, %rbp

    # Increment k
    incq    %r13
    jmp     .inner_loop

.inner_done:
    # Restore A_col_ptr for this outer iteration
    movq    %r9, %r15

    # Load B[i][j..j+3] from B_row + j*8
    movq    %r12, %rax
    shlq    $3, %rax
    addq    %r14, %rax
    movq    %rax, %rbp
    vmovupd (%rbp), %ymm1

    # result = (B[i][j..j+3] + acc) * alpha
    vaddpd  %ymm1, %ymm2, %ymm1
    vmulpd  %ymm3, %ymm1, %ymm1

    # Store back
    vmovupd %ymm1, (%rbp)

    # Increment j by 4
    addq    $4, %r12
    jmp     .vector_middle

.remainder_start:
    # Scalar remainder columns
.remainder_loop:
    cmpq    %rsi, %r12
    jge     .outer_next

    # Recompute A_col_ptr for this j iteration (use original)
    movq    %rbx, %r15
    shlq    $3, %r15
    addq    %rdx, %r15

    # Initialize sum = 0
    vxorpd  %xmm1, %xmm1, %xmm1

    # Inner loop for scalar
    leaq    1(%rbx), %r13       # k = i+1
    # Prepare B_k_ptr = B + k*n*8 + j*8
    movq    %r13, %rax
    imulq   %rsi, %rax          # k*n
    shlq    $3, %rax            # k*n*8
    movq    %r12, %r11
    shlq    $3, %r11            # j*8
    addq    %rcx, %rax
    addq    %r11, %rax
    movq    %rax, %rbp          # B_k_ptr

.scalar_inner:
    cmpq    %rdi, %r13
    jge     .scalar_inner_done

    # Load A[k][i] and B[k][j]
    movsd   (%r15), %xmm0
    movsd   (%rbp), %xmm2
    mulsd   %xmm2, %xmm0
    addsd   %xmm0, %xmm1

    # Advance pointers
    movq    %rdi, %rax
    shlq    $3, %rax
    addq    %rax, %r15
    movq    %rsi, %rax
    shlq    $3, %rax
    addq    %rax, %rbp

    incq    %r13
    jmp     .scalar_inner

.scalar_inner_done:
    # B[i][j] = alpha * (B[i][j] + sum)
    movq    %r12, %rax
    shlq    $3, %rax
    addq    %r14, %rax
    movq    %rax, %rbp
    movsd   (%rbp), %xmm2
    addsd   %xmm1, %xmm2
    mulsd   %xmm3, %xmm2      # Use alpha broadcast's first element
    movsd   %xmm2, (%rbp)

    incq    %r12
    jmp     .remainder_loop

.outer_next:
    incq    %rbx
    jmp     .outer_loop

.done:
    # Restore callee-saved registers and return
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
