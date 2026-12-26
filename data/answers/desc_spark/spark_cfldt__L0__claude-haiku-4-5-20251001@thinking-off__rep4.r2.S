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
    jle .Lreturn_dbl_max_early
    
    # Save callee-saved registers we'll use
    push rbx
    push r12
    sub rsp, 8
    
    mov r12, rdi        # r12 = n
    mov rbx, rsi        # rbx = q
    movsd xmm2, xmm0    # xmm2 = dx
    movsd xmm3, xmm1    # xmm3 = cfl
    xorpd xmm4, xmm4    # xmm4 = maxrate = 0.0
    
    # Calculate 1.0 / dx
    movsd xmm5, [rip + .Lone]
    divsd xmm5, xmm2    # xmm5 = inv = 1.0 / dx
    
    xor rcx, rcx        # rcx = i = 0
    
.Lloop:
    cmp rcx, r12
    jge .Lfound_max
    
    # c = q + 7 * i
    mov rax, rcx
    imul rax, 7
    lea r8, [rbx + rax*8]  # r8 points to q[7*i]
    
    # u = |c[VELX]| (c[VELX] is at offset 8)
    movsd xmm6, [r8 + 8]
    movsd xmm7, xmm6
    movsd xmm8, [rip + .Lmask_abs]
    andpd xmm7, xmm8    # xmm7 = |u|
    
    # sqrt(c[GAMC] * c[PRES] / c[DENS])
    # c[DENS] at offset 0, c[PRES] at offset 32, c[GAMC] at offset 40
    movsd xmm8, [r8]        # xmm8 = c[DENS]
    movsd xmm9, [r8 + 32]   # xmm9 = c[PRES]
    movsd xmm10, [r8 + 40]  # xmm10 = c[GAMC]
    
    mulsd xmm10, xmm9       # xmm10 = gamma * pressure
    divsd xmm10, xmm8       # xmm10 = gamma * pressure / density
    sqrtsd xmm10, xmm10     # xmm10 = sqrt(...)
    
    # rate = (u + sqrt(...)) * inv
    addsd xmm7, xmm10       # xmm7 = u + sqrt(...)
    mulsd xmm7, xmm5        # xmm7 = rate
    
    # if (rate * cfl > maxrate * cfl) maxrate = rate
    movsd xmm8, xmm7
    mulsd xmm8, xmm3        # xmm8 = rate * cfl
    movsd xmm9, xmm4
    mulsd xmm9, xmm3        # xmm9 = maxrate * cfl
    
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
    
.Lreturn_dbl_max_early:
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
