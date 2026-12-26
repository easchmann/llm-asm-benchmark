.text
.globl scal
.type scal, @function

scal:
    # rdi = n, rsi = x, xmm0 = a
    # Broadcast scalar a to all 4 lanes of ymm0
    vbroadcastsd ymm0, xmm0

    # rax = n & -4 (last index of vector loop, exclusive)
    mov rax, rdi
    and rax, -4

    # rcx = element index i
    xor rcx, rcx

    # Vector loop: process 4 doubles per iteration
    test rax, rax
    jz .L_scalar

.L_vector:
    vmovupd ymm1, (%rsi, %rcx, 8)
    vmulpd  ymm1, ymm1, ymm0
    vmovupd (%rsi, %rcx, 8), ymm1
    add rcx, 4
    cmp rcx, rax
    jb .L_vector

# Scalar tail: process remaining 0-3 elements
.L_scalar:
    cmp rcx, rdi
    jge .L_done

.L_scalar_loop:
    vmovsd xmm1, (%rsi, %rcx, 8)
    vmulsd xmm1, xmm1, xmm0
    vmovsd (%rsi, %rcx, 8), xmm1
    inc rcx
    cmp rcx, rdi
    jb .L_scalar_loop

.L_done:
    vzeroupper
    ret

.size scal, .-scal
