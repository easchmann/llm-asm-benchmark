.globl spark_cfldt
.text

spark_cfldt:
    # rdi = n
    # rsi = q (const double *)
    # xmm0 = dx
    # xmm1 = cfl
    
    # Validate input
    testq %rdi, %rdi
    jle .return_max
    
    # Precompute inv = 1.0 / dx
    movsd %xmm0, %xmm2
    movsd .LC0(%rip), %xmm3        # Load 1.0
    divsd %xmm2, %xmm3             # xmm3 = inv = 1.0 / dx
    
    xorpd %xmm4, %xmm4             # xmm4 = maxrate = 0.0
    xorq %rcx, %rcx                # rcx = i = 0
    
.loop:
    cmpq %rcx, %rdi
    jle .compute_result
    
    # c = q + 7 * i
    movq %rcx, %rax
    imulq $7, %rax
    leaq (%rsi,%rax,8), %rax
    
    # u = abs(c[VELX]) where VELX=1
    movsd 8(%rax), %xmm5           # xmm5 = c[VELX]
    xorpd %xmm6, %xmm6
    comisd %xmm5, %xmm6            # Compare 0.0 with c[VELX]
    jae .vel_positive              # Jump if 0.0 >= c[VELX], i.e., c[VELX] < 0
    movsd %xmm5, %xmm6
    xorpd %xmm7, %xmm7
    subsd %xmm6, %xmm7             # xmm7 = -c[VELX]
    movsd %xmm7, %xmm5
    jmp .vel_done
.vel_positive:
    # xmm5 already contains c[VELX], and it's >= 0
.vel_done:
    # xmm5 = u = |c[VELX]|
    
    # sqrt(c[GAMC] * c[PRES] / c[DENS])
    # DENS=0, PRES=4, GAMC=5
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
    incq %rcx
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

.dbl_max:
    .double 1.7976931348623157e+308
