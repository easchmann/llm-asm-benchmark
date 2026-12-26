.text
.globl spark_cfldt

spark_cfldt:
    # Arguments (System V AMD64 ABI):
    # rdi = n (long)
    # rsi = q (const double *)
    # xmm0 = dx (double)
    # xmm1 = cfl (double)
    
    # Early return if n <= 0
    test rdi, rdi
    jle .Lreturn_max
    
    # Save callee-saved registers we'll use
    push rbx
    push r12
    sub rsp, 8
    
    mov r12, rdi
    mov rbx, rsi
    movsd xmm2, xmm0
    movsd xmm3, xmm1
    xorpd xmm4, xmm4
    
    # Calculate 1.0 / dx
    movsd xmm5, [rip + .Lone]
    divsd xmm5, xmm2
    
    xor rcx, rcx
    
.Lloop:
    cmp rcx, r12
    jge .Lfound_max
    
    # c = q + 7 * i
    mov rax, rcx
    imul rax, 7
    lea r8, [rbx + rax*8]
    
    # u = |c[VELX]|
    movsd xmm6, [r8 + 8]
    movsd xmm7, xmm6
    movsd xmm8, [rip + .Lmask_abs]
    andpd xmm7, xmm8
    
    # sqrt(c[GAMC] * c[PRES] / c[DENS])
    movsd xmm8, [r8]
    movsd xmm9, [r8 + 32]
    movsd xmm10, [r8 + 40]
    
    mulsd xmm10, xmm9
    divsd xmm10, xmm8
    sqrtsd xmm10, xmm10
    
    # rate = (u + sqrt(...)) * inv
    addsd xmm7, xmm10
    mulsd xmm7, xmm5
    
    # if (rate * cfl > maxrate * cfl) maxrate = rate
    movsd xmm8, xmm7
    mulsd xmm8, xmm3
    movsd xmm9, xmm4
    mulsd xmm9, xmm3
    
    comisd xmm8, xmm9
    jbe .Lskip_update
    movsd xmm4, xmm7
.Lskip_update:
    
    inc rcx
    jmp .Lloop
    
.Lfound_max:
    # Check if maxrate != 0.0
    xorpd xmm6, xmm6
    ucomisd xmm4, xmm6
    je .Lreturn_dbl_max
    
    # return cfl / maxrate
    movsd xmm0, xmm3
    divsd xmm0, xmm4
    
    add rsp, 8
    pop r12
    pop rbx
    ret
    
.Lreturn_dbl_max:
    # return DBL_MAX
    movsd xmm0, [rip + .Ldbl_max]
    add rsp, 8
    pop r12
    pop rbx
    ret
    
.Lreturn_max:
    movsd xmm0, [rip + .Ldbl_max]
    ret

.data
.align 8
.Lone: 
    .double 1.0
.Lmask_abs: 
    .quad 0x7FFFFFFFFFFFFFFF
.Ldbl_max: 
    .double 1.7976931348623157e+308
