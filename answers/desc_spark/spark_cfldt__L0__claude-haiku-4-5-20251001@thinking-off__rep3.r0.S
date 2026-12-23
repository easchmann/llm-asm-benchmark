.global spark_cfldt
.text

spark_cfldt:
    # rdi = n
    # rsi = q (const double *)
    # xmm0 = dx
    # xmm1 = cfl
    
    # Validate input
    test rdi, rdi
    jle .return_max
    
    # Precompute inv = 1.0 / dx
    movsd %xmm0, %xmm2
    movsd .LC0(%rip), %xmm3        # Load 1.0
    divsd %xmm2, %xmm3             # xmm3 = inv = 1.0 / dx
    
    xorpd %xmm4, %xmm4             # xmm4 = maxrate = 0.0
    xorpd %xmm5, %xmm5             # xmm5 = working register
    xor rcx, rcx                    # rcx = i = 0
    
.loop:
    cmp rcx, rdi
    jge .compute_result
    
    # c = q + 7 * i
    mov rax, rcx
    imul rax, $7
    lea rax, [rsi + rax*8]
    
    # u = abs(c[VELX]) where VELX=1
    movsd 8(%rax), %xmm5           # xmm5 = c[VELX]
    movsd %xmm5, %xmm6
    xorpd %xmm7, %xmm7
    cmpltsd %xmm5, %xmm7           # xmm7 = -1 if c[VELX] < 0, else 0
    
    # Absolute value
    movsd %xmm5, %xmm6
    xorpd %xmm8, %xmm8
    subsd %xmm6, %xmm8             # xmm8 = -c[VELX]
    movapd %xmm5, %xmm9
    andpd .signmask(%rip), %xmm5   # Clear sign bit for abs
    
    # Actually compute abs more directly
    movsd 8(%rax), %xmm5           # xmm5 = c[VELX]
    movsd %xmm5, %xmm6
    movsd .sign_bit(%rip), %xmm7
    andpd %xmm7, %xmm6             # xmm6 = sign bit of c[VELX]
    andnpd %xmm5, %xmm7            # xmm7 = |c[VELX]|
    
    # Simpler: use minsd/maxsd or just conditional
    movsd 8(%rax), %xmm5           # xmm5 = c[VELX]
    xorpd %xmm6, %xmm6
    comisd %xmm5, %xmm6
    jbe .vel_positive
    negsd %xmm5
.vel_positive:
    # xmm5 = u = |c[VELX]|
    
    # sqrt(c[GAMC] * c[PRES] / c[DENS])
    # GAMC=5, PRES=4, DENS=0
    movsd 0(%rax), %xmm6           # xmm6 = c[DENS]
    movsd 32(%rax), %xmm7          # xmm7 = c[PRES] (4*8)
    movsd 40(%rax), %xmm8          # xmm8 = c[GAMC] (5*8)
    
    mulsd %xmm8, %xmm7             # xmm7 = c[GAMC] * c[PRES]
    divsd %xmm6, %xmm7             # xmm7 = c[GAMC] * c[PRES] / c[DENS]
    sqrtsd %xmm7, %xmm7            # xmm7 = sqrt(...)
    
    addsd %xmm7, %xmm5             # xmm5 = u + sqrt(...)
    mulsd %xmm3, %xmm5             # xmm5 = rate = (u + sqrt(...)) * inv
    
    # Compare rate * cfl with maxrate * cfl
    movsd %xmm5, %xmm6
    mulsd %xmm1, %xmm6             # xmm6 = rate * cfl
    
    movsd %xmm4, %xmm7
    mulsd %xmm1, %xmm7             # xmm7 = maxrate * cfl
    
    comisd %xmm7, %xmm6
    jbe .no_update
    movsd %xmm5, %xmm4             # maxrate = rate
.no_update:
    inc rcx
    jmp .loop
    
.compute_result:
    # Check if maxrate != 0.0
    xorpd %xmm5, %xmm5
    ucomisd %xmm5, %xmm4
    je .return_max_double
    
    # Return cfl / maxrate
    movsd %xmm1, %xmm0
    divsd %xmm4, %xmm0
    ret
    
.return_max_double:
    # Return DBL_MAX
    movsd .dbl_max(%rip), %xmm0
    ret
    
.return_max:
    movsd .dbl_max(%rip), %xmm0
    ret

.section .rodata
.align 8
.LC0:
    .double 1.0

.sign_bit:
    .quad 0x8000000000000000

.signmask:
    .quad 0x7FFFFFFFFFFFFFFF

.dbl_max:
    .double 1.7976931348623157e+308
