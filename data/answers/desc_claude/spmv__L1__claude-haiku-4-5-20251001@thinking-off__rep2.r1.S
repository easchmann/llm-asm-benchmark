.globl spmv
.type spmv, @function
spmv:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov 16(%rbp), %r10      # r10 = y
    
    mov %rdi, %r11          # r11 = nrows
    mov %rdx, %r12          # r12 = rowptr
    mov %rcx, %r13          # r13 = col
    mov %r8, %r14           # r14 = val
    mov %r9, %r15           # r15 = x
    
    test %r11, %r11
    jle .Ldone
    
    xor %rbx, %rbx
    
.Lrow_loop:
    cmp %rbx, %r11
    jle .Ldone
    
    mov (%r12,%rbx,8), %rax
    mov 8(%r12,%rbx,8), %rcx
    
    xorpd %xmm0, %xmm0
    
    cmp %rax, %rcx
    jl .Lrow_empty
    
    mov %rax, %r8
    
.Lelement_loop:
    cmp %r8, %rcx
    jl .Lrow_sum_done
    
    mov (%r13,%r8,8), %rax
    movsd (%r14,%r8,8), %xmm1
    movsd (%r15,%rax,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r8
    jmp .Lelement_loop
    
.Lrow_sum_done:
    movsd %xmm0, (%r10,%rbx,8)
    
.Lrow_empty:
    inc %rbx
    jmp .Lrow_loop
    
.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
