    .code64

    .section .rodata
    .align 32
.Lconst_0_2:
    .quad 0x3FC999999999999A
    .quad 0x3FC999999999999A
    .quad 0x3FC999999999999A
    .quad 0x3FC999999999999A
    .quad 0x3FC999999999999A
    .quad 0x3FC999999999999A
    .quad 0x3FC999999999999A
    .quad 0x3FC999999999999A
    .align 8
.Lconst_0_2s:
    .quad 0x3FC999999999999A

    .text
    .globl jacobi2d
    .type jacobi2d, @function

jacobi2d:
    push rbx
    push r12
    push r13
    push r14
    push r15
    push rbp

    mov r12, rdi              # tsteps
    mov r13, rsi              # n
    mov r14, rdx              # A
    mov r15, rcx              # B

    # r11 = n - 2 (number of interior columns per row)
    lea r11, [r13 - 2]

    # r10 = (n-2) / 8 (full AVX iterations per row)
    mov r10, r11
    shr r10, 3

    # r9 = (n-2) % 8 (scalar remainder per row)
    mov r9, r11
    and r9, 7

    # rdx = n * 8 (row stride in bytes)
    mov rdx, r13
    shl rdx, 3

    # Pre-load 0.2 constant into ymm5 for vector multiply
    vmovupd ymm5, [rel .Lconst_0_2]

.Louter:
    test r12, r12
    jle .Ldone

    # ========== Pass 1: B = 0.2 * (A[i,j]+A[i,j-1]+A[i,j+1]+A[i+1,j]+A[i-1,j]) ==========
    # Initialize pointers for row i=1
    lea rsi, [r14 + rdx + 8]        # &A[1*n + 1]  (center)
    lea rdi, [r14 + 8]              # &A[0*n + 1]  (above)
    lea rbx, [r14 + rdx*2 + 8]      # &A[2*n + 1]  (below)
    lea rbp, [r15 + rdx + 8]        # &B[1*n + 1]  (output)
    mov rax, 1

.Lb_row:
    cmp rax, r11
    jg .La_setup

    mov rcx, r10
.Lb_vec:
    test rcx, rcx
    jz .Lb_scalar
    dec rcx

    vmovupd ymm0, [rsi]             # A[i][j  ..j+7]
    vmovupd ymm1, [rsi - 8]         # A[i][j-1..j+6]
    vmovupd ymm2, [rsi + 8]         # A[i][j+1..j+8]
    vmovupd ymm3, [rdi]             # A[i-1][j..j+7]
    vmovupd ymm4, [rbx]             # A[i+1][j..j+7]

    vaddpd ymm0, ymm0, ymm1
    vaddpd ymm0, ymm0, ymm2
    vaddpd ymm0, ymm0, ymm3
    vaddpd ymm0, ymm0, ymm4
    vmulpd ymm0, ymm0, ymm5
    vmovupd [rbp], ymm0

    add rsi, 64
    add rdi, 64
    add rbx, 64
    add rbp, 64
    jmp .Lb_vec

.Lb_scalar:
    mov rcx, r9
.Lb_scalar_loop:
    test rcx, rcx
    jz .Lb_advance

    movsd xmm0, [rsi]
    addsd xmm0, [rsi - 8]
    addsd xmm0, [rsi + 8]
    addsd xmm0, [rdi]
    addsd xmm0, [rbx]
    mulsd xmm0, [rel .Lconst_0_2s]
    movsd [rbp], xmm0

    add rsi, 8
    add rdi, 8
    add rbx, 8
    add rbp, 8
    dec rcx
    jmp .Lb_scalar_loop

.Lb_advance:
    inc rax
    add rsi, rdx
    add rdi, rdx
    add rbx, rdx
    add rbp, rdx
    jmp .Lb_row

    # ========== Pass 2: A = 0.2 * (B[i,j]+B[i,j-1]+B[i,j+1]+B[i+1,j]+B[i-1,j]) ==========
.La_setup:
    # Initialize pointers for row i=1
    lea rsi, [r15 + rdx + 8]        # &B[1*n + 1]  (center)
    lea rdi, [r15 + 8]              # &B[0*n + 1]  (above)
    lea rbx, [r15 + rdx*2 + 8]      # &B[2*n + 1]  (below)
    lea rbp, [r14 + rdx + 8]        # &A[1*n + 1]  (output)
    mov rax, 1

.La_row:
    cmp rax, r11
    jg .Lnext_step

    mov rcx, r10
.La_vec:
    test rcx, rcx
    jz .La_scalar
    dec rcx

    vmovupd ymm0, [rsi]             # B[i][j  ..j+7]
    vmovupd ymm1, [rsi - 8]         # B[i][j-1..j+6]
    vmovupd ymm2, [rsi + 8]         # B[i][j+1..j+8]
    vmovupd ymm3, [rdi]             # B[i-1][j..j+7]
    vmovupd ymm4, [rbx]             # B[i+1][j..j+7]

    vaddpd ymm0, ymm0, ymm1
    vaddpd ymm0, ymm0, ymm2
    vaddpd ymm0, ymm0, ymm3
    vaddpd ymm0, ymm0, ymm4
    vmulpd ymm0, ymm0, ymm5
    vmovupd [rbp], ymm0

    add rsi, 64
    add rdi, 64
    add rbx, 64
    add rbp, 64
    jmp .La_vec

.La_scalar:
    mov rcx, r9
.La_scalar_loop:
    test rcx, rcx
    jz .La_advance

    movsd xmm0, [rsi]
    addsd xmm0, [rsi - 8]
    addsd xmm0, [rsi + 8]
    addsd xmm0, [rdi]
    addsd xmm0, [rbx]
    mulsd xmm0, [rel .Lconst_0_2s]
    movsd [rbp], xmm0

    add rsi, 8
    add rdi, 8
    add rbx, 8
    add rbp, 8
    dec rcx
    jmp .La_scalar_loop

.La_advance:
    inc rax
    add rsi, rdx
    add rdi, rdx
    add rbx, rdx
    add rbp, rdx
    jmp .La_row

.Lnext_step:
    dec r12
    jmp .Louter

.Ldone:
    vzeroupper
    pop rbp
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

    .size jacobi2d, .-jacobi2d
