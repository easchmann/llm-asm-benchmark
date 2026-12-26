    .file "heat3d.S"
    .text
    .code64
    .globl heat3d
    .type heat3d, @function

    .section .rodata
    .align 8
.LC0:
    .double 0.125

    .section .text
    .align 16

    .macro pass SRC, DST
        lea rax, [SRC + r14]
        add r13, rax
        add $8, rax
        lea rcx, [DST + r14]
        add r13, rcx
        add $8, rcx
        mov r10, r11
    .Li_\@:
        mov r9, r11
    .Lj_\@:
        mov r8, r11
    .Lk_\@:
        movsd xmm0, [rax]
        movsd xmm1, [rax+8]
        movsd xmm2, [rax-8]
        movsd xmm3, [rax+r13]
        movsd xmm4, [rax-r13]
        movsd xmm5, [rax+r14]
        movsd xmm6, [rax-r14]
        addsd xmm1, xmm2
        addsd xmm3, xmm4
        addsd xmm5, xmm6
        addsd xmm1, xmm3
        addsd xmm1, xmm5
        addsd xmm1, xmm0
        addsd xmm1, xmm0
        mulsd xmm1, [.LC0]
        movsd [rcx], xmm1
        add $8, rax
        add $8, rcx
        dec r8
        jnz .Lk_\@
        add $16, rax
        add $16, rcx
        dec r9
        jnz .Lj_\@
        add r13, rax
        add r13, rax
        add r13, rcx
        add r13, rcx
        dec r10
        jnz .Li_\@
    .endm

heat3d:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15

    # r12 = tsteps, rbx = A, r15 = B
    mov r12, rdi
    mov rbx, rdx
    mov r15, rcx

    # r13 = n*8 (byte stride for j-direction)
    mov r13, rsi
    shl $3, r13

    # r14 = n*n*8 (byte stride for i-direction)
    mov r14, rsi
    imul rsi, r14
    shl $3, r14

    # r11 = n-2 (count of interior points per dimension)
    lea r11, [rsi - 2]

    test r12, r12
    jle .Ldone

.Ltstep:
    # Pass 1: compute B from A
    pass rbx, r15
    # Pass 2: compute A from B
    pass r15, rbx
    dec r12
    jnz .Ltstep

.Ldone:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

    .size heat3d, .-heat3d
