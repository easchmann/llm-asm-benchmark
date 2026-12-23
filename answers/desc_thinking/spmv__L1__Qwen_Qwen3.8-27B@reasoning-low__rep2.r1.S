.code64
.globl spmv
.type spmv, @function
.text
spmv:
    push rbx
    push r12
    push r13
    push r14
    push r15
    push r10
    push r11

    mov r10, [rsp+64]   # y
    mov r11, rdi         # nrows
    mov r12, rdx         # rowptr
    mov r13, rcx         # col
    mov r14, r8          # val
    mov r15, r9          # x

    xor ebx, ebx         # i = 0

.row_loop:
    cmp rbx, r11
    jge .done

    mov rax, [r12 + rbx*8]       # start = rowptr[i]
    mov rcx, [r12 + rbx*8 + 8]   # end = rowptr[i+1]

    xorpd xmm0, xmm0
    xorpd xmm1, xmm1
    xorpd xmm2, xmm2
    xorpd xmm3, xmm3

    mov rsi, rax           # k = start
    sub rcx, rax           # n = count

    mov r9, rcx
    and r9, 3              # tail_count = n % 4
    shr rcx, 2             # n/4 = unrolled iterations
    jz .tail

.unrolled:
    mov rax, [r13 + rsi*8]
    mov r8, [r13 + rsi*8 + 8]
    mov rdx, [r13 + rsi*8 + 16]
    mov rdi, [r13 + rsi*8 + 24]

    movsd xmm4, [r15 + rax*8]
    movsd xmm5, [r15 + r8*8]
    movsd xmm6, [r15 + rdx*8]
    movsd xmm7, [r15 + rdi*8]

    movsd xmm8, [r14 + rsi*8]
    movsd xmm9, [r14 + rsi*8 + 8]
    movsd xmm10, [r14 + rsi*8 + 16]
    movsd xmm11, [r14 + rsi*8 + 24]

    mulsd xmm4, xmm8
    mulsd xmm5, xmm9
    mulsd xmm6, xmm10
    mulsd xmm7, xmm11

    addsd xmm0, xmm4
    addsd xmm1, xmm5
    addsd xmm2, xmm6
    addsd xmm3, xmm7

    add rsi, 4
    dec rcx
    jnz .unrolled

.tail:
    mov rdx, r9
    jz .inner_done

.tail_loop:
    mov rax, [r13 + rsi*8]
    movsd xmm4, [r15 + rax*8]
    movsd xmm5, [r14 + rsi*8]
    mulsd xmm4, xmm5
    addsd xmm0, xmm4

    inc rsi
    dec rdx
    jnz .tail_loop

.inner_done:
    addpd xmm0, xmm1
    addpd xmm2, xmm3
    addpd xmm0, xmm2
    movsd [r10 + rbx*8], xmm0

    inc rbx
    jmp .row_loop

.done:
    pop r11
    pop r10
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.size spmv, .-spmv
