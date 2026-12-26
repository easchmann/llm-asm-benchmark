.section .text
.globl scal
.type scal, @function
scal:
    # RDI = n (long)
    # XMM0 = a (double)
    # RSI = x (double*)
    
    mov     rcx, rdi            # copy n to rcx
    shr     rcx, 2              # rcx = n / 4 (number of 4-double chunks)
    
    vbroadcastsd ymm0, xmm0     # broadcast a to all 4 lanes of ymm0
    
    test    rcx, rcx
    jz      .remainder          # if no full chunks, jump to remainder
    
.loop:
    vmovupd ymm1, [rsi]         # load 4 doubles (unaligned)
    vmulpd  ymm1, ymm1, ymm0    # multiply by a
    vmovupd [rsi], ymm1         # store back
    add     rsi, 32             # advance pointer by 4*8 = 32 bytes
    dec     rcx
    jnz     .loop
    
.remainder:
    and     rdi, 3              # rdi = n % 4
    test    rdi, rdi
    jz      .done
    
.scalar_loop:
    movsd   xmm1, [rsi]         # load one double
    mulsd   xmm1, xmm0          # multiply by a (xmm0 still holds a)
    movsd   [rsi], xmm1         # store back
    add     rsi, 8
    dec     rdi
    jnz     .scalar_loop
    
.done:
    ret

.size scal, .-scal
