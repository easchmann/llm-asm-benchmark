.text
.globl gemver
.type gemver, @function
gemver:
    # save callee-saved registers
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # allocate stack space for local variables
    sub $48, %rsp

    # save arguments
    mov %rdi, %rbp               # n
    movsd %xmm0, 32(%rsp)        # alpha
    movsd %xmm1, 40(%rsp)        # beta
    mov %rcx, %rbx               # A
    mov %r8,  %r12               # u1
    mov %r9,  %r13               # v1

    # load array pointers from stack
    mov 104(%rsp), %r14          # u2
    mov 112(%rsp), %r15          # v2
    mov 120(%rsp), %rax
    mov %rax, 0(%rsp)            # w
    mov 128(%rsp), %rax
    mov %rax, 8(%rsp)            # x
    mov 136(%rsp), %rax
    mov %rax, 16(%rsp)           # y
    mov 144(%rsp), %rax
    mov %rax, 24(%rsp)           # z

    # ==================== Loop 1: update A ====================
    mov %rbx, %rsi               # row pointer = A
    xor %r8, %r8                 # i = 0
.L1_outer:
    cmp %rbp, %r8
    jge .L1_done

    movsd (%r12,%r8,8), %xmm2    # u1[i]
    movsd (%r14,%r8,8), %xmm3    # u2[i]
    vbroadcastsd %xmm2, %ymm2    # u1 broadcast
    vbroadcastsd %xmm3, %ymm3    # u2 broadcast

    xor %r9, %r9                 # j = 0
.L1_inner:
    cmp %rbp, %r9
    jge .L1_inner_done

    lea 4(%r9), %rax
    cmp %rbp, %rax
    jg .L1_scalar

    vmovupd (%rsi,%r9,8), %ymm4  # A[i][j]
    vmovupd (%r13,%r9,8), %ymm5  # v1[j]
    vmovupd (%r15,%r9,8), %ymm6  # v2[j]
    vmulpd %ymm2, %ymm5, %ymm7   # u1[i]*v1[j]
    vmulpd %ymm3, %ymm6, %ymm8   # u2[i]*v2[j]
    vaddpd %ymm7, %ymm8, %ymm7
    vaddpd %ymm4, %ymm7, %ymm4
    vmovupd %ymm4, (%rsi,%r9,8)
    add $4, %r9
    jmp .L1_inner

.L1_scalar:
.L1_scalar_loop:
    cmp %rbp, %r9
    jge .L1_inner_done
    movsd (%rsi,%r9,8), %xmm4
    movsd (%r13,%r9,8), %xmm5
    movsd (%r15,%r9,8), %xmm6
    mulsd %xmm2, %xmm5
    mulsd %xmm3, %xmm6
    addsd %xmm5, %xmm6
    addsd %xmm6, %xmm4
    movsd %xmm4, (%rsi,%r9,8)
    inc %r9
    jmp .L1_scalar_loop

.L1_inner_done:
    inc %r8
    mov %rbp, %rax
    shl $3, %rax                 # n * 8
    add %rax, %rsi               # next row
    jmp .L1_outer
.L1_done:

    # ==================== Loop 2: update x ====================
    movsd 40(%rsp), %xmm0        # beta
    mov 8(%rsp), %r9             # x
    mov 16(%rsp), %r10           # y
    mov %rbx, %rsi               # row pointer = A
    xor %r8, %r8                 # j = 0
.L2_outer:
    cmp %rbp, %r8
    jge .L2_done

    movsd (%r10,%r8,8), %xmm1    # y[j]
    mulsd %xmm0, %xmm1           # coef = beta * y[j]
    vbroadcastsd %xmm1, %ymm1    # coef broadcast

    xor %r11, %r11               # i = 0
