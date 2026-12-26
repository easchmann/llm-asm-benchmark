.text
.globl scal
scal:
    test rdi, rdi
    jle .done
    
    shufpd $0, %xmm0, %xmm0
    
    mov rcx, rdi
    xor r8, r8
    
.loop:
    cmp r8, rcx
    jge .done
    
    mov rax, r8
    add rax, 2
    cmp rax, rcx
    jg .handle_last
    
    movupd (rsi, r8, 8), %xmm1
    mulpd %xmm0, %xmm1
    movupd %xmm1, (rsi, r8, 8)
    
    add r8, 2
    jmp .loop
    
.handle_last:
    movsd (rsi, r8, 8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (rsi, r8, 8)
    
.done:
    ret
