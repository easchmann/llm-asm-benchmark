    .text
    .globl heat3d
heat3d:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15

    mov r12, rdi          # tsteps
    mov r13, rsi          # n
    mov r14, rdx          # A
    mov r15, rcx          # B

    # compute strides
    mov rax, r13
    imul rax, r13
    mov rbx, rax          # n2 = n*n
    shl rax, 3
    mov rbp, rax          # i_stride = n2 * 8
    mov rax, r13
    shl rax, 3
    mov r9, rax           # j_stride = n * 8

    # constants
    movsd xmm8, .LC1(%rip)   # 6.0
    movsd xmm9, .LC0(%rip)   # 0.125

    # t step counter
    xor edi, edi
.Lt_loop:
    cmp rdi, r12
    jge .Lt_end

    # ---- Sub‑step 1: B = f(A) ----
    mov r11, 1              # i
.Li_loop1:
    lea rax, [r11+1]
    cmp rax, r13
    jge .Li_end1

    mov r10, 1              # j
.Lj_loop1:
    lea rax, [r10+1]
    cmp rax, r13
    jge .Lj_end1

    mov rdx, 1              # k
.Lk_loop1:
    lea rax, [rdx+1]
    cmp rax, r13
    jge .Lk_end1

    # offset = ((i*n + j)*n + k) * 8
    mov rax, r11
    imul rax, r13
    add rax, r10
    imul rax, r13
    add rax, rdx
    shl rax, 3

    movsd xmm0, [r14+rax]          # A[i][j][k]
    lea rcx, [rax+rbp]             # A[i+1][j][k]
    movsd xmm1, [r14+rcx]
    lea rcx, [rax-rbp]             # A[i-1][j][k]
    movsd xmm2, [r14+rcx]
    lea rcx, [rax+r9]              # A[i][j+1][k]
    movsd xmm3, [r14+rcx]
    lea rcx, [rax-r9]              # A[i][j-1][k]
    movsd xmm4, [r14+rcx]
    lea rcx, [rax+8]               # A[i][j][k+1]
    movsd xmm5, [r14+rcx]
    lea rcx, [rax-8]               # A[i][j][k-1]
    movsd xmm6, [r14+rcx]

    addsd xmm1, xmm2
    addsd xmm1, xmm3
    addsd xmm1, xmm4
    addsd xmm1, xmm5
    addsd xmm1, xmm6

    movsd xmm7, xmm0
    mulsd xmm7, xmm8               # 6*A

    subsd xmm1, xmm7               # (sum - 6*A)
    mulsd xmm1, xmm9               # * 0.125
    addsd xmm1, xmm0               # + A

    movsd [r15+rax], xmm1          # B[i][j][k] = result

    inc rdx
    jmp .Lk_loop1
.Lk_end1:
    inc r10
    jmp .Lj_loop1
.Lj_end1:
    inc r11
    jmp .Li_loop1
.Li_end1:

    # ---- Sub‑step 2: A = f(B) ----
    mov r11, 1
.Li_loop2:
    lea rax, [r11+1]
    cmp rax, r13
    jge .Li_end2

    mov r10, 1
.Lj_loop2:
    lea rax, [r10+1]
    cmp rax, r13
    jge .Lj_end2

    mov rdx, 1
.Lk_loop2:
    lea rax, [rdx+1]
    cmp rax, r13
    jge .Lk_end2

    mov rax, r11
    imul rax, r13
    add rax, r10
    imul rax, r13
    add rax, rdx
    shl rax, 3

    movsd xmm0, [r15+rax]          # B[i][j][k]
    lea rcx, [rax+rbp]
    movsd xmm1, [r15+rcx]          # B[i+1][j][k]
    lea rcx, [rax-rbp]
    movsd xmm2, [r15+rcx]          # B[i-1][j][k]
    lea rcx, [rax+r9]
    movsd xmm3, [r15+rcx]          # B[i][j+1][k]
    lea rcx, [rax-r9]
    movsd xmm4, [r15+rcx]          # B[i][j-1][k]
    lea rcx, [rax+8]
    movsd xmm5, [r15+rcx]          # B[i][j][k+1]
    lea rcx, [rax-8]
    movsd xmm6, [r15+rcx]          # B[i][j][k-1]

    addsd xmm1, xmm2
    addsd xmm1, xmm3
    addsd xmm1, xmm4
    addsd xmm1, xmm5
    addsd xmm1, xmm6

    movsd xmm7, xmm0
    mulsd xmm7, xmm8
    subsd xmm1, xmm7
    mulsd xmm1, xmm9
    addsd xmm1, xmm0

    movsd [r14+rax], xmm1          # A[i][j][k] = result

    inc rdx
    jmp .Lk_loop2
.Lk_end2:
    inc r10
    jmp .Lj_loop2
.Lj_end2:
    inc r11
    jmp .Li_loop2
.Li_end2:

    inc rdi
    jmp .Lt_loop
.Lt_end:

    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

    .section .rodata
.LC0: .double 0.125
.LC1: .double 6.0
