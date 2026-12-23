.text
.globl spmv
spmv:
    xorq %rax, %rax

.L_loop_rows:
    cmpq %rdi, %rax
    jge .L_done
    
    xorpd %xmm0, %xmm0
    
    movq (%rdx,%rax,8), %r10
    movq 8(%rdx,%rax,8), %r11
    
    cmpq %r11, %r10
    jge .L_store_result

.L_loop_nnz:
    movq (%rcx,%r10,8), %rsi
    movsd (%r8,%r10,8), %xmm1
    movsd (%r9,%rsi,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r10
    cmpq %r11, %r10
    jl .L_loop_nnz

.L_store_result:
    movq 8(%rsp), %rsi
    movsd %xmm0, (%rsi,%rax,8)
    
    incq %rax
    jmp .L_loop_rows

.L_done:
    ret
