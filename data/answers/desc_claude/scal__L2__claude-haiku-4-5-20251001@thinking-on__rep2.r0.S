.section .text
.globl scal

scal:
    # Arguments:
    # rdi = n (number of elements)
    # xmm0 = a (scalar double)
    # rsi = x (pointer to array of doubles)
    
    test %rdi, %rdi
    jle done
    
    # Broadcast scalar a to ymm1
    vbroadcastsd %xmm0, %ymm1
    
    xor %rax, %rax     # index = 0
    mov %rdi, %rcx     # remaining elements
    
    # Process 4 doubles at a time
    cmp $4, %rcx
    jl remainder
    
loop4:
    vmovupd (%rsi, %rax, 8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi, %rax, 8)
    
    add $4, %rax
    sub $4, %rcx
    cmp $4, %rcx
    jge loop4
    
remainder:
    # Handle remaining 1-3 elements
    test %rcx, %rcx
    jz done
    
    movsd (%rsi, %rax, 8), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, (%rsi, %rax, 8)
    
    add $1, %rax
    dec %rcx
    jnz remainder
    
done:
    ret
