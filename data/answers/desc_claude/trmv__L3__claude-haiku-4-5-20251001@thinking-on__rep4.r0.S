.globl trmv
.text
trmv:
    xor %r8, %r8
    
.loop_i:
    cmp %rdi, %r8
    jge .done
    
    xorpd %xmm0, %xmm0
    xor %r9, %r9
    
.loop_j:
    cmp %r8, %r9
    jg .endloop_j
    
    mov %r8, %r10
    imul %rdi, %r10
    add %r9, %r10
    
    movsd (%rsi,%r10,8), %xmm1
    movsd (%rdx,%r9,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r9
    jmp .loop_j
    
.endloop_j:
    movsd %xmm0, (%rcx,%r8,8)
    
    inc %r8
    jmp .loop_i
    
.done:
    ret
