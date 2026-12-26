    .text
    .globl trmm
    .type trmm, @function
trmm:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    leaq (,%rdi,8), %rbx        # A row stride in bytes
    leaq (,%rsi,8), %r12        # B row stride in bytes
    movq %rcx, %r13             # pointer to B row i
    leaq (%rcx,%r12), %r15      # pointer to B row i+1
    leaq (%rdx,%rbx), %r14
    # r14 = &A[(i+1)*m + i] with i=0
    xorq %r8, %r8               # i = 0
.Li_loop:
    cmpq %rdi, %r8
    jge .Ldone
    xorq %r9, %r9               # j = 0
.Lj_loop:
    cmpq %rsi, %r9
    jge .Lj_done
    movsd (%r13,%r9,8), %xmm2   # acc = B[i][j]
    movq %r14, %r11
    leaq (%r15,%r9,8), %rax
    movq %rdi, %r10
    subq %r8, %r10
    decq %r10                   # count = m-1-i
    jle .Lk_done
.Lk_loop:
    movsd (%r11), %xmm1
    mulsd (%rax), %xmm1
    addsd %xmm1, %xmm2
    addq %rbx, %r11
    addq %r12, %rax
    decq %r10
    jnz .Lk_loop
.Lk_done:
    mulsd %xmm0, %xmm2
    movsd %xmm2, (%r13,%r9,8)
    incq %r9
    jmp .Lj_loop
.Lj_done:
    addq %r12, %r13
    addq %r12, %r15
    addq %rbx, %r14
    addq $8, %r14
    incq %r8
    jmp .Li_loop
.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
