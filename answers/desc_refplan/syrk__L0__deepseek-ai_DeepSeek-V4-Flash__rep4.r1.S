    .text
    .globl syrk
    .type syrk, @function

syrk:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    vzeroupper

    # rdi = n, rsi = m, rdx = C, rcx = A
    # xmm0 = alpha, xmm1 = beta

    movq %rsi, %rbx          # rbx = m
    andq $-4, %rbx           # rbx = m & -4 (vector width multiple)

    movq %rdx, %r9           # r9 = C row pointer (current row i)
    movq %rcx, %r8           # r8 = A row i pointer

    xorl %r14d, %r14d        # i = 0

.L_outer_loop:
    cmpq %rdi, %r14          # if i >= n, done
    jge .L_done

    xorl %r13d, %r13d        # j = 0

.L_inner_loop:
    cmpq %r13, %r14          # if j > i, next row
    jg .L_next_row

    # Compute pointer to A[j] = A + j*m
    movq %rcx, %r12          # r12 = A base
    movq %r13, %rax          # rax = j
    imulq %rsi, %rax         # rax = j*m
    leaq (%r12,%rax,8), %r12 # r12 = &A[j][0]

    # Dot product: sum over k of A[i][k] * A[j][k]
    vxorps %ymm2, %ymm2, %ymm2
    xorl %eax, %eax          # k = 0

    # Vector part: k < rbx
    cmpq %rbx, %rax
    jge .L_tail_start

.L_vector_loop:
    vmovupd (%r8,%rax,8), %ymm3   # A[i][k..k+3]
    vmovupd (%r12,%rax,8), %ymm4   # A[j][k..k+3]
    vmulpd %ymm4, %ymm3, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    addq $4, %rax
    cmpq %rbx, %rax
    jl .L_vector_loop

    # Reduce 4-lane sum to scalar
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    # xmm2[0] now contains vector dot product sum

.L_tail_start:
    # Scalar tail: k from rbx to m
    cmpq %rsi, %rax
    jge .L_dot_done

.L_tail_loop:
    movsd (%r8,%rax,8), %xmm3   # A[i][k]
    movsd (%r12,%rax,8), %xmm4   # A[j][k]
    vmulsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    incq %rax
    cmpq %rsi, %rax
    jl .L_tail_loop

.L_dot_done:
    # C[i][j] = beta*C[i][j] + alpha*dot
    movsd (%r9,%r13,8), %xmm3   # load C[i][j]
    vmulsd %xmm1, %xmm3, %xmm3  # beta * C[i][j]
    vmulsd %xmm0, %xmm2, %xmm2  # alpha * dot
    vaddsd %xmm2, %xmm3, %xmm3  # sum
    movsd %xmm3, (%r9,%r13,8)   # store back

    incq %r13                  # j++
    jmp .L_inner_loop

.L_next_row:
    # Advance A row i pointer by 8*m
    movq %rsi, %rax
    shlq $3, %rax              # rax = 8*m
    addq %rax, %r8

    # Advance C row pointer by 8*n
    movq %rdi, %rax
    shlq $3, %rax              # rax = 8*n
    addq %rax, %r9

    incq %r14                  # i++
    jmp .L_outer_loop

.L_done:
    vzeroupper
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size syrk, .-syrk
