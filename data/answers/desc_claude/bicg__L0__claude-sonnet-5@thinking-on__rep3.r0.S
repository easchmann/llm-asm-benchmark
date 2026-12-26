.globl bicg
.text
bicg:
    push %rbx
    push %r12
    push %r13
    movq 32(%rsp), %r10        # r10 = pointer to r[] (7th arg, from stack)

    # s[j] = 0 for j in [0, m)
    xorpd %xmm0, %xmm0
    xorq  %r13, %r13
.Lzero_loop:
    cmpq %rdi, %r13
    jge  .Lzero_done
    movsd %xmm0, (%rcx,%r13,8)
    incq %r13
    jmp  .Lzero_loop
.Lzero_done:

    xorq %r11, %r11             # i = 0
.Louter_loop:
    cmpq %rsi, %r11
    jge  .Louter_done

    xorpd %xmm1, %xmm1          # q[i] accumulator
    movsd (%r10), %xmm2         # xmm2 = r[i]

    movq %rdx, %rax             # aptr = &A[i*m]
    movq %rcx, %rbx             # sptr = &s[0]
    movq %r9,  %r12             # pptr = &p[0]
    xorq %r13, %r13             # j = 0

.Linner_loop:
    cmpq %rdi, %r13
    jge  .Linner_done

    movsd (%rax), %xmm3         # xmm3 = A[i*m+j]

    movsd %xmm2, %xmm4
    mulsd %xmm3, %xmm4          # xmm4 = r[i] * A[i*m+j]
    movsd (%rbx), %xmm5
    addsd %xmm4, %xmm5          # xmm5 = s[j] + r[i]*A[i*m+j]
    movsd %xmm5, (%rbx)         # s[j] updated

    movsd (%r12), %xmm6         # xmm6 = p[j]
    mulsd %xmm3, %xmm6          # xmm6 = A[i*m+j] * p[j]
    addsd %xmm6, %xmm1          # q[i] accumulator += A[i*m+j]*p[j]

    addq $8, %rax
    addq $8, %rbx
    addq $8, %r12
    incq %r13
    jmp  .Linner_loop
.Linner_done:

    movsd %xmm1, (%r8)          # q[i] = accumulator
    addq $8, %r8
    addq $8, %r10
    leaq (%rdx,%rdi,8), %rdx    # advance row pointer by m*8 bytes

    incq %r11
    jmp  .Louter_loop
.Louter_done:

    pop %r13
    pop %r12
    pop %rbx
    ret
