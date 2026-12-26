.section .text
.globl cholesky
.type cholesky, @function
cholesky:
    # Prologue: save callee-saved registers
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx
    pushq   %rbp

    # rdi = n, rsi = A
    movq    %rdi, %r12          # n
    movq    %rsi, %r13          # base pointer A
    xorq    %r14, %r14          # j = 0

.outer_loop:
    cmpq    %r14, %r12
    jge     .done_zero          # if j >= n, return 0

    # row_j = A + j * n * 8
    movq    %r14, %rax
    imulq   %r12, %rax          # rax = j * n
    leaq    (%r13,%rax,8), %rbx     # rbx = &A[j][0]
    # address of A[j][j] = rbx + j*8
    leaq    (%rbx,%r14,8), %rdx     # rdx = &A[j][j]

    testq   %r14, %r14
    jz      .j_zero_case        # j == 0 -> sum = 0

    # Compute sum of squares of row_j[0..j-1] using AVX2
    vxorpd  %ymm0, %ymm0, %ymm0     # accumulator
    xorq    %rax, %rax              # k = 0
    movq    %r14, %rcx
    shrq    $2, %rcx                # rcx = j / 4
    testq   %rcx, %rcx
    jz      .vec_done_sq

.vec_loop_sq:
    vmovupd (%rbx,%rax,8), %ymm1    # load 4 doubles
    vmulpd  %ymm1, %ymm1, %ymm1     # square
    vaddpd  %ymm1, %ymm0, %ymm0     # accumulate
    addq    $4, %rax
    decq    %rcx
    jnz     .vec_loop_sq

.vec_done_sq:
    # Horizontal sum of ymm0 -> xmm1
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, %xmm1            # sum in xmm1

    # Remainder loop for j not multiple of 4
    cmpq    %rax, %r14
    jge     .rem_done_sq

.rem_loop_sq:
    vmovsd  (%rbx,%rax,8), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    incq    %rax
    cmpq    %rax, %r14
    jl      .rem_loop_sq

.rem_done_sq:
    vmovsd  (%rdx), %xmm0           # load A[j][j]
    vsubsd  %xmm1, %xmm0, %xmm0     # d = A[j][j] - sum
    jmp     .check_d

.j_zero_case:
    vmovsd  (%rdx), %xmm0           # d = A[0][0]

.check_d:
    vxorpd  %xmm1, %xmm1, %xmm1     # zero
    ucomisd %xmm1, %xmm0            # compare d with 0
    jbe     .not_positive           # if d <= 0, return j+1

    # d > 0: compute sqrt and store
    vsqrtsd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx)           # A[j][j] = sqrt(d)

    # Broadcast pivot for division
    vmovsd  %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm2       # ymm2 = [pivot, pivot, pivot, pivot]

    # Inner loop: i = j+1 .. n-1
    movq    %r14, %r15
    incq    %r15                    # i = j+1
    cmpq    %r15, %r12
    jge     .next_j                 # no inner iterations

.inner_loop_i:
    # row_i = A + i * n * 8
    movq    %r15, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %rdi     # rdi = &A[i][0]
    # A[i][j] = rdi + j*8
    leaq    (%rdi,%r14,8), %rsi     # rsi = &A[i][j]

    # Dot product of row_i[0..j-1] and row_j[0..j-1]
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
    movq    %r14, %rcx
    shrq    $2, %rcx
    testq   %rcx, %rcx
    jz      .vec_done_dot

.vec_loop_dot:
    vmovupd (%rdi,%rax,8), %ymm1    # row_i
    vmovupd (%rbx,%rax,8), %ymm3    # row_j
    vmulpd  %ymm1, %ymm3, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rax
    decq    %rcx
    jnz     .vec_loop_dot

.vec_done_dot:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, %xmm1            # sum in xmm1

    cmpq    %rax, %r14
    jge     .rem_done_dot

.rem_loop_dot:
    vmovsd  (%rdi,%rax,8), %xmm3
    vmulsd  (%rbx,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1
    incq    %rax
    cmpq    %rax, %r14
    jl      .rem_loop_dot

.rem_done_dot:
    vmovsd  (%rsi), %xmm0           # load A[i][j]
    vsubsd  %xmm1, %xmm0, %xmm0     # subtract sum
    vdivsd  %xmm2, %xmm0, %xmm0     # divide by pivot
    vmovsd  %xmm0, (%rsi)           # store back

    incq    %r15
    cmpq    %r15, %r12
    jl      .inner_loop_i

.next_j:
    incq    %r14
    jmp     .outer_loop

.not_positive:
    movq    %r14, %rax
    incq    %rax                    # return j+1
    jmp     .cleanup

.done_zero:
    xorq    %rax, %rax              # return 0

.cleanup:
    popq    %rbp
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret

.size cholesky, .-cholesky
