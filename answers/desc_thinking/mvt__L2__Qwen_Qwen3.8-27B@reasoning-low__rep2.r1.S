.globl mvt
.text
.code64
.type mvt, @function
.align 16
mvt:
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

    # r10 = n * 8 (row stride in bytes)
    mov r10, r12
    shl r10, 3

    # ========== Part 1: x1[i] += dot(A[i,:], y_1) ==========
    xor rax, rax          # rax = i = 0

.Lp1_outer:
    vxorps ymm0, ymm0, ymm0   # accumulator = 0
    mov rcx, r15              # rcx = &y_1[0]
    mov r11, r12              # r11 = n (remaining elements)
    lea rdx, [r9 + rax*r10]   # rdx = &A[i*n] (start of row i)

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
    vmovsd xmm1, [rdx]
    vmulsd xmm1, xmm1, [rcx]
    vaddsd xmm0, xmm0, xmm1
    add rdx, 8
    add rcx, 8
    dec r11
    jne .Lp1_scalar_loop

.Lp1_horiz:
    vextractf128 xmm1, ymm0, 1
    vaddpd xmm0, xmm0, xmm1
    vshufpd xmm1, xmm0, xmm0, 1
    vaddsd xmm0, xmm0, xmm1
    vaddsd xmm0, [r13 + rax*8], xmm0
    vmovsd [r13 + rax*8], xmm0

    inc rax
    cmp rax, r12
    jb .Lp1_outer

    # ========== Part 2: x2 += A^T * y_2 ==========
    # Rewritten: for each row k, x2 += y_2[k] * A[k,:]
    xor rax, rax          # rax = k = 0

.Lp2_outer:
    lea rdx, [r9 + rax*r10]       # rdx = &A[k*n]
    mov rcx, r14                  # rcx = &x2[0]
    mov r11, r12                  # r11 = n
    vbroadcastsd ymm1, [rbx + rax*8]  # ymm1 = [y2[k]]*4

.Lp2_inner_vec:
    cmp r11, 4
    jb .Lp2_inner_scalar
    vmovupd ymm2, [rcx]           # x2[i..i+3]
    vmovupd ymm3, [rdx]           # A[k*n+i..k*n+i+3]
    vmulpd ymm3, ymm3, ymm1       # A[k,:] * y2[k]
    vaddpd ymm2, ymm2, ymm3       # x2 + product
    vmovupd [rcx], ymm2
    add rcx, 32
    add rdx, 32
    sub r11, 4
    jmp .Lp2_inner_vec

.Lp2_inner_scalar:
    test r11, r11
    je .Lp2_next_row
.Lp2_inner_scalar_loop:
    vmovsd xmm2, [rcx]
    vmovsd xmm3, [rdx]
    vmulsd xmm3, xmm3, xmm1
    vaddsd xmm2, xmm2, xmm3
    vmovsd [rcx], xmm2
    add rcx, 8
    add rdx, 8
    dec r11
    jne .Lp2_inner_scalar_loop

.Lp2_next_row:
    inc rax
    cmp rax, r12
    jb .Lp2_outer

    vzeroupper
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.size mvt, .-mvt
