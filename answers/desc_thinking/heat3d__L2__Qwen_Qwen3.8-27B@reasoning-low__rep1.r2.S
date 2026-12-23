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
        lea r14(SRC), rax
        add r13, rax
        add $8, rax
        lea r14(DST), rcx
        add r13, rcx
        add $8, rcx
        mov r10, r11
    .Li_\@:
        mov r9, r11
    .Lj_\@:
        mov r8, r11
    .Lk_\@:
        movsd (rax), xmm0
        movsd 8(rax), xmm1
        movsd -8(rax), xmm2
        movsd r13(rax), xmm3
        movsd -r13(rax), xmm4
        movsd r14(rax), xmm5
        movsd -r14(rax), xmm6
        addsd xmm2, xmm1
        addsd xmm4, xmm3
        addsd xmm6, xmm5
        addsd xmm3, xmm1
        addsd xmm5, xmm1
        addsd xmm0, xmm1
        addsd xmm0, xmm1
        mulsd .LC0, xmm1
        movsd xmm1, (rcx)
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

    # r12 = tsteps, rbx = A, r15 = B, r11 = n
    mov r12, rdi
    mov rbx, rdx
    mov r15, rcx
    mov r11, rsi

    # r13 = n*8 (byte stride for j-direction)
    mov r13, rsi
    shl $3, r13

    # r14 = n*n*8 (byte stride for i-direction)
    imul r13, rsi         # rsi = n * (n*8) = n^2*8
    mov r14, rsi

    # r11 = n-2 (count of interior points per dimension)
    lea -2(r11), r11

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
