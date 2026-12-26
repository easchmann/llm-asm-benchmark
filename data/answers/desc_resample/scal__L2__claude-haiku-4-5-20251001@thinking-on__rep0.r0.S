.globl scal
scal:
    # rdi = n (number of elements)
    # xmm0 = a (scalar, as double)
    # rsi = x (pointer to array of doubles)
    
    mov %rdi, %rax           # rax = n (remaining count)
    mov %rsi, %rcx           # rcx = pointer to current element
    
    # Broadcast scalar a to all 4 doubles in ymm0
    vbroadcastsd %xmm0, %ymm0
    
.Lscal_loop_4:
    # Process 4 elements at a time
    cmp $4, %rax
    jl .Lscal_loop_2
    
    vmovupd (%rcx), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rcx)
    
    add $32, %rcx
    sub $4, %rax
    jmp .Lscal_loop_4
    
.Lscal_loop_2:
    # Process 2 elements at a time
    cmp $2, %rax
    jl .Lscal_loop_1
    
    vmovupd (%rcx), %xmm1
    vmulpd %xmm0, %xmm1, %xmm1
    vmovupd %xmm1, (%rcx)
    
    add $16, %rcx
    sub $2, %rax
    
.Lscal_loop_1:
    # Process 1 element at a time
    cmp $1, %rax
    jne .Lscal_done
    
    vmovsd (%rcx), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rcx)
    
.Lscal_done:
    ret
