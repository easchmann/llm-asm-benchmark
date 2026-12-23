.text
.globl gemver
.type gemver, @function

gemver:
    # Save callee-saved registers
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Allocate stack space: 0-7 w, 8-15 x, 16-23 y, 24-31 z,
    # 32-39 alpha, 40-47 beta
    sub $64, %rsp

    # Save argument registers
    mov %rdi, %rbp          # n
    mov %rsi, %rbx          # A
    mov %rdx, %r12          # u1
    mov %rcx, %r13          # v1
    mov %r8,  %r14          # u2
    mov %r9,  %r15          # v2

    # Stack arguments: w, x, y, z
    mov 120(%rsp), %rax
    mov %rax, 0(%rsp)       # w
    mov 128(%rsp), %rax
    mov %rax, 8(%rsp)       # x
    mov 136(%rsp), %rax
    mov %rax, 16(%rsp)      # y
    mov 144(%rsp), %rax
    mov %rax, 24(%rsp)      # z

    # Save floating-point arguments
    movsd %xmm0, 32(%rsp)   # alpha
    movsd %xmm1, 40(%rsp)   # beta

    # ==================== Loop 1: A += u1*v1^T + u2*v2^T ====================
    mov %rbx, %rsi          # row pointer = A
    xor %r8, %r8            # i = 0
.L1_outer:
    cmp %rbp, %r8
    jge .L1_done

    movsd (%r12,%r8,8), %xmm2
    vbroadcastsd %xmm2, %ymm2  # u1[i] broadcast
    movsd (%r14,%r8,8), %xmm3
    vbroadcastsd %xmm3, %ymm3  # u2[i] broadcast

    xor %r9, %r9            # j = 0
.L1_inner:
    mov %rbp, %rax
    sub %r9, %rax
    cmp $4, %rax
    jl .L1_tail

    vmovupd (%rsi,%r9,8), %ymm4    # A[i][j..j+3]
    vmovupd (%r13,%r9,8), %ymm5    # v1[j..j+3]
    vmovupd (%r15,%r9,8), %ymm6    # v2[j..j+3]

    vmulpd %ymm2, %ymm5, %ymm5
    vmulpd %ymm3, %ymm6, %ymm6
    vaddpd %ymm5, %ymm6, %ymm7
    vaddpd %ymm4, %ymm7, %ymm4
    vmovupd %ymm4, (%rsi,%r9,8)

    add $4, %r9
    jmp .L1_inner

.L1_tail:
    cmp %rbp, %r9
    jge .L1_inner_done

    movsd (%rsi,%r9,8), %xmm4
    movsd (%r13,%r9,8), %xmm5
    mulsd %xmm2, %xmm5
    movsd (%r15,%r9,8), %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm5, %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm6, (%rsi,%r9,8)

    inc %r9
    jmp .L1_tail

.L1_inner_done:
    inc %r8
    mov %rbp, %rax
    shl $3, %rax
    add %rax, %rsi
    jmp .L1_outer
.L1_done:

    # ==================== Loop 2: x += beta * A^T * y ====================
    movsd 40(%rsp), %xmm0    # beta
    mov 8(%rsp), %r10        # x
    mov 16(%rsp), %r11       # y

    xor %r8, %r8             # j = 0
.L2_outer:
    cmp %rbp, %r8
    jge .L2_done

    movsd (%r11,%r8,8), %xmm1
    mulsd %xmm0, %xmm1       # beta * y[j]
    vbroadcastsd %xmm1, %ymm1

    # row pointer = A + j*n
    mov %r8, %rax
    imul %rbp, %rax
    lea (%rbx,%rax,8), %rsi

    xor %r9, %r9             # i = 0
.L2_inner:
    mov %rbp, %rax
    sub %r9, %rax
    cmp $4, %rax
    jl .L2_tail

    vmovupd (%rsi,%r9,8), %ymm4    # A[j][i..i+3]
    vmovupd (%r10,%r9,8), %ymm5    # x[i..i+3]

    vmulpd %ymm1, %ymm4, %ymm4
    vaddpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r10,%r9,8)

    add $4, %r9
    jmp .L2_inner

.L2_tail:
    cmp %rbp, %r9
    jge .L2_inner_done

    movsd (%rsi,%r9,8), %xmm4
    movsd (%r10,%r9,8), %xmm5
    mulsd %xmm1, %xmm4
    addsd %xmm4, %xmm5
    movsd %xmm5, (%r10,%r9,8)

    inc %r9
    jmp .L2_tail

.L2_inner_done:
    inc %r8
    jmp .L2_outer
.L2_done:

    # ==================== x += z ====================
    mov 8(%rsp), %r10        # x
    mov 24(%rsp), %r11       # z
    xor %r8, %r8
.L2z:
    mov %rbp, %rax
    sub %r8, %rax
    cmp $4, %rax
    jl .L2z_tail

    vmovupd (%r10,%r8,8), %ymm4
    vmovupd (%r11,%r8,8), %ymm5
    vaddpd %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r10,%r8,8)

    add $4, %r8
    jmp .L2z

.L2z_tail:
    cmp %rbp, %r8
    jge .L2z_done

    movsd (%r10,%r8,8), %xmm4
    addsd (%r11,%r8,8), %xmm4
    movsd %xmm4, (%r10,%r8,8)

    inc %r8
    jmp .L2z_tail
.L2z_done:

    # ==================== Loop 3: w += alpha * A * x ====================
    mov 8(%rsp), %r10        # x
    mov 0(%rsp), %r11        # w

    xor %r8, %r8             # i = 0
.L3_outer:
    cmp %rbp, %r8
    jge .L3_done

    # row pointer = A + i*n
    mov %r8, %rax
    imul %rbp, %rax
    lea (%rbx,%rax,8), %rsi

    vxorpd %ymm4, %ymm4, %ymm4    # vector accumulator
    vxorpd %xmm7, %xmm7, %xmm7    # scalar tail accumulator

    xor %r9, %r9             # j = 0
.L3_inner:
    mov %rbp, %rax
    sub %r9, %rax
    cmp $4, %rax
    jl .L3_tail

    vmovupd (%rsi,%r9,8), %ymm5   # A[i][j..j+3]
    vmovupd (%r10,%r9,8), %ymm6   # x[j..j+3]

    vmulpd %ymm5, %ymm6, %ymm5
    vaddpd %ymm4, %ymm5, %ymm4

    add $4, %r9
    jmp .L3_inner

.L3_tail:
    cmp %rbp, %r9
    jge .L3_hsum

    movsd (%rsi,%r9,8), %xmm5
    movsd (%r10,%r9,8), %xmm6
    mulsd %xmm5, %xmm6
    addsd %xmm6, %xmm7

    inc %r9
    jmp .L3_tail

.L3_hsum:
    # horizontal sum of ymm4
    vextractf128 $1, %ymm4, %xmm5
    vaddpd %xmm4, %xmm5, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vaddsd %xmm4, %xmm7, %xmm7    # total dot product

    # w[i] += alpha * sum
    movsd 32(%rsp), %xmm0
    mulsd %xmm0, %xmm7
    movsd (%r11,%r8,8), %xmm6
    addsd %xmm7, %xmm6
    movsd %xmm6, (%r11,%r8,8)

    inc %r8
    jmp .L3_outer
.L3_done:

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
