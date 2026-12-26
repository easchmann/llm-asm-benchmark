.globl scal
scal:
    xor %rcx, %rcx
    
.loop:
    cmp %rcx, %rdi
    jge .done
    
    movsd (%rsi, %rcx, 8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rsi, %rcx, 8)
    
    inc %rcx
    jmp .loop
    
.done:
    ret
