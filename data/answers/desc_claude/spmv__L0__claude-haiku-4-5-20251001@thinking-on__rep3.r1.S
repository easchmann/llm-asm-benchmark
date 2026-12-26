.globl spmv
.text
spmv:
    # Setup frame pointer
    push %rbp
    mov %rsp, %rbp
    
    # Load y pointer immediately (before other pushes affect relative offsets)
    # At function entry: [rsp]=return addr, [rsp+8]=y
    # After push rbp: [rsp]=old rbp, [rsp+8]=return addr, [rsp+16]=y  
    # After mov rsp,rbp: [rbp+0]=old rbp, [rbp+8]=return addr, [rbp+16]=y
    mov 16(%rbp), %rax
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    mov %rax, %r13     # r13 = y (saved from rax)
    
    xor %r10, %r10     # i = 0
    
.loop_rows:
    cmp %r10, %rdi
    jge .done
    
    # r11 = rowptr[i], r12 = rowptr[i+1]
    mov (%rdx, %r10, 8), %r11
    mov 8(%rdx, %r10, 8), %r12
    
    # xmm0 = sum = 0.0
    xorpd %xmm0, %xmm0
    
.loop_nnz:
    # while (k < rowptr[i+1])
    cmp %r11, %r12
    jle .store_result
    
    # rbx = col[k]
    mov (%rcx, %r11, 8), %rbx
    
    # xmm1 = val[k]
    movsd (%r8, %r11, 8), %xmm1
    
    # xmm2 = x[col[k]]
    movsd (%r9, %rbx, 8), %xmm2
    
    # xmm1 = val[k] * x[col[k]]
    mulsd %xmm2, %xmm1
    
    # xmm0 += xmm1
    addsd %xmm1, %xmm0
    
    # k++
    inc %r11
    jmp .loop_nnz
    
.store_result:
    # y[i] = xmm0
    movsd %xmm0, (%r13, %r10, 8)
    
    # i++
    inc %r10
    jmp .loop_rows
    
.done:
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
