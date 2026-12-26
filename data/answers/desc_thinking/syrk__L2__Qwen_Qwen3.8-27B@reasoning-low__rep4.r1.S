    .globl syrk
    .text

syrk:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15

    mov r12, rdi      # r12 = n
    mov r13, rsi      # r13 = m
    mov r14, rdx      # r14 = C
    mov rbx, rcx      # rbx = A
    # xmm0 = alpha, xmm1 = beta (preserved)

    xor r15, r15      # i = 0
.loop_i:
    # rax = &A[i][0] = A + i*m*8
    mov rax, r15
    imul rax, r13
    shl rax, 3
    lea rax, [rbx + rax]

    # rdx = &C[i][0] = C + i*n*8
    mov rdx, r15
    imul rdx, r12
    shl rdx, 3
    lea rdx, [r14 + rdx]

    xor r8, r8        # j = 0
.loop_j:
    # r9 = &A[j][0] = A + j*m*8
    mov r9, r8
    imul r9, r13
    shl r9, 3
    lea r9, [rbx + r9]

    # Compute dot = sum_{k=0}^{m-1} A[i][k] * A[j][k]
    vxorpd ymm2, ymm2, ymm2
    vxorpd ymm5, ymm5, ymm5
    mov rcx, rax      # rcx = &A[i][k]
    mov r10, r9       # r10 = &A[j][k]

    # Main loop: 16 elements per iteration (two 256-bit FMA groups)
    mov r11, r13
    shr r11, 4
.vloop:
    vmovupd ymm3, (rcx)
    vmovupd ymm4, (r10)
    vmulpd ymm3, ymm3, ymm4
    vaddpd ymm2, ymm2, ymm3
    add rcx, 64
    add r10, 64

    vmovupd ymm3, (rcx)
    vmovupd ymm4, (r10)
    vmulpd ymm3, ymm3, ymm4
    vaddpd ymm5, ymm5, ymm3
    add rcx, 64
    add r10, 64

    dec r11
    jnz .vloop
    vaddpd ymm2, ymm2, ymm5

    # Tail: handle m % 16 remaining elements
    mov r11, r13
    and r11, 15
    test r11, r11
    jz .reduce
    cmp r11, 8
    jb .scalar_tail
    vmovupd ymm3, (rcx)
    vmovupd ymm4, (r10)
    vmulpd ymm3, ymm3, ymm4
    vaddpd ymm2, ymm2, ymm3
    add rcx, 64
    add r10, 64
    sub r11, 8
.scalar_tail:
    test r11, r11
    jz .reduce
.tail_loop:
    movsd xmm3, (rcx)
    mulsd xmm3, (r10)
    addsd ymm2, xmm3
    add rcx, 8
    add r10, 8
    dec r11
    jnz .tail_loop

.reduce:
    # Horizontal sum of 8 doubles in ymm2 -> xmm4
    vextractf128 xmm3, ymm2, 1
    vextractf128 xmm4, ymm2, 0
    vaddpd xmm4, xmm4, xmm3
    movhpd xmm3, xmm4
    vaddpd xmm4, xmm4, xmm3
    movhpd xmm3, xmm4
    addsd xmm4, xmm3

    # C[i][j] = alpha * dot + beta * C[i][j]
    mov r11, r8
    shl r11, 3
    lea r11, [rdx + r11]     # r11 = &C[i][j]
    movsd xmm5, (r11)
    mulsd xmm5, xmm1          # xmm5 = C[i][j] * beta
    mulsd xmm4, xmm0          # xmm4 = dot * alpha
    addsd xmm5, xmm5, xmm4    # xmm5 = beta*C + alpha*dot
    movsd (r11), xmm5

    inc r8
    cmp r8, r15
    jle .loop_j

    inc r15
    cmp r15, r12
    jl .loop_i

    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
