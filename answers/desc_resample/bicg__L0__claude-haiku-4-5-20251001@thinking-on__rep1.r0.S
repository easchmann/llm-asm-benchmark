.globl bicg
bicg:
    movq 8(%rsp), %r10
    
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    
    xorq %r12, %r12
    
.Linit_s:
    cmpq %rdi, %r12
    jge .Linit_s_done
    
    pxor %xmm0, %xmm0
    movsd %xmm0, (%rcx, %r12, 8)
    
    incq %r12
    jmp .Linit_s
    
.Linit_s_done:
    
    xorq %r12, %r12
    
.Li_loop:
    cmpq %rsi, %r12
    jge .Lend
    
    pxor %xmm7, %xmm7
    
    movq %r12, %rax
    imulq %rdi, %rax
    leaq (%rdx, %rax, 8), %rbx
    
    movsd (%r10, %r12, 8), %xmm2
    
    xorq %r13, %r13
    
.Lj_loop:
    cmpq %rdi, %r13
    jge .Lj_loop_done
    
    movsd (%rbx, %r13, 8), %xmm1
    
    movsd (%rcx, %r13, 8), %xmm3
    movsd %xmm2, %xmm4
    mulsd %xmm1, %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm3, (%rcx, %r13, 8)
    
    movsd (%r9, %r13, 8), %xmm5
    
    mulsd %xmm5, %xmm1
    addsd %xmm1, %xmm7
    
    incq %r13
    jmp .Lj_loop
    
.Lj_loop_done:
    movsd %xmm7, (%r8, %r12, 8)
    
    incq %r12
    jmp .Li_loop
    
.Lend:
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
