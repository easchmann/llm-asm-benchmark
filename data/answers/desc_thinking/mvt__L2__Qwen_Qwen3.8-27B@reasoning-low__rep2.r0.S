.globl mvt
.text
.type mvt, @function
.align 16
mvt:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15

    mov r12, rdi      # r12 = n
    mov r13, rsi      # r13 = x1
    mov r14, rdx      # r14 = x2
    mov r15, rcx      # r15 = y_1
    mov rbx, r8       # rbx = y_2
    # r9 = A

    # r10 = n * 8 (stride in bytes for column access)
    mov r10, r12
    shl r10, 3

    # ========== Part 1: x1[i] += dot(A[i,:], y_1) ==========
    xor rax, rax          # rax = i = 0
    mov rdx, r9           # rdx = &A[0] (start of row 0)

.Lp1_outer:
    vxorps ymm0, ymm0, ymm0   # accumulator = 0
    mov rcx, r15              # rcx = &y_1[0]
    mov r11, r12              # r11 = n (remaining elements)

.Lp1_vec:
    cmp r11, 4
    jb .Lp1_scalar
    vmovupd ymm1, [rdx]
    vmovupd ymm2, [rcx]
    vmulpd ymm1, ymm1, ymm2
    vaddpd ymm0, ymm0, ymm1
    add rdx, 32
    add rcx, 32
    sub r11, 4
    jmp .Lp1_vec

.Lp1_scalar:
    test r11, r11
    je .Lp1_horiz
.Lp1_scalar_loop:
    vmulsd ymm1, [rdx], [rcx]
    vaddsd ymm0, ymm0, ymm1
    add rdx, 8
    add rcx, 8
    dec r11
    jne .Lp1_scalar_loop

.Lp1_horiz:
    vextractf128 xmm1, ymm0, 1
    vextractf128 xmm0, ymm0, 0
    vaddpd xmm0, xmm0, xmm1
    vshufpd xmm1, xmm0, xmm0, 1
    vaddsd xmm0, xmm0, xmm1
    vaddsd xmm0, [r13 + rax*8], xmm0
    vmovsd [r13 + rax*8], xmm0

    inc rax
    cmp rax, r12
    jb .Lp1_outer
.Lp1_done:

    # ========== Part 2: x2[i] += dot(A[:,i], y_2) ==========
    xor rax, rax          # rax = i = 0 (column index)

.Lp2_outer:
    lea rdx, [r9 + rax*8]   # rdx = &A[0*n + i]
    vxorps ymm0, ymm0, ymm0
    mov rcx, rbx              # rcx = &y_2[0]
    mov r11, r12              # r11 = n (remaining rows)

.Lp2_vec:
    cmp r11, 4
    jb .Lp2_scalar
    vxorps ymm1, ymm1, ymm1
    vmovsd [rdx], ymm1, 0
    add rdx, r10
    vmovsd [rdx], ymm1, 1
    add rdx, r10
    vmovsd [rdx], ymm1, 2
    add rdx, r10
    vmovsd [rdx], ymm1, 3
    add rdx, r10
    vmovupd ymm2, [rcx]
    add rcx, 32
    vmulpd ymm1, ymm1, ymm2
    vaddpd ymm0, ymm0, ymm1
    sub r11, 4
    jmp .Lp2_vec

.Lp2_scalar:
    test r11, r11
    je .Lp2_horiz
.Lp2_scalar_loop:
    vmulsd ymm1, [rdx], [rcx]
    vaddsd ymm0, ymm0, ymm1
    add rdx, r10
    add rcx, 8
    dec r11
    jne .Lp2_scalar_loop

.Lp2_horiz:
    vextractf128 xmm1, ymm0, 1
    vextractf128 xmm0, ymm0, 0
    vaddpd xmm0, xmm0, xmm1
    vshufpd xmm1, xmm0, xmm0, 1
    vaddsd xmm0, xmm0, xmm1
    vaddsd xmm0, [r14 + rax*8], xmm0
    vmovsd [r14 + rax*8], xmm0

    inc rax
    cmp rax, r12
    jb .Lp2_outer
.Lp2_done:

    vzeroupper
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
.size mvt, .-mvt
