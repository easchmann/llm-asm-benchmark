    .section .rodata
    .align 8
c0125:
    .double 0.125
c025:
    .double 0.25

    .text
    .globl heat3d
    .type heat3d,@function

heat3d:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r14        # tsteps
    mov %rsi, %r15        # n
    mov %rdx, %r12        # A
    mov %rcx, %r13        # B

    # stride_i = n*n*8
    mov %r15, %r11
    imul %r15, %r11
    shl $3, %r11

    # stride_j = n*8
    mov %r15, %r10
    shl $3, %r10

    # nm2 = n-2  (inclusive upper bound for interior indices)
    lea -2(%r15), %rbx

.Ltstep_loop:
    test %r14, %r14
    jle .Ldone

    # ---------------- pass 1 : A -> B ----------------
    mov $1, %rsi                 # i = 1
.Li1:
    cmp %rbx, %rsi
    jg .Li1_end
    mov $1, %rdi                 # j = 1
.Lj1:
    cmp %rbx, %rdi
    jg .Lj1_end

    mov %rsi, %rax
    imul %r15, %rax
    add %rdi, %rax
    imul %r15, %rax
    inc %rax
    shl $3, %rax
    mov %rax, %rbp                # rbp = byte offset of (i,j,1)
    add %r12, %rax                 # rax = p0 = A + offset
    lea (%r13,%rbp), %r8           # r8  = dstp = B + offset

    mov $1, %rdx                   # k = 1
.Lk1:
    cmp %rbx, %rdx
    jg .Lk1_end

    movsd (%rax), %xmm0
    lea (%rax,%r11), %rbp
    movsd (%rbp), %xmm1
    mov %rax, %rbp
    sub %r11, %rbp
    addsd (%rbp), %xmm1
    lea (%rax,%r10), %rbp
    addsd (%rbp), %xmm1
    mov %rax, %rbp
    sub %r10, %rbp
    addsd (%rbp), %xmm1
    movsd 8(%rax), %xmm2
    addsd %xmm2, %xmm1
    movsd -8(%rax), %xmm2
    addsd %xmm2, %xmm1
    mulsd c0125(%rip), %xmm1
    mulsd c025(%rip), %xmm0
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r8)

    add $8, %rax
    add $8, %r8
    inc %rdx
    jmp .Lk1
.Lk1_end:

    inc %rdi
    jmp .Lj1
.Lj1_end:

    inc %rsi
    jmp .Li1
.Li1_end:

    # ---------------- pass 2 : B -> A ----------------
    mov $1, %rsi                 # i = 1
.Li2:
    cmp %rbx, %rsi
    jg .Li2_end
    mov $1, %rdi                 # j = 1
.Lj2:
    cmp %rbx, %rdi
    jg .Lj2_end

    mov %rsi, %rax
    imul %r15, %rax
    add %rdi, %rax
    imul %r15, %rax
    inc %rax
    shl $3, %rax
    mov %rax, %rbp                # rbp = byte offset of (i,j,1)
    add %r13, %rax                 # rax = p0 = B + offset
    lea (%r12,%rbp), %r8           # r8  = dstp = A + offset

    mov $1, %rdx                   # k = 1
.Lk2:
    cmp %rbx, %rdx
    jg .Lk2_end

    movsd (%rax), %xmm0
    lea (%rax,%r11), %rbp
    movsd (%rbp), %xmm1
    mov %rax, %rbp
    sub %r11, %rbp
    addsd (%rbp), %xmm1
    lea (%rax,%r10), %rbp
    addsd (%rbp), %xmm1
    mov %rax, %rbp
    sub %r10, %rbp
    addsd (%rbp), %xmm1
    movsd 8(%rax), %xmm2
    addsd %xmm2, %xmm1
    movsd -8(%rax), %xmm2
    addsd %xmm2, %xmm1
    mulsd c0125(%rip), %xmm1
    mulsd c025(%rip), %xmm0
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r8)

    add $8, %rax
    add $8, %r8
    inc %rdx
    jmp .Lk2
.Lk2_end:

    inc %rdi
    jmp .Lj2
.Lj2_end:

    inc %rsi
    jmp .Li2
.Li2_end:

    dec %r14
    jmp .Ltstep_loop

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size heat3d, .-heat3d
