.section .text
.globl axpy

axpy:
    # y := a*x + y
    # Arguments (System V AMD64 ABI):
    #   rdi = n (number of elements)
    #   xmm0 = a (scalar multiplier, double)
    #   rsi = x (input vector pointer)
    #   rdx = y (input/output vector pointer)
    
    test %rdi, %rdi
    jle .L_done
    
    # Allocate 8 bytes on stack for scalar broadcast
    sub $8, %rsp
    movsd %xmm0, (%rsp)
    
    # Broadcast scalar a to all 4 doubles in ymm0
    vbroadcastsd (%rsp), %ymm0
    
    xor %rax, %rax          # i = 0
    mov %rdi, %rcx
    shr $2, %rcx            # rcx = n / 4
    
    test %rcx, %rcx
    jz .L_remainder
    
    # Main loop: process 4 doubles per iteration
.L_loop4:
    vmovupd (%rsi, %rax, 8), %ymm1    # Load x[i..i+3]
    vmulpd %ymm0, %ymm1, %ymm1        # x[i..i+3] *= a
    vmovupd (%rdx, %rax, 8), %ymm2    # Load y[i..i+3]
    vaddpd %ymm1, %ymm2, %ymm2        # y[i..i+3] += x[i..i+3]*a
    vmovupd %ymm2, (%rdx, %rax, 8)    # Store result
    
    add $4, %rax
    dec %rcx
    jnz .L_loop4
    
    # Handle remaining elements (0-3)
.L_remainder:
    mov %rdi, %rcx
    and $3, %rcx
    test %rcx, %rcx
    jz .L_cleanup
    
.L_loop1:
    movsd (%rsi, %rax, 8), %xmm1     # Load x[i]
    mulsd (%rsp), %xmm1               # x[i] *= a
    movsd (%rdx, %rax, 8), %xmm2     # Load y[i]
    addsd %xmm1, %xmm2                # y[i] += x[i]*a
    movsd %xmm2, (%rdx, %rax, 8)     # Store result
    
    inc %rax
    dec %rcx
    jnz .L_loop1
    
.L_cleanup:
    vzeroupper                        # Clear upper 128 bits of ymm registers
    add $8, %rsp
    
.L_done:
    ret
