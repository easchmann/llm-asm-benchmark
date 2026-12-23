    .text
    .globl jacobi2d
    .type jacobi2d, @function
    .size jacobi2d, .-jacobi2d

jacobi2d:
    push rbx
    push r12
    push r13
    push r14
    push r15

    mov r12, rsi          # r12 = n
    mov r13, rdx          # r13 = A
    mov r14, rcx          # r14 = B
    mov r15, rdi          # r15 = tsteps

    movsd xmm0, .Lconst_0.2

.Louter:
    ; ===== Pass 1: A -> B =====
    mov rax, r12
    sal rax, 3              # rax = n*8
    lea r10, [r13 + rax]   # r10 = &A[1][0]
    lea r11, [r14 + rax]   # r11 = &B[1][0]

    mov rbx, r12
    sub rbx, 2              # rbx = n-2 (row loop count)

.Li1:
    mov rax, r12
    sal rax, 3              # rax = n*8

    mov r8, r10
    sub r8, rax
    add r8, 8               # r8  = &A[i-1][1]

    mov r9, r10             # r9  = &A[i][0]

    lea rdi, [r10 + 8]      # rdi = &A[i][1]
    lea rcx, [r10 + 16]     # rcx = &A[i][2]

    mov rsi, r10
    add rsi, rax
    add rsi, 8              # rsi = &A[i+1][1]

    lea rax, [r11 + 8]      # rax = &B[i][1]

    mov rdx, r12
    sub rdx, 2              # rdx = n-2 (col loop count)
.Lj1:
    movsd xmm1, (r8)        # A[i-1][j]
    movsd xmm2, (r9)        # A[i][j-1]
    movsd xmm3, (rdi)       # A[i][j]
    movsd xmm4, (rcx)       # A[i][j+1]
    movsd xmm5, (rsi)       # A[i+1][j]

    addsd xmm1, xmm2
    addsd xmm1, xmm3
    addsd xmm1, xmm4
    addsd xmm1, xmm5
    mulsd xmm1, xmm0        # * 0.2
    movsd (rax), xmm1       # B[i][j] = ...

    add r8, 8
    add r9, 8
    add rdi, 8
    add rcx, 8
    add rsi, 8
    add rax, 8

    dec rdx
    jnz .Lj1

    mov rax, r12
    sal rax, 3
    add r10, rax            # advance to next row
    add r11, rax

    dec rbx
    jnz .Li1

    ; ===== Pass 2: B -> A =====
    mov rax, r12
    sal rax, 3
    lea r10, [r14 + rax]   # r10 = &B[1][0]
    lea r11, [r13 + rax]   # r11 = &A[1][0]

    mov rbx, r12
    sub rbx, 2

.Li2:
    mov rax, r12
    sal rax, 3

    mov r8, r10
    sub r8, rax
    add r8, 8               # r8  = &B[i-1][1]

    mov r9, r10             # r9  = &B[i][0]

    lea rdi, [r10 + 8]      # rdi = &B[i][1]
    lea rcx, [r10 + 16]     # rcx = &B[i][2]

    mov rsi, r10
    add rsi, rax
    add rsi, 8              # rsi = &B[i+1][1]

    lea rax, [r11 + 8]      # rax = &A[i][1]

    mov rdx, r12
    sub rdx, 2
.Lj2:
    movsd xmm1, (r8)        # B[i-1][j]
    movsd xmm2, (r9)        # B[i][j-1]
    movsd xmm3, (rdi)       # B[i][j]
    movsd xmm4, (rcx)       # B[i][j+1]
    movsd xmm5, (rsi)       # B[i+1][j]

    addsd xmm1, xmm2
    addsd xmm1, xmm3
    addsd xmm1, xmm4
    addsd xmm1, xmm5
    mulsd xmm1, xmm0        # * 0.2
    movsd (rax), xmm1       # A[i][j] = ...

    add r8, 8
    add r9, 8
    add rdi, 8
    add rcx, 8
    add rsi, 8
    add rax, 8

    dec rdx
    jnz .Lj2

    mov rax, r12
    sal rax, 3
    add r10, rax
    add r11, rax

    dec rbx
    jnz .Li2

    dec r15
    jnz .Louter

    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

    .section .rodata
    .align 8
.Lconst_0.2:
    .double 0.2
