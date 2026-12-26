.globl scal
scal:
    /* Arguments:
       rdi = n (number of elements)
       xmm0 = a (scalar value)
       rsi = x (pointer to array) */
    
    test %rdi, %rdi
    jz .done
    
    cmp $4, %rdi
    jl .scalar_process
    
    /* Broadcast the scalar to a full YMM register */
    vbroadcastsd %xmm0, %ymm0
    
    /* Process 4 doubles at a time */
    mov %rdi, %rcx
    shr $2, %rcx
    
    xor %rax, %rax
    
.vector_loop:
    test %rcx, %rcx
    jz .handle_remainder
    
    vmovupd (%rsi, %rax, 1), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi, %rax, 1)
    
    add $32, %rax
    dec %rcx
    jmp .vector_loop
    
.handle_remainder:
    mov %rdi, %rcx
    and $3, %rcx
    
.remainder_loop:
    test %rcx, %rcx
    jz .done
    
    movsd (%rsi, %rax, 1), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rsi, %rax, 1)
    
    add $8, %rax
    dec %rcx
    jmp .remainder_loop
    
.scalar_process:
    xor %rax, %rax
    
.scalar_loop:
    test %rdi, %rdi
    jz .done
    
    movsd (%rsi, %rax, 1), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rsi, %rax, 1)
    
    add $8, %rax
    dec %rdi
    jmp .scalar_loop
    
.done:
    ret
