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

    # Phase 1: tmp = alpha * A * B
    xor %r12, %r12
.L1_i:
    cmp %rdi, %r12
    jge .L1_done
    xor %r13, %r13
.L1_j:
    cmp %rsi, %r13
    jge .L1_next_i
    pxor %xmm2, %xmm2
    mov %r12, %rax
    imul %rdx, %rax
    lea (%r9,%rax,8), %rax    # &A[i*nk]
    lea (%r10,%r13,8), %rbp   # &B[j]
    mov %rdx, %r14
.L1_k:
    movsd (%rax), %xmm3
    mulsd (%rbp), %xmm3
    addsd %xmm3, %xmm2
    add $8, %rax
    lea (%rbp,%rsi,8), %rbp
    dec %r14
    jnz .L1_k
    mulsd %xmm0, %xmm2
    mov %r12, %r15
    imul %rsi, %r15
    add %r13, %r15
    movsd %xmm2, (%r8,%r15,8)
    inc %r13
    jmp .L1_j
.L1_next_i:
    inc %r12
    jmp .L1_i
.L1_done:

    # Phase 2: D = beta*D + tmp*C
    xor %r12, %r12
.L2_i:
    cmp %rdi, %r12
    jge .L2_done
    xor %r13, %r13
.L2_j:
    cmp %rcx, %r13
    jge .L2_next_i
    pxor %xmm2, %xmm2
    mov %r12, %rax
    imul %rsi, %rax
    lea (%r8,%rax,8), %rax    # &tmp[i*nj]
    lea (%r11,%r13,8), %rbp   # &C[j]
    mov %rsi, %r14
.L2_k:
    movsd (%rax), %xmm3
    mulsd (%rbp), %xmm3
    addsd %xmm3, %xmm2
    add $8, %rax
    lea (%rbp,%rcx,8), %rbp
    dec %r14
    jnz .L2_k
    mov %r12, %r15
    imul %rcx, %r15
    add %r13, %r15
    movsd (%rbx,%r15,8), %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%rbx,%r15,8)
    inc %r13
    jmp .L2_j
.L2_next_i:
    inc %r12
    jmp .L2_i
.L2_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
