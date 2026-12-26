.globl scal
scal:
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = x (double *)
    
    # Broadcast scalar to ymm1
    vbroadcastsd %xmm0, %ymm1
    
    xor %rcx, %rcx  # index = 0
    mov %rdi, %r8
    shr $2, %r8     # r8 = n / 4
    
.loop4:
    test %r8, %r8
    jz .remainder
    
    # Load 4 doubles and multiply
    vmovupd (%rsi, %rcx, 8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi, %rcx, 8)
    
    add $4, %rcx
    dec %r8
    jnz .loop4
    
.remainder:
    # Handle 0-3 remaining elements
    mov %rdi, %r8
    and $3, %r8     # r8 = n % 4
    test %r8, %r8
    jz .done
    
.loop_scalar:
    movsd (%rsi, %rcx, 8), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, (%rsi, %rcx, 8)
    inc %rcx
    dec %r8
    jnz .loop_scalar
    
.done:
    vzeroupper
    ret
