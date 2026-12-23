.globl scal
scal:
    xor %rcx, %rcx
    
.loop:
    cmp %rcx, %rdi
    jge .done
    
    movsd (%rdx, %rcx, 8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rdx, %rcx, 8)
    
    inc %rcx
    jmp .loop
    
.done:
    ret
