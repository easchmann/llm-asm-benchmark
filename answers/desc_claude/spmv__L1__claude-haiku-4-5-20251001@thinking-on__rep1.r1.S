.globl spmv
.type spmv, @function
spmv:
    pushq %rbx
    
    movq 16(%rsp), %rbx
    
    testq %rdi, %rdi
    jle .Ldone
    
    xorq %r10, %r10
    
.Lrow_loop:
    movq (%rdx, %r10, 8), %r11
    movq 8(%rdx, %r10, 8), %rax
    
    xorpd %xmm0, %xmm0
    
    cmpq %rax, %r11
    jge .Lrow_done
    
.Lnnz_loop:
    movq (%rcx, %r11, 8), %rsi
    
    movsd (%r8, %r11, 8), %xmm1
    movsd (%r9, %rsi, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r11
    cmpq %rax, %r11
    jl .Lnnz_loop
    
.Lrow_done:
    movsd %xmm0, (%rbx, %r10, 8)
    
    incq %r10
    cmpq %rdi, %r10
    jl .Lrow_loop
    
.Ldone:
    popq %rbx
    ret
