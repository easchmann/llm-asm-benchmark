.globl spmv
spmv:
    pushq %rbx
    pushq %r12
    
    movq 24(%rsp), %r10
    
    xorq %r11, %r11
    
.row_loop:
    cmpq %rdi, %r11
    jge .done
    
    movq (%rdx,%r11,8), %rax
    movq 8(%rdx,%r11,8), %r12
    
    xorpd %xmm0, %xmm0
    
    cmpq %r12, %rax
    jge .row_done
    
.nnz_loop:
    movq (%rcx,%rax,8), %rbx
    movsd (%r8,%rax,8), %xmm1
    movsd (%r9,%rbx,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %rax
    cmpq %r12, %rax
    jl .nnz_loop
    
.row_done:
    movsd %xmm0, (%r10,%r11,8)
    
    incq %r11
    jmp .row_loop
    
.done:
    popq %r12
    popq %rbx
    ret
