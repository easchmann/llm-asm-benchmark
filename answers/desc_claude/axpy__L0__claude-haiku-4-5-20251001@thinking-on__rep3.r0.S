.text
.globl axpy

axpy:
    test rdi, rdi
    jle .done
    
    vbroadcastsd %xmm0, %ymm0
    
    xor rcx, rcx
    mov rdi, rax
    shr rax, 2
    
.loop_4x:
    cmp rcx, rax
    jge .loop_1x
    
    vmovupd (%rsi, %rcx, 8), %ymm1
    vmovupd (%rdx, %rcx, 8), %ymm2
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx, %rcx, 8)
    
    add $4, %rcx
    jmp .loop_4x
    
.loop_1x:
    cmp rcx, rdi
    jge .done
    
    movsd (%rsi, %rcx, 8), %xmm1
    movsd (%rdx, %rcx, 8), %xmm2
    mulsd %xmm0, %xmm1
    addsd %xmm2, %xmm1
    movsd %xmm1, (%rdx, %rcx, 8)
    
    inc rcx
    jmp .loop_1x
    
.done:
    vzeroupper
    ret
