    .section .text
    .globl bicg
    .type bicg, @function
bicg:
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
    # 7th arg r (double*) is passed on the stack

    push rbx
    push r12
    push r13
    push r14
    push r15

    mov r11, [rsp+48]        # r pointer (7th argument)

    # -------- zero s[0 .. m-1] --------
    vxorpd ymm0, ymm0, ymm0
    xor r10, r10
.zero_loop:
    mov rax, rdi
    sub rax, r10
    cmp rax, 4
    jl .zero_tail
    vmovupd [rcx + r10*8], ymm0
    add r10, 4
    jmp .zero_loop
.zero_tail:
    cmp r10, rdi
    jge .zero_done
    vmovsd [rcx + r10*8], xmm0
    inc r10
    jmp .zero_tail
.zero_done:

    # -------- main loop over rows i = 0 .. n-1 --------
    xor r12, r12              # i = 0
    mov r13, rdx               # row pointer = A
    mov r15, rdi
    shl r15, 3                  # row stride in bytes = m*8

.row_loop:
    cmp r12, rsi
    jge .finish

    vbroadcastsd ymm1, [r11 + r12*8]   # ri broadcast
    vxorpd ymm2, ymm2, ymm2              # qi vector accumulator
    vxorpd xmm8, xmm8, xmm8               # qi scalar (tail) accumulator

    xor r14, r14                           # j = 0
.col_loop:
    mov rax, rdi
    sub rax, r14
    cmp rax, 4
    jl .col_tail

    vmovupd ymm3, [r13 + r14*8]        # A[i][j..j+3]
    vmovupd ymm4, [r9 + r14*8]          # p[j..j+3]
    vmulpd ymm5, ymm3, ymm4
    vaddpd ymm2, ymm2, ymm5

    vmulpd ymm6, ymm3, ymm1
    vmovupd ymm7, [rcx + r14*8]
    vaddpd ymm7, ymm7, ymm6
    vmovupd [rcx + r14*8], ymm7

    add r14, 4
    jmp .col_loop

.col_tail:
    cmp r14, rdi
    jge .col_done

    vmovsd xmm3, [r13 + r14*8]
    vmovsd xmm4, [r9 + r14*8]
    vmulsd xmm5, xmm3, xmm4
    vaddsd xmm8, xmm8, xmm5

    vmovsd xmm9, [r11 + r12*8]
    vmulsd xmm6, xmm3, xmm9
    vmovsd xmm10, [rcx + r14*8]
    vaddsd xmm10, xmm10, xmm6
    vmovsd [rcx + r14*8], xmm10

    inc r14
    jmp .col_tail

.col_done:
    vextractf128 xmm0, ymm2, 1
    vaddpd xmm2, xmm2, xmm0
    vhaddpd xmm2, xmm2, xmm2
    vaddsd xmm2, xmm2, xmm8
    vmovsd [r8 + r12*8], xmm2

    add r13, r15
    inc r12
    jmp .row_loop

.finish:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

    .size bicg, .-bicg
