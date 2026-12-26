.globl gemver
.type gemver, @function

gemver:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $64, %rsp

    # Save arguments
    mov %rdi, %rbx            # n
    mov %rsi, %r12            # A
    mov %rdx, %r13            # u1
    mov %rcx, %r14            # v1
    mov %r8, %r15             # u2
    # r9 already holds v2

    movsd %xmm0, (%rsp)       # alpha
    movsd %xmm1, 8(%rsp)      # beta

    # Move stack arguments
    mov 16(%rbp), %rax
    mov %rax, 16(%rsp)        # w
    mov 24(%rbp), %rax
    mov %rax, 24(%rsp)        # x
    mov 32(%rbp), %rax
    mov %rax, 32(%rsp)        # y
    mov 40(%rbp), %rax
    mov %rax, 40(%rsp)        # z

    # r8 = n * 8 (byte stride between matrix rows)
    lea (,%rbx,8), %r8

    # ---- Loop 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] ----
    xor %esi, %esi            # i = 0
    mov %r12, %rdi            # rowA = A

.L1_outer:
    movsd (%r13,%rsi,8), %xmm0  # u1[i]
    movsd (%r15,%rsi,8), %xmm1  # u2[i]
    xor %edx, %edx              # j = 0
    mov %rdi, %rax              # a_ptr = rowA

.L1_inner:
    movsd (%r14,%rdx,8), %xmm2  # v1[j]
    movsd (%r9,%rdx,8), %xmm3   # v2[j]
    movsd (%rax), %xmm4         # A[i][j]
    mulsd %xmm0, %xmm2
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    addsd %xmm2, %xmm4
    movsd %xmm4, (%rax)
    add $8, %rax
    inc %rdx
    cmp %rbx, %rdx
    jl .L1_inner

    add %r8, %rdi
    inc %rsi
    cmp %rbx, %rsi
    jl .L1_outer

    # ---- Loop 2: x[i] += beta * sum_j A[j][i] * y[j] ----
    mov 24(%rsp), %r10        # x
    mov 32(%rsp), %r11        # y
    movsd 8(%rsp), %xmm7      # beta
    mov %r12, %rdi            # rowA = A
    xor %esi, %esi            # j = 0

.L2_outer:
    movsd (%r11,%rsi,8), %xmm0 # y[j]
    mulsd %xmm7, %xmm0         # factor = beta * y[j]
    xor %edx, %edx             # i = 0
    mov %rdi, %rax             # a_ptr = rowA

.L2_inner:
    movsd (%rax), %xmm1        # A[j][i]
    mulsd %xmm0, %xmm1
    movsd (%r10,%rdx,8), %xmm2 # x[i]
    addsd %xmm2, %xmm1
    movsd %xmm1, (%r10,%rdx,8)
    add $8, %rax
    inc %rdx
    cmp %rbx, %rdx
    jl .L2_inner

    add %r8, %rdi
    inc %rsi
    cmp %rbx, %rsi
    jl .L2_outer

    # ---- Loop 3: x[i] += z[i] ----
    mov 40(%rsp), %rdi        # z
    xor %esi, %esi            # i = 0

.L3:
    movsd (%r10,%rsi,8), %xmm0 # x[i]
    movsd (%rdi,%rsi,8), %xmm1 # z[i]
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r10,%rsi,8)
    inc %rsi
    cmp %rbx, %rsi
    jl .L3

    # ---- Loop 4: w[i] += alpha * sum_j A[i][j] * x[j] ----
    mov 16(%rsp), %r9         # w
    movsd (%rsp), %xmm0       # alpha
    mov %r12, %rdi            # rowA = A
    xor %esi, %esi            # i = 0

.L4_outer:
    pxor %xmm1, %xmm1         # sum = 0
    xor %edx, %edx            # j = 0
    mov %rdi, %rax            # a_ptr = rowA

.L4_inner:
    movsd (%rax), %xmm2       # A[i][j]
    movsd (%r10,%rdx,8), %xmm3 # x[j]
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    add $8, %rax
    inc %rdx
    cmp %rbx, %rdx
    jl .L4_inner

    mulsd %xmm0, %xmm1        # alpha * sum
    movsd (%r9,%rsi,8), %xmm2 # w[i]
    addsd %xmm1, %xmm2
    movsd %xmm2, (%r9,%rsi,8)

    add %r8, %rdi
    inc %rsi
    cmp %rbx, %rsi
    jl .L4_outer

    # Epilogue
    add $64, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size gemver, .-gemver
