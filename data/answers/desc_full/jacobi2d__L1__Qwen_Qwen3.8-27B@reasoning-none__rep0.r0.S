    .section .text
    .globl jacobi2d
    .type jacobi2d, @function

jacobi2d:
    # void jacobi2d(long tsteps, long n, double *A, double *B)
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B

    cmp rdi, 0
    jle .Lend
    cmp rsi, 3
    jl .Lend

    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15

    mov r12, rdi          # r12 = tsteps counter
    mov r13, rsi          # r13 = n
    mov r14, rdx          # r14 = A base
    mov r15, rcx          # r15 = B base

    # stride = n * 8
    mov rbx, r13
    shl rbx, 3            # rbx = n*8

    # interior = n - 2
    mov rax, r13
    sub rax, 2            # rax = n-2 (interior size)

    # Load 0.2
    movsd .LC0, xmm0

.Ltstep:
    # Pass 1: B from A
    mov r11, 1            # i = 1
    cmp r11, rax
    jge .Lpass1_done

.Lpass1_i:
    # Row i in A: &A[i][0]
    mov rdi, r11
    imul rdi, r13         # i*n
    shl rdi, 3            # i*n*8
    lea rsi, [r14+rdi]   # rsi = &A[i][0]

    mov r10, 1            # j = 1
    cmp r10, rax
    jge .Lpass1_next_i

.Lpass1_j:
    # Offsets for j
    mov r8, r10
    shl r8, 3             # r8 = j*8

    # A[i][j] = rsi + r8
    lea r9, [rsi+r8]
    movsd xmm1, [r9]        # A[i][j]
    movsd xmm2, [r9-8]     # A[i][j-1]
    addsd xmm1, xmm2
    movsd xmm2, [r9+8]     # A[i][j+1]
    addsd xmm1, xmm2

    # A[i+1][j] = rsi + rbx + r8
    lea r9, [rsi+rbx+r8]
    movsd xmm2, [r9]
    addsd xmm1, xmm2

    # A[i-1][j] = rsi - rbx + r8
    lea r9, [rsi-rbx+r8]
    movsd xmm2, [r9]
    addsd xmm1, xmm2

    mulsd xmm0, xmm1      # 0.2 * sum

    # Store B[i][j]
    mov rdi, r11
    imul rdi, r13
    shl rdi, 3
    lea rdi, [r15+rdi+r8]  # &B[i][j]
    movsd [rdi], xmm0

    inc r10
    cmp r10, rax
    jle .Lpass1_j

.Lpass1_next_i:
    inc r11
    cmp r11, rax
    jle .Lpass1_i

.Lpass1_done:
    # Pass 2: A from B
    mov r11, 1
    cmp r11, rax
    jge .Lpass2_done

.Lpass2_i:
    mov rdi, r11
    imul rdi, r13
    shl rdi, 3
    lea rsi, [r15+rdi]   # rsi = &B[i][0]

    mov r10, 1
    cmp r10, rax
    jge .Lpass2_next_i

.Lpass2_j:
    mov r8, r10
    shl r8, 3

    lea r9, [rsi+r8]
    movsd xmm1, [r9]
    movsd xmm2, [r9-8]
    addsd xmm1, xmm2
    movsd xmm2, [r9+8]
    addsd xmm1, xmm2

    lea r9, [rsi+rbx+r8]
    movsd xmm2, [r9]
    addsd xmm1, xmm2

    lea r9, [rsi-rbx+r8]
    movsd xmm2, [r9]
    addsd xmm1, xmm2

    mulsd xmm0, xmm1

    # Store A[i][j]
    mov rdi, r11
    imul rdi, r13
    shl rdi, 3
    lea rdi, [r14+rdi+r8]
    movsd [rdi], xmm0

    inc r10
    cmp r10, rax
    jle .Lpass2_j

.Lpass2_next_i:
    inc r11
    cmp r11, rax
    jle .Lpass2_i

.Lpass2_done:
    dec r12
    jne .Ltstep

.Lend:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.LC0:
    .double 0.2
