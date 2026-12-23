.text
.globl trmm
.type trmm, @function

trmm:
    push %rbx
    push %r12
    push %r13
    push %r14

    mov %rdi, %r14          # r14 = m
    mov %rsi, %r13          # r13 = n
    mov %rdx, %rbx          # rbx = A
    mov %rcx, %r12          # r12 = B
                            # xmm0 = alpha

    xor %r8, %r8            # i = 0
.Louter:
    mov %r13, %rax
    imul %r8, %rax          # rax = i * n
    lea (%r12, %rax, 8), %r10   # r10 = &B[i][0]

    xor %r9, %r9            # j = 0
.Linner:
    movsd (%r10, %r9, 8), %xmm1   # xmm1 = B[i][j]

    lea 1(%r8), %r11        # k = i + 1
.Lkloop:
    cmp %r14, %r11
    jge .Lkend

    # a = A[k*m + i]
    mov %r11, %rax
    imul %r14, %rax
    add %r8, %rax
    movsd (%rbx, %rax, 8), %xmm2

    # b = B[k*n + j]
    mov %r11, %rax
    imul %r13, %rax
    add %r9, %rax
    movsd (%r12, %rax, 8), %xmm3

    # xmm1 += a * b
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1

    inc %r11
    jmp .Lkloop
.Lkend:
    # B[i][j] = alpha * sum
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%r10, %r9, 8)

    inc %r9
    cmp %r13, %r9
    jb .Linner

    inc %r8
    cmp %r14, %r8
    jb .Louter

    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size trmm, .-trmm
