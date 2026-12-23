.section .text
.globl scal
scal:
    # Arguments: n (rdi), a (xmm0), x (rsi)
    # Compute: x[i] *= a for i in [0, n)
    
    test %rdi, %rdi
    jle .scal_done
    
    # Broadcast scalar a to 4 lanes of ymm0
    vbroadcastsd %xmm0, %ymm0
    
    # Process 4 doubles per iteration
    xor %rcx, %rcx              # element index
    mov %rdi, %rax
    shr $2, %rax                # number of 4-element chunks
    
.scal_loop4:
    test %rax, %rax
    jz .scal_remainder
    
    # Load 4 doubles, multiply by a, store back
    vmovupd (%rsi, %rcx, 8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi, %rcx, 8)
    
    add $4, %rcx
    dec %rax
    jnz .scal_loop4
    
.scal_remainder:
    # Process remaining 0-3 elements
    mov %rdi, %rax
    and $3, %rax                # rax = n % 4
    
.scal_loop_scalar:
    test %rax, %rax
    jz .scal_done
    
    # Load, multiply, and store one double
    movsd (%rsi, %rcx, 8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rsi, %rcx, 8)
    
    inc %rcx
    dec %rax
    jnz .scal_loop_scalar
    
.scal_done:
    ret
