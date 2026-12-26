    .text
    .globl mm2
    .type mm2, @function
mm2:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    mov 56(%rsp), %r10        # B
    mov 64(%rsp), %r11        # C
    mov 72(%rsp), %rbx        # D

    # ---- Part 1: tmp = alpha * A * B ----
    mov %rsi, %r15
    shl $3, %r15              # stride of B rows = nj*8
    xor %r12, %r12            # i
.L1i:
    cmp %rdi, %r12
    jge .L1done
    xor %r13, %r13            # j
.L1j:
    cmp %rsi, %r13
    jge .L1jdone
    xorpd %xmm2, %xmm2
    lea (%r10,%r13,8), %rbp   # &B[0][j]
    xor %r14, %r14            # k
.L1k:
    cmp %rdx, %r14
    jge .L1kdone
    movsd (%r9,%r14,8), %xmm3
    mulsd (%rbp), %xmm3
    addsd %xmm3, %xmm2
    add %r15, %rbp
    inc %r14
    jmp .L1k
.L1kdone:
    mulsd %xmm0, %xmm2
    movsd %xmm2, (%r8)
    add $8, %r8
    inc %r13
    jmp .L1j
.L1jdone:
    lea (%r9,%rdx,8), %r9     # next row of A
    inc %r12
    jmp .L1i
.L1done:
    # rewind tmp
    mov %rdi, %rax
    imul %rsi, %rax
    shl $3, %rax
    sub %rax, %r8

    # ---- Part 2: D = beta*D + tmp*C ----
    mov %rcx, %r15
    shl $3, %r15              # stride of C rows = nl*8
    xor %r12, %r12
.L2i:
    cmp %rdi, %r12
    jge .L2done
    xor %r13, %r13            # l
.L2l:
    cmp %rcx, %r13
    jge .L2ldone
    xorpd %xmm2, %xmm2
    lea (%r11,%r13,8), %rbp   # &C[0][l]
    xor %r14, %r14            # j
.L2j:
    cmp %rsi, %r14
    jge .L2jdone
    movsd (%r8,%r14,8), %xmm3
    mulsd (%rbp), %xmm3
    addsd %xmm3, %xmm2
    add %r15, %rbp
    inc %r14
    jmp .L2j
.L2jdone:
    movsd (%rbx), %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, (%rbx)
    add $8, %rbx
    inc %r13
    jmp .L2l
.L2ldone:
    lea (%r8,%rsi,8), %r8     # next row of tmp
    inc %r12
    jmp .L2i
.L2done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
