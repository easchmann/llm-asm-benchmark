.globl gemver
.type gemver, @function

gemver:
    # Prologue
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $64, %rsp

    # Save arguments
    mov %rdi, %rbx              # n
    mov %rsi, %r12              # A
    mov %rdx, %r13              # u1
    mov %rcx, %r14              # v1
    mov 16(%rbp), %r15          # u2

    movsd %xmm0, (%rsp)         # alpha
    movsd %xmm1, 8(%rsp)        # beta

    # Store pointer arguments for later use
    mov 24(%rbp), %rax          # v2
    mov %rax, 16(%rsp)
    mov 32(%rbp), %rax          # w
    mov %rax, 24(%rsp)
    mov 40(%rbp), %rax          # x
    mov %rax, 32(%rsp)
    mov 48(%rbp), %rax          # y
    mov %rax, 40(%rsp)
    mov 56(%rbp), %rax          # z
    mov %rax, 48(%rsp)

    # r8 = n * 8 (row increment in bytes)
    lea (,%rbx,8), %r8

    # ---- Loop 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] ----
    mov 16(%rsp), %r9           # v2 pointer
    xor %esi, %esi              # i = 0
    mov %r12, %rdi              # rowA = A

.Louter1:
    movsd (%r13,%rsi,8), %xmm0  # u1[i]
    movsd (%r15,%rsi,8), %xmm1  # u2[i]
    xor %edx, %edx              # j = 0
    mov %rdi, %rax              # a_ptr = rowA

.Linner1:
    movsd (%r14,%rdx,8), %xmm2  # v1[j]
    movsd (%r9,%rdx,8), %xmm3   # v2[j]
    movsd (%rax), %xmm4         # A[i][j]
    mulsd %xmm0, %xmm2          # u1[i]*v1[j]
    mulsd %xmm1, %xmm3          # u2[i]*v2[j]
    addsd %xmm3, %xmm2          # sum
    addsd %xmm2, %xmm4
    movsd %xmm4, (%rax)
    add $8, %rax
    inc %rdx
    cmp %rbx, %rdx
    jl .Linner1

    add %r8, %rdi               # rowA += n*8
    inc %rsi
    cmp %rbx, %rsi
    jl .Louter1

    # ---- Loop 2: x[i] += beta * sum_j A[j][i] * y[j] ----
    mov 32(%rsp), %r10          # x
    mov 40(%rsp), %r11          # y
    movsd 8(%rsp), %xmm7        # beta
    mov %r12, %rdi              # rowA = A
    xor %esi, %esi              # j = 0

.Louter2:
    movsd (%r11,%rsi,8), %xmm0  # y[j]
    mulsd %xmm7, %xmm0          # factor = beta * y[j]
    xor %edx, %edx              # i = 0
    mov %rdi, %rax              # a_ptr = rowA

.Linner2:
    movsd (%rax), %xmm1         # A[j][i]
    mulsd %xmm0, %xmm1          # factor * A[j][i]
    movsd (%r10,%rdx,8), %xmm2  # x[i]
    addsd %xmm2, %xmm1
    movsd %xmm1, (%r10,%rdx,8)
    add $8, %rax
    inc %rdx
    cmp %rbx, %rdx
    jl .Linner2

    add %r8, %rdi               # next row
    inc %rsi
    cmp %rbx, %rsi
    jl .Louter2

    # ---- Loop 3: x[i] += z[i] ----
    mov 48(%rsp), %rdi          # z
    xor %esi, %esi              # i = 0
.Lloop3:
    movsd (%r10,%rsi,8), %xmm0
    movsd (%rdi,%rsi,8), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r10,%rsi,8)
    inc %rsi
    cmp %rbx, %rsi
    jl .Lloop3

    # ---- Loop 4: w[i] += alpha * sum_j A[i][j] * x[j] ----
    mov 24(%rsp), %r9           # w
    movsd (%rsp), %xmm0         # alpha
    mov %r12, %rdi              # rowA = A
    xor %esi, %esi              # i = 0

.Louter4:
    pxor %xmm1, %xmm1           # sum = 0
    xor %edx, %edx              # j = 0
    mov %rdi, %rax              # a_ptr = rowA

.Linner4:
    movsd (%rax), %xmm2         # A[i][j]
    movsd (%r10,%rdx,8), %xmm3  # x[j]
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    add $8, %rax
    inc %rdx
    cmp %rbx, %rdx
    jl .Linner4

    mulsd %xmm0, %xmm1          # alpha * sum
    movsd (%r9,%rsi,8), %xmm2   # w[i]
    addsd %xmm1, %xmm2
    movsd %xmm2, (%r9,%rsi,8)

    add %r8, %rdi               # next row
    inc %rsi
    cmp %rbx, %rsi
    jl .Louter4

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
