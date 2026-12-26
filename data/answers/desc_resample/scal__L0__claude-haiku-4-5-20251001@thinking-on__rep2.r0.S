.globl scal
scal:
    # rdi = n (number of elements)
    # xmm0 = a (scalar multiplier, double)
    # rdx = x (pointer to array of doubles)
    
    cmp $0, %rdi
    jle .done
    
    # Broadcast a to all 4 slots in ymm0
    sub $8, %rsp
    vmovsd %xmm0, (%rsp)
    vbroadcastsd (%rsp), %ymm0
    add $8, %rsp
    
    # Calculate number of 4-double chunks
    mov %rdi, %rcx
    shr $2, %rcx
    
    # Process 4 doubles at a time if any chunks available
    test %rcx, %rcx
    jz .remainder
    
.loop_avx2:
    vmulpd (%rdx), %ymm0, %ymm1
    vmovapd %ymm1, (%rdx)
    add $32, %rdx
    dec %rcx
    jnz .loop_avx2
    
.remainder:
    # Handle remaining 0-3 elements
    and $3, %rdi
    
.loop_scalar:
    test %rdi, %rdi
    jz .done
    
    vmulsd (%rdx), %xmm0, %xmm1
    vmovsd %xmm1, (%rdx)
    add $8, %rdx
    dec %rdi
    jmp .loop_scalar
    
.done:
    ret
