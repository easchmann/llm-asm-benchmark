.globl spmv
.type spmv, @function
spmv:
    pushq %rbx
    
    testq %rdi, %rdi
    jz .Lreturn
    
    movq 16(%rsp), %r10
    xorq %rax, %rax
    
.Lrow_loop:
    cmpq %rdi, %rax
    jge .Lreturn
    
    movq (%rdx, %rax, 8), %r11
    movq 8(%rdx, %rax, 8), %rsi
    
    xorpd %xmm0, %xmm0
    
    cmpq %rsi, %r11
    jge .Lrow_done
    
.Lcol_loop:
    cmpq %rsi, %r11
    jge .Lrow_done
    
    movq (%rcx, %r11, 8), %rbx
    movsd (%r8, %r11, 8), %xmm1
    movsd (%r9, %rbx, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r11
    jmp .Lcol_loop
    
.Lrow_done:
    movsd %xmm0, (%r10, %rax, 8)
    incq %rax
    jmp .Lrow_loop
    
.Lreturn:
    popq %rbx
    ret

.size spmv, .-spmv
