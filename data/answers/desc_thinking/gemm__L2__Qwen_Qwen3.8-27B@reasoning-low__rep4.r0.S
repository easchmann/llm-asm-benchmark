.text
.globl gemm
.type gemm, @function

gemm:
    push r15
    push r14
    push r13
    push r12
    sub rsp, 16

    # Save arguments to callee-saved registers
    mov r14, rdi         # r14 = ni
    mov r15, rsi         # r15 = nj
    mov r11, rdx         # r11 = nk
    mov r12, rcx         # r12 = C
    mov r13, r8          # r13 = A
    mov r10, r9          # r10 = B

    # Store alpha (xmm0) and beta (xmm1) on stack for broadcasting
    movsd [rsp], xmm0
    movsd [rsp+8], xmm1
    vbroadcastsd ymm2, [rsp]       # ymm2 = alpha (broadcast)
    vbroadcastsd ymm3, [rsp+8]     # ymm3 = beta (broadcast)

    # i = 0
    xor rax, rax
.Li_loop:
    # rdi = &A[i][0] = A + i * nk * 8
    mov rsi, rax
    imul rsi, r11
    lea rdi, [r13 + rsi*8]

    # r8 = &C[i][0] = C + i * nj * 8
    mov rsi, rax
    imul rsi, r15
    lea r8, [r12 + rsi*8]

    # j_block = 0
    xor rsi, rsi
.Lj_loop:
    # Check if at least 4 elements remain in this row
    mov rdx, r15
    sub rdx, rsi
    cmp rdx, 4
    jb .Lj_scalar

    # Vectorized: process 4 columns at once
    vpxor ymm0, ymm0, ymm0         # accumulator = 0

    mov rcx, rdi                    # rcx = &A[i][0]
    lea r9, [r10 + rsi*8]          # r9 = &B[0][rsi]

    mov rdx, r11
.Lk_loop:
    vbroadcastsd ymm4, [rcx]       # ymm4 = A[i][k] (broadcast to 4 lanes)
    vmulpd ymm5, [r9], ymm4        # ymm5 = B[k][j..j+3] * A[i][k]
    vaddpd ymm0, ymm0, ymm5        # accumulate

    add rcx, 8                     # A pointer advance
    lea r9, [r9 + r15*8]           # B pointer advance by nj*8

    dec rdx
    jnz .Lk_loop

    # C[i][j..j+3] = alpha * acc + beta * C[i][j..j+3]
    vmulpd ymm5, ymm0, ymm2        # ymm5 = alpha * acc
    vmovupd ymm4, [r8 + rsi*8]     # ymm4 = C[i][j..j+3]
    vmulpd ymm4, ymm4, ymm3        # ymm4 = beta * C
    vaddpd ymm5, ymm5, ymm4        # ymm5 = alpha*acc + beta*C
    vmovupd [r8 + rsi*8], ymm5     # store result

    add rsi, 4
    jmp .Lj_loop

.Lj_scalar:
    # Handle remaining columns (0 to 3) with scalar SSE
    cmp rsi, r15
    je .Lj_done
.Lj_scalar_loop:
    xorpd xmm4, xmm4               # scalar accumulator = 0

    mov rcx, rdi                   # rcx = &A[i][0]
    lea r9, [r10 + rsi*8]         # r9 = &B[0][rsi]

    mov rdx, r11
.Lk_scalar:
    movsd xmm5, [r9]
    mulsd xmm5, [rcx]
    addsd xmm4, xmm5
    add rcx, 8
    lea r9, [r9 + r15*8]
    dec rdx
    jnz .Lk_scalar

    # C[i][rsi] = alpha * acc + beta * C[i][rsi]
    mulsd xmm4, xmm0              # xmm4 = alpha * acc
    movsd xmm5, [r8 + rsi*8]
    mulsd xmm5, xmm1              # xmm5 = beta * C[i][rsi]
    addsd xmm4, xmm5
    movsd [r8 + rsi*8], xmm4

    add rsi, 1
    cmp rsi, r15
    jb .Lj_scalar_loop

.Lj_done:
    inc rax
    cmp rax, r14
    jb .Li_loop

    # Epilogue
    add rsp, 16
    pop r12
    pop r13
    pop r14
    pop r15
    ret

.size gemm, .-gemm
