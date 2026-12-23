.section .text
.global cholesky
.type cholesky, @function
cholesky:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments: n in %rdi, A in %rsi
    movq    %rdi, %r12          # r12 = n
    movq    %rsi, %r13          # r13 = A (base pointer)
    movq    %r12, %r11
    shlq    $3, %r11            # r11 = n * 8 (row stride in bytes)

    xorq    %r14, %r14          # r14 = j (column index)
    movq    %r13, %r15          # r15 = row_j = A + j * n * 8 (starts at A)

    vxorpd  %xmm2, %xmm2, %xmm2     # xmm2 = 0.0 (constant zero)

.L_outer_loop:
    cmpq    %r12, %r14          # compare j and n
    jge     .L_success          # if j >= n, done

    # Compute dot product of row_j[0..j-1] with itself (scalar)
    vxorpd  %xmm0, %xmm0, %xmm0     # xmm0 = dot = 0
    xorq    %rax, %rax              # k = 0
    testq   %r14, %r14
    jz      .L_diag_done            # if j == 0, dot = 0

.L_diag_dot_loop:
    vmovsd  (%r15,%rax,8), %xmm1    # load A[j][k]
    vmulsd  %xmm1, %xmm1, %xmm1     # square
    vaddsd  %xmm1, %xmm0, %xmm0     # accumulate
    addq    $1, %rax
    cmpq    %rax, %r14
    jg      .L_diag_dot_loop        # while k < j

.L_diag_done:
    # d = A[j][j] - dot
    leaq    (%r15,%r14,8), %rax     # address of A[j][j]
    vmovsd  (%rax), %xmm1           # load A[j][j]
    vsubsd  %xmm0, %xmm1, %xmm1     # xmm1 = d

    # Check if d > 0
    vucomisd %xmm2, %xmm1           # compare d with 0
    jbe     .L_fail                 # if d <= 0 (or NaN), fail

    # sqrt(d)
    vsqrtsd %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, (%rax)           # store sqrt(d) to A[j][j]
    vmovapd %xmm1, %xmm4            # save sqrt(d) for division (in xmm4)

    # Inner loop over i = j+1 .. n-1
    movq    %r14, %rbx
    incq    %rbx                    # i = j+1
    cmpq    %rbx, %r12
    jle     .L_outer_next           # if j+1 >= n, no inner loop

    # row_i = row_j + n*8
    leaq    (%r15,%r11), %rdi       # rdi = row_i (byte pointer)

.L_inner_loop:
    # Dot product of row_i[0..j-1] and row_j[0..j-1] (scalar)
    vxorpd  %xmm0, %xmm0, %xmm0     # xmm0 = dot = 0
    xorq    %rax, %rax              # k = 0
    testq   %r14, %r14
    jz      .L_inner_done           # if j == 0, dot = 0

.L_inner_dot_loop:
    vmovsd  (%r15,%rax,8), %xmm1    # load A[j][k]
    vmovsd  (%rdi,%rax,8), %xmm3    # load A[i][k]
    vmulsd  %xmm1, %xmm3, %xmm1     # multiply
    vaddsd  %xmm1, %xmm0, %xmm0     # accumulate
    addq    $1, %rax
    cmpq    %rax, %r14
    jg      .L_inner_dot_loop       # while k < j

.L_inner_done:
    # tmp = A[i][j] - dot
    leaq    (%rdi,%r14,8), %rax     # address of A[i][j]
    vmovsd  (%rax), %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1
    # divide by sqrt(d) (xmm4)
    vdivsd  %xmm4, %xmm1, %xmm1
    vmovsd  %xmm1, (%rax)           # store updated A[i][j]

    # Next row
    addq    %r11, %rdi              # row_i += n*8
    incq    %rbx
    cmpq    %rbx, %r12
    jl      .L_inner_loop

.L_outer_next:
    addq    %r11, %r15              # row_j += n*8
    incq    %r14
    jmp     .L_outer_loop

.L_fail:
    movq    %r14, %rax
    incq    %rax                    # return j+1 (1-indexed)
    jmp     .L_return

.L_success:
    xorq    %rax, %rax              # return 0

.L_return:
    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size cholesky, .-cholesky