.L2_inner:
    cmp %rbp, %r11
    jge .L2_inner_done

    lea 4(%r11), %rax
    cmp %rbp, %rax
    jg .L2_scalar

    vmovupd (%rsi,%r11,8), %ymm4 # A[j][i]
    vmovupd (%r9,%r11,8), %ymm5  # x[i]
    vmulpd %ymm1, %ymm4, %ymm6   # coef * A
    vaddpd %ymm5, %ymm6, %ymm5   # x += coef * A
    vmovupd %ymm5, (%r9,%r11,8)
    add $4, %r11
    jmp .L2_inner

.L2_scalar:
.L2_scalar_loop:
    cmp %rbp, %r11
    jge .L2_inner_done
    movsd (%rsi,%r11,8), %xmm4
    movsd (%r9,%r11,8), %xmm5
    mulsd %xmm1, %xmm4
    addsd %xmm4, %xmm5
    movsd %xmm5, (%r9,%r11,8)
    inc %r11
    jmp .L2_scalar_loop

.L2_inner_done:
    inc %r8
    mov %rbp, %rax
    shl $3, %rax
    add %rax, %rsi
    jmp .L2_outer
.L2_done:

    # add z to x
    mov 8(%rsp), %r9            # x
    mov 24(%rsp), %r10          # z
    xor %r11, %r11
.L2z:
    cmp %rbp, %r11
    jge .L2z_done
    lea 4(%r11), %rax
    cmp %rbp, %rax
    jg .L2z_scalar
    vmovupd (%r9,%r11,8), %ymm4
    vmovupd (%r10,%r11,8), %ymm5
    vaddpd %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r9,%r11,8)
    add $4, %r11
    jmp .L2z
.L2z_scalar:
.L2z_scalar_loop:
    cmp %rbp, %r11
    jge .L2z_done
    movsd (%r9,%r11,8), %xmm4
    addsd (%r10,%r11,8), %xmm4
    movsd %xmm4, (%r9,%r11,8)
    inc %r11
    jmp .L2z_scalar_loop
.L2z_done:

    # ==================== Loop 3: update w ====================
    movsd 32(%rsp), %xmm0        # alpha
    mov 8(%rsp), %r9             # x
    mov 0(%rsp), %r10            # w
    mov %rbx, %rsi               # row pointer = A
    xor %r8, %r8                 # i = 0
.L3_outer:
    cmp %rbp, %r8
    jge .L3_done

    vpxor %ymm4, %ymm4, %ymm4    # sumv = 0
    xor %r11, %r11               # j = 0

.L3_inner:
    cmp %rbp, %r11
    jge .L3_scalar
    lea 4(%r11), %rax
    cmp %rbp, %rax
    jg .L3_scalar

    vmovupd (%rsi,%r11,8), %ymm5 # A[i][j]
    vmovupd (%r9,%r11,8), %ymm6  # x[j]
    vmulpd %ymm5, %ymm6, %ymm7
    vaddpd %ymm4, %ymm7, %ymm4
    add $4, %r11
    jmp .L3_inner

.L3_scalar:
    vxorpd %xmm7, %xmm7, %xmm7   # scalar sum = 0
.L3_scalar_loop:
    cmp %rbp, %r11
    jge .L3_scalar_done
    movsd (%rsi,%r11,8), %xmm5
    movsd (%r9,%r11,8), %xmm6
    mulsd %xmm5, %xmm6
    addsd %xmm6, %xmm7
    inc %r11
    jmp .L3_scalar_loop

.L3_scalar_done:
    # horizontal sum of ymm4
    vextractf128 $1, %ymm4, %xmm8
    vaddpd %xmm4, %xmm8, %xmm9
    vhaddpd %xmm9, %xmm9, %xmm10
    vaddsd %xmm10, %xmm7, %xmm7   # total sum

    # w[i] += alpha * sum
    movsd (%r10,%r8,8), %xmm6
    mulsd %xmm0, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, (%r10,%r8,8)

    inc %r8
    mov %rbp, %rax
    shl $3, %rax
    add %rax, %rsi
    jmp .L3_outer
.L3_done:

    # epilogue
    add $48, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
.size gemver, .-gemver
