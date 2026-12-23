    .text
    .globl scal
    .type scal, @function

scal:
    # System V AMD64: rdi=n, rsi=x, xmm0=a

    # Broadcast scalar a to all 4 lanes of ymm0
    vmovddup ymm0, xmm0

    # rax = n & ~3 (number of elements in vector part)
    mov rax, rdi
    and rax, -4

    # i = 0
    xor rcx, rcx

    # Vector part: 4 doubles per iteration
    # Only run if rax != 0 (i.e., n >= 4)
    test rax, rax
    jz .Ltail_start

.Lvec_loop:
    # byte offset = 8 * rcx
    mov r8, rcx
    sal r8, 3
    lea r9, [rsi + r8]

    vmovupd ymm1, [r9]
    vmulpd  ymm1, ymm1, ymm0
    vmovupd [r9], ymm1

    add rcx, 4
    cmp rcx, rax
    jb .Lvec_loop

.Ltail_start:
    # Scalar tail: process remaining elements from rcx to n-1
    cmp rcx, rdi
    jge .Ldone

.Ltail_loop:
    mov r8, rcx
    sal r8, 3
    lea r9, [rsi + r8]

    movsd xmm1, [r9]
    mulsd xmm1, xmm0
    movsd [r9], xmm1

    inc rcx
    cmp rcx, rdi
    jb .Ltail_loop

.Ldone:
    vzeroupper
    ret
