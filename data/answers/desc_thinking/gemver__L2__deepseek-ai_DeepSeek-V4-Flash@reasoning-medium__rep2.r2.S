.globl gemver
.text
gemver:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    sub $64, %rsp

    movsd %xmm0, 0(%rsp)    # alpha
    movsd %xmm1, 8(%rsp)    # beta

    mov %rdi, %r12          # n
    mov %rsi, %r13          # A
    mov %rdx, %r14          # u1
    mov %rcx, %r15          # v1
    mov %r8, %rbx           # u2
    mov %r9, %rbp           # v2

    mov 120(%rsp), %rsi     # w
    mov 128(%rsp), %rdi     # x
    mov 136(%rsp), %r8      # y
    mov 144(%rsp), %r9      # z

    # Step 1: A = A + u1 * v1^T + u2 * v2^T
    xor %eax, %eax
.L1_i:
    cmp %r12, %rax
    jge .L1_i_end

    movsd (%r14,%rax,8), %xmm0   # u1[i]
    movsd (%rbx,%rax,8), %xmm1   # u2[i]

    mov %rax, %rcx
    imul %r12, %rcx              # row offset = i * n

    xor %edx, %edx
.L1_j:
    cmp %r12, %rdx
    jge .L1_j_end

    movsd (%r15,%rdx,8), %xmm2   # v1[j]
    mulsd %xmm0, %xmm2
    movsd (%rbp,%rdx,8), %xmm3   # v2[j]
    mulsd %xmm1, %xmm3
    addsd %xmm2, %xmm3

    lea (%r13,%rcx,8), %r10
    movsd (%r10,%rdx,8), %xmm4
    addsd %xmm3, %xmm4
    movsd %xmm4, (%r10,%rdx,8)

    inc %rdx
    jmp .L1_j
.L1_j_end:

    inc %rax
    jmp .L1_i
.L1_i_end:

    # Step 2: x = x + beta * A^T * y + z
    movsd 8(%rsp), %xmm6         # beta
    xor %eax, %eax
.L2_j:
    cmp %r12, %rax
    jge .L2_j_end

    movsd (%r8,%rax,8), %xmm7    # y[j]
    mulsd %xmm6, %xmm7           # beta * y[j]

    mov %rax, %rcx
    imul %r12, %rcx
    lea (%r13,%rcx,8), %r10      # row A[j]

    xor %edx, %edx
.L2_i:
    cmp %r12, %rdx
    jge .L2_i_end

    movsd (%r10,%rdx,8), %xmm0   # A[j*n+i]
    mulsd %xmm7, %xmm0
    movsd (%rdi,%rdx,8), %xmm1   # x[i]
    addsd %xmm0, %xmm1
    movsd %xmm1, (%rdi,%rdx,8)

    inc %rdx
    jmp .L2_i
.L2_i_end:

    inc %rax
    jmp .L2_j
.L2_j_end:

    # x += z
    xor %eax, %eax
.L2_z:
    cmp %r12, %rax
    jge .L2_z_end

    movsd (%rdi,%rax,8), %xmm0
    movsd (%r9,%rax,8), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rdi,%rax,8)

    inc %rax
    jmp .L2_z
.L2_z_end:

    # Step 3: w = w + alpha * A * x
    movsd 0(%rsp), %xmm6         # alpha
    xor %eax, %eax
.L3_i:
    cmp %r12, %rax
    jge .L3_i_end

    mov %rax, %rcx
    imul %r12, %rcx
    lea (%r13,%rcx,8), %r10      # row A[i]

    xorpd %xmm7, %xmm7           # sum = 0
    xor %edx, %edx
.L3_j:
    cmp %r12, %rdx
    jge .L3_j_end

    movsd (%r10,%rdx,8), %xmm0   # A[i*n+j]
    movsd (%rdi,%rdx,8), %xmm1   # x[j]
    mulsd %xmm0, %xmm1
    addsd %xmm1, %xmm7

    inc %rdx
    jmp .L3_j
.L3_j_end:

    mulsd %xmm6, %xmm7           # alpha * sum
    movsd (%rsi,%rax,8), %xmm0   # w[i]
    addsd %xmm7, %xmm0
    movsd %xmm0, (%rsi,%rax,8)

    inc %rax
    jmp .L3_i
.L3_i_end:

    add $64, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
