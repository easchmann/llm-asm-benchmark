.globl spmv
spmv:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    
    movq 40(%rsp), %r10
    
    xorq %rax, %rax
    
.loop_rows:
    cmpq %rdi, %rax
    jge .end
    
    movq (%rdx,%rax,8), %r11
    movq 8(%rdx,%rax,8), %r12
    
    xorpd %xmm0, %xmm0
    
    movq %r11, %r13
    
.loop_entries:
    cmpq %r12, %r13
    jge .end_entry_loop
    
    movq (%rcx,%r13,8), %rbx
    movsd (%r8,%r13,8), %xmm1
    movsd (%r9,%rbx,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r13
    jmp .loop_entries
    
.end_entry_loop:
    movsd %xmm0, (%r10,%rax,8)
    
    incq %rax
    jmp .loop_rows
    
.end:
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    retq
