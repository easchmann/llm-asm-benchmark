.section .text
.globl mm3
.align 16
mm3:
    pushq %rbp
    movq %rsp, %rbp
    
    subq $96, %rsp
    movq %rbx, 0(%rsp)
    movq %r12, 8(%rsp)
    movq %r13, 16(%rsp)
    movq %r14, 24(%rsp)
    movq %r15, 32(%rsp)
    
    movq 16(%rbp), %rax
    movq %rax, 40(%rsp)
    movq 24(%rbp), %rax
    movq %rax, 48(%rsp)
    movq 32(%rbp), %rax
    movq %rax, 56(%rsp)
    movq 40(%rbp), %rax
    movq %rax, 64(%rsp)
    movq 48(%rbp), %rax
    movq %rax, 72(%rsp)
    movq 56(%rbp), %rax
    movq %rax, 80(%rsp)
    
    xorq %rbx, %rbx
.e_i:
    cmpq %rdi, %rbx
    jge .reset_for_f_i
    xorq %r12, %r12
.e_j:
    cmpq %rsi, %r12
    jge .e_i_next
    pxor %xmm0, %xmm0
    xorq %r13, %r13
.e_k:
    cmpq %rdx, %r13
    jge .e_store
    movq %rbx, %r14
    imulq %rdx, %r14
    addq %r13, %r14
    movq 40(%rsp), %rax
    movsd (%rax,%r14,8), %xmm1
    movq %r13, %r14
    imulq %rsi, %r14
    addq %r12, %r14
    movq 48(%rsp), %rax
    movsd (%rax,%r14,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %r13
    jmp .e_k
.e_store:
    movq %rbx, %r14
    imulq %rsi, %r14
    addq %r12, %r14
    movsd %xmm0, (%r9,%r14,8)
    incq %r12
    jmp .e_j
.e_i_next:
    incq %rbx
    jmp .e_i
    
.reset_for_f_i:
    xorq %rbx, %rbx
.f_i:
    cmpq %rsi, %rbx
    jge .reset_for_g_i
    xorq %r12, %r12
.f_j:
    cmpq %rcx, %r12
    jge .f_i_next
    pxor %xmm0, %xmm0
    xorq %r13, %r13
.f_k:
    cmpq %r8, %r13
    jge .f_store
    movq %rbx, %r14
    imulq %r8, %r14
    addq %r13, %r14
    movq 64(%rsp), %rax
    movsd (%rax,%r14,8), %xmm1
    movq %r13, %r14
    imulq %rcx, %r14
    addq %r12, %r14
    movq 72(%rsp), %rax
    movsd (%rax,%r14,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %r13
    jmp .f_k
.f_store:
    movq %rbx, %r14
    imulq %rcx, %r14
    addq %r12, %r14
    movq 56(%rsp), %rax
    movsd %xmm0, (%rax,%r14,8)
    incq %r12
    jmp .f_j
.f_i_next:
    incq %rbx
    jmp .f_i
    
.reset_for_g_i:
    xorq %rbx, %rbx
.g_i:
    cmpq %rdi, %rbx
    jge .done
    xorq %r12, %r12
.g_j:
    cmpq %rcx, %r12
    jge .g_i_next
    pxor %xmm0, %xmm0
    xorq %r13, %r13
.g_k:
    cmpq %rsi, %r13
    jge .g_store
    movq %rbx, %r14
    imulq %rsi, %r14
    addq %r13, %r14
    movsd (%r9,%r14,8), %xmm1
    movq %r13, %r14
    imulq %rcx, %r14
    addq %r12, %r14
    movq 56(%rsp), %rax
    movsd (%rax,%r14,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %r13
    jmp .g_k
.g_store:
    movq %rbx, %r14
    imulq %rcx, %r14
    addq %r12, %r14
    movq 80(%rsp), %rax
    movsd %xmm0, (%rax,%r14,8)
    incq %r12
    jmp .g_j
.g_i_next:
    incq %rbx
    jmp .g_i
    
.done:
    movq 0(%rsp), %rbx
    movq 8(%rsp), %r12
    movq 16(%rsp), %r13
    movq 24(%rsp), %r14
    movq 32(%rsp), %r15
    addq $96, %rsp
    popq %rbp
    ret
