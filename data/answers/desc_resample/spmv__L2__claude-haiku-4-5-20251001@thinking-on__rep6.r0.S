.globl spmv
.align 16
spmv:
    push %r12
    mov 16(%rsp), %r10
    xor %r11, %r11
    
.loop_rows:
    cmp %r11, %rdi
    jge .end_rows
    
    pxor %xmm0, %xmm0
    mov (%rdx, %r11, 8), %rax
    mov 8(%rdx, %r11, 8), %rsi
    cmp %rax, %rsi
    jge .row_done
    
.loop_nnz:
    mov (%rcx, %rax, 8), %r12
    movsd (%r8, %rax, 8), %xmm1
    movsd (%r9, %r12, 8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    cmp %rax, %rsi
    jl .loop_nnz
    
.row_done:
    movsd %xmm0, (%r10, %r11, 8)
    inc %r11
    jmp .loop_rows
    
.end_rows:
    pop %r12
    ret
