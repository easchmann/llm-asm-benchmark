    .text
    .globl scal
    .type scal, @function

scal:
    # Arguments:
    #   rdi = n
    #   xmm0 = a
    #   rsi = x (pointer to double array)

    # Save original scalar 'a' in a callee-saved register
    push %rbp
    mov %rsp, %rbp
    
    # Save x (pointer) in rbx (callee-saved)
    push %rbx
    
    # Save scalar 'a' by moving it to xmm2 (since xmm0 will be used for loads)
    vmovapd %xmm0, %xmm2
    
    # Broadcast scalar 'a' into ymm1
    vbroadcastsd %xmm2, %ymm1
    
    # We'll process 4 doubles at a time using AVX
    mov %rdi, %rcx          # copy n
    shr $2, %rcx            # n / 4
    je .Lscalar_loop        # if n < 4, go to scalar loop

    # Vector loop over groups of 4
.Lvector_loop:
    vmovupd (%rsi), %ymm0   # load 4 doubles
    vmulpd %ymm1, %ymm0, %ymm0   # multiply by scalar (from ymm1)
    vmovupd %ymm0, (%rsi)   # store result
    add $32, %rsi           # advance pointer by 4 doubles (32 bytes)
    dec %rcx
    jnz .Lvector_loop

    # Handle remainder (0 to 3 elements)
.Lscalar_loop:
    mov %rdi, %rcx
    and $3, %rcx            # n % 4
    je .Ldone               # if no remainder, done

.Lremainder:
    vmulsd (%rsi), %xmm2, %xmm3   # multiply scalar (from xmm2) * element
    vmovsd %xmm3, (%rsi)          # store back
    add $8, %rsi
    dec %rcx
    jnz .Lremainder

.Ldone:
    # Restore registers
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret

    .size scal, .-scal
