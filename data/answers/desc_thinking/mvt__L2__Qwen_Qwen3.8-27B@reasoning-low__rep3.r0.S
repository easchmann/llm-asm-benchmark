.globl mvt
.type mvt, @function

mvt:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %rbx     # rbx = n
    mov %rsi, %r12     # r12 = x1
    mov %rdx, %r13     # r13 = x2
    mov %rcx, %r14     # r14 = y_1
    mov %r8,  %r15     # r15 = y_2
    # r9 = A (not clobbered)

    # ===== Part 1: x1[i] += dot(A_row_i, y_1) =====
    xor %r11d, %r11d
.Lp1_outer:
    # rax = &A[i][0]
    mov %r11, %rax
    imul %rbx, %rax
    lea (%r9, %rax, 8), %rax

    # Compute groups of 4 and remainder
    mov %rbx, %rcx
    and $3, %rcx       # rcx = n % 4
    mov %rbx, %rdx
    shr $2, %rdx       # rdx = n / 4

    xorps %ymm0, %ymm0
    xor %r8d, %r8d     # byte offset

.Lp1_dot_main:
    test %rdx, %rdx
    je .Lp1_dot_tail
    vmovupd (%rax, %r8, 1), %ymm2
    vmovupd (%r14, %r8, 1), %ymm3
    vmulpd %ymm3, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    add $32, %r8d
    dec %rdx
    jmp .Lp1_dot_main

.Lp1_dot_tail:
    test %rcx, %rcx
    je .Lp1_dot_done
    movsd (%rax, %r8, 1), %xmm2
    movsd (%r14, %r8, 1), %xmm3
    vmulpd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    add $8, %r8d
    dec %rcx
    jmp .Lp1_dot_tail

.Lp1_dot_done:
    # Horizontal sum of ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vshufpd $1, %xmm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0

    # x1[i] += dot
    mov %r11, %rax
    movsd (%r12, %rax, 8), %xmm1
    vaddsd %xmm0, %xmm1, %xmm1
    movsd %xmm1, (%r12, %r11, 8)

    inc %r11
    cmp %rbx, %r11
    jl .Lp1_outer

    # ===== Part 2: x2 += A^T * y_2 =====
    # Restructured as: for j: for i: x2[i] += A[j*n+i] * y_2[j]
    # This gives contiguous access to A rows.
    xor %r11d, %r11d   # j = 0
.Lp2_outer:
    # rax = &A[j][0]
    mov %r11, %rax
    imul %rbx, %rax
    lea (%r9, %rax, 8), %rax

    # Broadcast y_2[j]
    movsd (%r15, %r11, 8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # Compute groups and remainder
    mov %rbx, %rcx
    and $3, %rcx
    mov %rbx, %rdx
    shr $2, %rdx

    xor %r8d, %r8d

.Lp2_dot_main:
    test %rdx, %rdx
    je .Lp2_dot_tail
    vmovupd (%rax, %r8, 1), %ymm3
    vmulpd %ymm2, %ymm3
    vmovupd (%r13, %r8, 1), %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r13, %r8, 1)
    add $32, %r8d
    dec %rdx
    jmp .Lp2_dot_main

.Lp2_dot_tail:
    test %rcx, %rcx
    je .Lp2_done
    movsd (%rax, %r8, 1), %xmm3
    vmulsd %xmm2, %xmm3, %xmm3
    movsd (%r13, %r8, 1), %xmm4
    vaddsd %xmm3, %xmm4, %xmm4
    movsd %xmm4, (%r13, %r8, 1)
    add $8, %r8d
    dec %rcx
    jmp .Lp2_dot_tail

.Lp2_done:
    inc %r11
    cmp %rbx, %r11
    jl .Lp2_outer

    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size mvt, .-mvt
