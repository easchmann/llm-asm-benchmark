.globl spark_cfldt
.text

spark_cfldt:
    # rdi = n
    # rsi = q (const double *)
    # xmm0 = dx (passed as first float arg)
    # xmm1 = cfl (passed as second float arg)
    
    # Precompute inv = 1.0 / dx
    movsd .LC1(%rip), %xmm2        # Load 1.0
    divsd %xmm0, %xmm2             # xmm2 = inv = 1.0 / dx
    
    xorpd %xmm3, %xmm3             # xmm3 = maxrate = 0.0
    xorq %rcx, %rcx                # rcx = i = 0
    
.loop:
    cmpq %rcx, %rdi
    jge .loop_body
    jmp .compute_result
    
.loop_body:
    # c = q + 7 * i (in terms of doubles)
    # Byte offset: (7*i)*8 = 56*i
    movq %rcx, %rax
    imulq $56, %rax                # rax = byte offset for c
    addq %rsi, %rax                # rax = address of c
    
    # u = abs(c[VELX]) where VELX=1
    # c[1] is at offset 8 bytes from c
    movsd 8(%rax), %xmm4           # xmm4 = c[VELX]
    
    # Compute absolute value
    movsd %xmm4, %xmm5
    xorpd %xmm6, %xmm6
    comisd %xmm6, %xmm5            # Compare c[VELX] with 0.0
    jae .vel_is_nonneg
    
    # c[VELX] < 0, so negate it
    xorpd %xmm7, %xmm7
    subsd %xmm5, %xmm7             # xmm7 = 0.0 - c[VELX] = -c[VELX]
    movsd %xmm7, %xmm5
    jmp .vel_done
    
.vel_is_nonneg:
    # xmm5 already has c[VELX] and it's >= 0
    
.vel_done:
    # xmm5 = u = |c[VELX]|
    
    # Calculate sqrt(c[GAMC] * c[PRES] / c[DENS])
    # DENS=0, PRES=4, GAMC=5
    movsd 0(%rax), %xmm6           # xmm6 = c[DENS] (offset 0)
    movsd 32(%rax), %xmm7          # xmm7 = c[PRES] (offset 4*8=32)
    movsd 40(%rax), %xmm8          # xmm8 = c[GAMC] (offset 5*8=40)
    
    mulsd %xmm8, %xmm7             # xmm7 = c[GAMC] * c[PRES]
    divsd %xmm6, %xmm7             # xmm7 = c[GAMC] * c[PRES] / c[DENS]
    sqrtsd %xmm7, %xmm7            # xmm7 = sqrt(...)
    
    addsd %xmm7, %xmm5             # xmm5 = u + sqrt(...)
    mulsd %xmm2, %xmm5             # xmm5 = rate = (u + sqrt(...)) * inv
    
    # Update maxrate if rate > maxrate
    comisd %xmm3, %xmm5            # Compare rate with maxrate
    jbe .no_update                 # If rate <= maxrate, skip update
    movsd %xmm5, %xmm3             # maxrate = rate
    
.no_update:
    incq %rcx
    jmp .loop
    
.compute_result:
    # Check if maxrate != 0.0
    xorpd %xmm4, %xmm4
    ucomisd %xmm4, %xmm3           # Compare maxrate with 0.0
    je .return_max_double
    
    # Return cfl / maxrate
    movsd %xmm1, %xmm0
    divsd %xmm3, %xmm0
    ret
    
.return_max_double:
    # Return DBL_MAX
    movsd .LC_dbl_max(%rip), %xmm0
    ret

.section .rodata
.align 8
.LC1:
    .double 1.0

.LC_dbl_max:
    .double 1.7976931348623157e+308
