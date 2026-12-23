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
    sub rsp, 8              # Align stack to 16 bytes
    
    # r12 = n
    # rbx = q
    # xmm2 = dx
    # xmm3 = cfl
    # xmm4 = maxrate (initialized to 0.0)
    # xmm5 = temporary for calculations
    
    mov r12, rdi
    mov rbx, rsi
    movsd xmm2, xmm0       # dx
    movsd xmm3, xmm1       # cfl
    xorpd xmm4, xmm4       # maxrate = 0.0
    
    # Calculate 1.0 / dx
    movsd xmm5, [rip + .Lone]
    divsd xmm5, xmm2       # inv = 1.0 / dx
    
    xor rcx, rcx            # i = 0
    
.Lloop:
    cmp rcx, r12
    jge .Lfound_max
    
    # c = q + 7 * i
    mov rax, rcx
    imul rax, 7
    lea r8, [rbx + rax*8]   # r8 points to q[7*i]
    
    # u = |c[VELX]|
    movsd xmm6, [r8 + 8]    # c[VELX] at offset 1*8
    movsd xmm7, xmm6
    # Get absolute value by checking sign
    movsd xmm8, [rip + .Lneg_zero]
    andpd xmm6, xmm8        # Keep only the sign bit
    movsd xmm8, [rip + .Lpos_one]
    # Actually, simpler approach: use pand to get absolute value
    movsd xmm6, [r8 + 8]    # c[VELX]
    movsd xmm7, xmm6
    movsd xmm8, [rip + .Lmask_abs]
    andpd xmm7, xmm8        # |c[VELX]|
    
    # sqrt(c[GAMC] * c[PRES] / c[DENS])
    movsd xmm8, [r8]        # c[DENS] at offset 0*8
    movsd xmm9, [r8 + 32]   # c[PRES] at offset 4*8
    movsd xmm10, [r8 + 40]  # c[GAMC] at offset 5*8
    
    mulsd xmm10, xmm9       # c[GAMC] * c[PRES]
    divsd xmm10, xmm8       # c[GAMC] * c[PRES] / c[DENS]
    sqrtsd xmm10, xmm10     # sqrt(...)
    
    # rate = (u + sqrt(...)) * inv
    addsd xmm7, xmm10       # u + sqrt(...)
    mulsd xmm7, xmm5        # * inv
    
    # if (rate * cfl > maxrate * cfl) maxrate = rate
    movsd xmm8, xmm7
    mulsd xmm8, xmm3        # rate * cfl
    movsd xmm9, xmm4
    mulsd xmm9, xmm3        # maxrate * cfl
    
    comisd xmm8, xmm9
    jbe .Lskip_update
    movsd xmm4, xmm7        # maxrate = rate
.Lskip_update:
    
    inc rcx
    jmp .Lloop
    
.Lfound_max:
    # Check if maxrate != 0.0
    xorpd xmm6, xmm6
    ucomisd xmm4, xmm6
    je .Lreturn_dbl_max
    
    # return cfl / maxrate
    movsd xmm0, xmm3        # cfl
    divsd xmm0, xmm4        # cfl / maxrate
    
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
.Lone: .double 1.0
.Lmask_abs: .quad 0x7FFFFFFFFFFFFFFF
.Ldbl_max: .double 1.7976931348623157e+308
