    .text
    .globl gemver
    .type gemver, @function

gemver:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $32, %rsp

    movq %rdi, %rbx              # n
    movq %rcx, %r10              # A
    movq %r8, %r11               # u1
    movq %r9, %r14               # v1
    movq 16(%rbp), %r8           # u2
    movq 24(%rbp), %r9           # v2
    movq 32(%rbp), %r15          # w
    movq 40(%rbp), %r13          # x
    movq 48(%rbp), %r12          # y
    movq 56(%rbp), %rdi          # z

    movsd %xmm0, 0(%rsp)         # alpha
    movsd %xmm1, 8(%rsp)         # beta
    movq %r10, 16(%rsp)          # A

    # PHASE 1
    xorq %rcx, %rcx
.L1_row:
    cmpq %rbx, %rcx
    jge .L1_end
    movq %r10, %rsi
    movsd (%r11,%rcx,8), %xmm2
    vbroadcastsd %xmm2, %ymm4
    movsd (%r8,%rcx,8), %xmm3
    vbroadcastsd %xmm3, %ymm5
    xorq %rdx, %rdx
.L1_col:
    cmpq %rbx, %rdx
    jge .L1_next
    leaq 4(%rdx), %rax
    cmpq %rbx, %rax
    jg .L1_rem
    vmovupd (%r14,%rdx,8), %ymm0
    vmulpd %ymm4, %ymm0, %ymm0
    vmovupd (%r9,%rdx,8), %ymm1
    vfmadd231pd %ymm5, %ymm1, %ymm0
    vaddpd (%rsi,%rdx,8), %ymm0, %ymm0
    vmovupd %ymm0, (%rsi,%rdx,8)
    addq $4, %rdx
    jmp .L1_col
.L1_rem:
    movsd (%r14,%rdx,8), %xmm0
    mulsd %xmm2, %xmm0
    movsd (%r9,%rdx,8), %xmm1
    mulsd %xmm3, %xmm1
    addsd %xmm1, %xmm0
    addsd (%rsi,%rdx,8), %xmm0
    movsd %xmm0, (%rsi,%rdx,8)
    incq %rdx
    jmp .L1_col
.L1_next:
    addq $8, %r10
    incq %rcx
    jmp .L1_row
.L1_end:

    # PHASE 2: x[i] += beta * sum_j A[j][i] * y[j]
    movq 16(%rsp), %rcx         # A
    movsd 8(%rsp), %xmm6        # beta

    xorq %r12, %r12             # i
.L2_i:
    cmpq %rbx, %r12
    jge .L2_end
    vxorpd %xmm7, %xmm7, %xmm7
    xorq %rdi, %rdi             # j
.L2_j:
    cmpq %rbx, %rdi
    jge .L2_j_done
    movq %rcx, %rax
    movq %rdi, %rsi
    imulq %rbx, %rsi            # j*n
    addq %r12, %rsi             # + i
    movsd (%rax,%rsi,8), %xmm0
    mulsd (%r12,%rdi,8), %xmm0  # y[j] (r12 is y)
    addsd %xmm0, %xmm7
    incq %rdi
    jmp .L2_j
.L2_j_done:
    mulsd %xmm6, %xmm7
    movsd (%r13,%r12,8), %xmm0
    addsd %xmm0, %xmm7
    movsd %xmm7, (%r13,%r12,8)
    incq %r12
    jmp .L2_i
.L2_end:

    # PHASE 3: x[i] += z[i]
    xorq %r12, %r12
.L3_loop:
    cmpq %rbx, %r12
    jge .L3_done
    movsd (%r13,%r12,8), %xmm0
    addsd (%rdi,%r12,8), %xmm0   # z in rdi
    movsd %xmm0, (%r13,%r12,8)
    incq %r12
    jmp .L3_loop
.L3_done:

    # PHASE 4: w[i] += alpha * sum_j A[i][j] * x[j]
    movq 16(%rsp), %rcx         # A
    movsd 0(%rsp), %xmm6        # alpha

    xorq %r12, %r12             # i
.L4_i:
    cmpq %rbx, %r12
    jge .L4_end
    vxorpd %xmm7, %xmm7, %xmm7
    xorq %rdi, %rdi             # j
.L4_j:
    cmpq %rbx, %rdi
    jge .L4_j_done
    movq %rcx, %rax
    movq %r12, %rsi
    imulq %rbx, %rsi            # i*n
    addq %rdi, %rsi             # + j
    movsd (%rax,%rsi,8), %xmm0
    mulsd (%r13,%rdi,8), %xmm0  # x[j]
    addsd %xmm0, %xmm7
    incq %rdi
    jmp .L4_j
.L4_j_done:
    mulsd %xmm6, %xmm7
    movsd (%r15,%r12,8), %xmm0  # w[i]
    addsd %xmm0, %xmm7
    movsd %xmm7, (%r15,%r12,8)
    incq %r12
    jmp .L4_i
.L4_end:

    addq $32, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size gemver, .-gemver
