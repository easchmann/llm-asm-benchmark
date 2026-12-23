.section .text
.globl trmm
.type trmm, @function
trmm:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save parameters
    movq    %rdi, %r12          # r12 = m
    movq    %rsi, %r13          # r13 = n
    movq    %rdx, %r14          # r14 = A
    movq    %rcx, %r15          # r15 = B
    # xmm0 = alpha (already in xmm0)
    vbroadcastsd %xmm0, %ymm0   # ymm0 = [alpha, alpha, alpha, alpha]

    # Compute m*8 and n*8 (row strides in bytes)
    movq    %r12, %rbx
    salq    $3, %rbx            # rbx = m8 = m*8
    movq    %r13, %rbp
    salq    $3, %rbp            # rbp = n8 = n*8

    # Compute base address of last row of B: B + (m-1)*n*8
    movq    %r12, %rax
    decq    %rax                # m-1
    imulq   %rbp, %rax          # (m-1)*n8
    addq    %r15, %rax          # + B
    movq    %rax, %r9           # r9 = base_B_last_row

    # Vector loop limit: (n-4)*8 (byte offset)
    movq    %r13, %rax
    subq    $4, %rax            # n-4
    salq    $3, %rax            # (n-4)*8
    movq    %rax, %r10          # r10 = vector loop limit

    # Column byte offset (j*8), starts at 0
    xorq    %r8, %r8

.col_loop_vec:
    cmpq    %r10, %r8
    jg      .col_cleanup        # if r8 > limit, exit vector loop

    # pB = base_B_last_row + column byte offset
    leaq    (%r9, %r8), %r11    # r11 = pB (points to row m-1, current columns)

    # i loop: i from m-1 down to 0
    movq    %r12, %rsi
    decq    %rsi                # rsi = i = m-1

.i_loop_vec:
    # Load B[i][j..j+3] (4 doubles) into ymm1
    vmovupd (%r11), %ymm1

    # Prepare k loop: k from i+1 to m-1
    # pA_start = A + (i+1)*m8 + i*8
    movq    %rbx, %rax          # m8
    addq    $8, %rax            # m8+8
    imulq   %rsi, %rax          # i*(m8+8)
    addq    %rbx, %rax          # + m8
    addq    %r14, %rax          # + A
    movq    %rax, %rdi          # rdi = pA_start

    # pBk_start = B + (i+1)*n8 + column_byte_offset
    movq    %rsi, %rax
    incq    %rax                # i+1
    imulq   %rbp, %rax          # (i+1)*n8
    addq    %r8, %rax           # + column byte offset
    addq    %r15, %rax          # + B
    movq    %rax, %rdx          # rdx = pBk_start

    # k loop count = m - i - 1
    movq    %r12, %rcx
    subq    %rsi, %rcx
    decq    %rcx
    testq   %rcx, %rcx
    jle     .k_loop_end_vec

.k_loop_vec:
    # Load A[k][i] (scalar) and broadcast to ymm2
    vmovsd  (%rdi), %xmm2
    vbroadcastsd %xmm2, %ymm2
    # Load B[k][j..j+3] (4 doubles) into ymm3
    vmovupd (%rdx), %ymm3
    # Multiply and accumulate: ymm1 += ymm2 * ymm3
    vmulpd  %ymm2, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    # Increment pointers for next k
    addq    %rbx, %rdi          # pA += m8
    addq    %rbp, %rdx          # pBk += n8
    decq    %rcx
    jne     .k_loop_vec

.k_loop_end_vec:
    # Multiply by alpha
    vmulpd  %ymm0, %ymm1, %ymm1
    # Store result to B[i][j..j+3]
    vmovupd %ymm1, (%r11)

    # Move to previous row (i-1)
    subq    %rbp, %r11          # pB -= n8
    decq    %rsi
    jns     .i_loop_vec         # while i >= 0

    # Next column chunk (4 columns = 32 bytes)
    addq    $32, %r8
    jmp     .col_loop_vec

.col_cleanup:
    # Scalar cleanup for remaining columns (r8 from current to n*8-1 step 8)
    cmpq    %rbp, %r8           # compare with n*8
    jge     .done

.col_loop_scalar:
    # pB = base_B_last_row + column byte offset
    leaq    (%r9, %r8), %r11    # r11 = pB

    # i loop: i from m-1 down to 0
    movq    %r12, %rsi
    decq    %rsi                # rsi = i = m-1

.i_loop_scalar:
    vmovsd  (%r11), %xmm1       # sum = B[i][j]

    # pA_start = A + (i+1)*m8 + i*8
    movq    %rbx, %rax
    addq    $8, %rax
    imulq   %rsi, %rax
    addq    %rbx, %rax
    addq    %r14, %rax
    movq    %rax, %rdi          # rdi = pA_start

    # pBk_start = B + (i+1)*n8 + column_byte_offset
    movq    %rsi, %rax
    incq    %rax
    imulq   %rbp, %rax
    addq    %r8, %rax
    addq    %r15, %rax
    movq    %rax, %rdx          # rdx = pBk_start

    # k loop count = m - i - 1
    movq    %r12, %rcx
    subq    %rsi, %rcx
    decq    %rcx
    testq   %rcx, %rcx
    jle     .k_loop_end_scalar

.k_loop_scalar:
    vmovsd  (%rdi), %xmm2       # A[k][i]
    vmovsd  (%rdx), %xmm3       # B[k][j]
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

    addq    %rbx, %rdi          # pA += m8
    addq    %rbp, %rdx          # pBk += n8
    decq    %rcx
    jne     .k_loop_scalar

.k_loop_end_scalar:
    vmulsd  %xmm0, %xmm1, %xmm1 # multiply by alpha
    vmovsd  %xmm1, (%r11)       # store result

    subq    %rbp, %r11          # pB -= n8
    decq    %rsi
    jns     .i_loop_scalar

    # Next column (1 column = 8 bytes)
    addq    $8, %r8
    jmp     .col_loop_scalar

.done:
    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size trmm, .-trmm
