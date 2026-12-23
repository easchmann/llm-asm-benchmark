.section .rodata
.LC0: .double 0.25
.LC1: .double 0.125

.text
.globl heat3d
.type heat3d, @function
heat3d:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12        # tsteps
    mov %rsi, %r13        # n
    mov %rdx, %r14        # A
    mov %rcx, %r15        # B

    # r10 = stride_j = n*8
    mov %r13, %rax
    shl $3, %rax
    mov %rax, %r10

    # r11 = stride_i = n*n*8
    mov %r13, %rax
    imul %r13, %rax
    shl $3, %rax
    mov %rax, %r11

    # step loop
    xor %ebx, %ebx
step_loop:
    cmp %r12, %rbx
    jge end_step_loop

    # ---------- Pass 1: A -> B ----------
    movsd .LC0(%rip), %xmm8
    movsd .LC1(%rip), %xmm9

    mov %r13, %rax
    sub $2, %rax
    mov %rax, %r8          # r8 = n-2

    mov $1, %rdi           # i = 1
i_loop_ab:
    cmp %r8, %rdi
    jg i_end_ab

    mov %rdi, %rax
    imul %r11, %rax        # i * stride_i
    mov %r14, %rbp
    add %rax, %rbp         # rbp = A + i*stride_i
    mov %r15, %rcx
    add %rax, %rcx         # rcx = B + i*stride_i

    mov $1, %rsi           # j = 1
j_loop_ab:
    cmp %r8, %rsi
    jg j_end_ab

    mov %rsi, %rax
    imul %r10, %rax        # j * stride_j
    mov %rbp, %rdx
    add %rax, %rdx         # rdx = src_base (A[i][j])
    mov %rcx, %r9
    add %rax, %r9          # r9  = dst_base (B[i][j])

    mov $1, %rax           # k = 1
k_loop_ab:
    cmp %r8, %rax
    jg k_end_ab

    movsd (%rdx,%rax,8), %xmm0          # cur
    movsd -0(%rdx,%rax,8,%r10), %xmm1   # i-1
    movsd 0(%rdx,%rax,8,%r10), %xmm2    # i+1
    movsd -0(%rdx,%rax,8,%r11), %xmm3   # j-1
    movsd 0(%rdx,%rax,8,%r11), %xmm4    # j+1
    movsd -8(%rdx,%rax,8), %xmm5        # k-1
    movsd 8(%rdx,%rax,8), %xmm6         # k+1

    xorpd %xmm7, %xmm7
    addsd %xmm1, %xmm7
    addsd %xmm2, %xmm7
    addsd %xmm3, %xmm7
    addsd %xmm4, %xmm7
    addsd %xmm5, %xmm7
    addsd %xmm6, %xmm7

    mulsd %xmm8, %xmm0    # 0.25 * cur
    mulsd %xmm9, %xmm7    # 0.125 * sum
    addsd %xmm7, %xmm0

    movsd %xmm0, (%r9,%rax,8)

    inc %rax
    jmp k_loop_ab
k_end_ab:
    inc %rsi
    jmp j_loop_ab
j_end_ab:
    inc %rdi
    jmp i_loop_ab
i_end_ab:

    # ---------- Pass 2: B -> A ----------
    movsd .LC0(%rip), %xmm8
    movsd .LC1(%rip), %xmm9

    mov %r13, %rax
    sub $2, %rax
    mov %rax, %r8

    mov $1, %rdi           # i = 1
i_loop_ba:
    cmp %r8, %rdi
    jg i_end_ba

    mov %rdi, %rax
    imul %r11, %rax
    mov %r15, %rbp         # src = B
    add %rax, %rbp
    mov %r14, %rcx         # dst = A
    add %rax, %rcx

    mov $1, %rsi           # j = 1
j_loop_ba:
    cmp %r8, %rsi
    jg j_end_ba

    mov %rsi, %rax
    imul %r10, %rax
    mov %rbp, %rdx
    add %rax, %rdx         # rdx = src_base (B[i][j])
    mov %rcx, %r9
    add %rax, %r9          # r9  = dst_base (A[i][j])

    mov $1, %rax           # k = 1
k_loop_ba:
    cmp %r8, %rax
    jg k_end_ba

    movsd (%rdx,%rax,8), %xmm0
    movsd -0(%rdx,%rax,8,%r10), %xmm1
    movsd 0(%rdx,%rax,8,%r10), %xmm2
    movsd -0(%rdx,%rax,8,%r11), %xmm3
    movsd 0(%rdx,%rax,8,%r11), %xmm4
    movsd -8(%rdx,%rax,8), %xmm5
    movsd 8(%rdx,%rax,8), %xmm6

    xorpd %xmm7, %xmm7
    addsd %xmm1, %xmm7
    addsd %xmm2, %xmm7
    addsd %xmm3, %xmm7
    addsd %xmm4, %xmm7
    addsd %xmm5, %xmm7
    addsd %xmm6, %xmm7

    mulsd %xmm8, %xmm0
    mulsd %xmm9, %xmm7
    addsd %xmm7, %xmm0

    movsd %xmm0, (%r9,%rax,8)

    inc %rax
    jmp k_loop_ba
k_end_ba:
    inc %rsi
    jmp j_loop_ba
j_end_ba:
    inc %rdi
    jmp i_loop_ba
i_end_ba:

    inc %rbx
    jmp step_loop
end_step_loop:

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
.size heat3d, .-heat3d
