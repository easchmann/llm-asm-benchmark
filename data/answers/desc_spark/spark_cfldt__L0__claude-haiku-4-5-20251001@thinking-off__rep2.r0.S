.text
.globl spark_cfldt

spark_cfldt:
    # rdi = n
    # rsi = q
    # xmm0 = dx
    # xmm1 = cfl
    
    # Calculate inv = 1.0 / dx
    movsd $1.0, %xmm2
    divsd %xmm0, %xmm2
    
    # Initialize maxrate = 0.0
    xorpd %xmm3, %xmm3
    
    xor %rcx, %rcx              # rcx = i = 0
    
.Lloop:
    cmp %rcx, %rdi
    jle .Lloop_end
    
    # c = q + 7 * i
    mov %rcx, %rax
    imul $7, %rax
    lea (%rsi, %rax, 8), %r8
    
    # Load values
    movsd (%r8), %xmm4          # density
    movsd 8(%r8), %xmm5         # VELX
    movsd 32(%r8), %xmm6        # PRES
    movsd 40(%r8), %xmm7        # GAMC
    
    # u = abs(VELX)
    movsd %xmm5, %xmm8
    movq %xmm8, %rax
    mov $0x7FFFFFFFFFFFFFFF, %rdx
    and %rdx, %rax
    movq %rax, %xmm8
    
    # sqrt(gamma * pres / dens)
    movsd %xmm7, %xmm10
    mulsd %xmm6, %xmm10
    divsd %xmm4, %xmm10
    sqrtsd %xmm10, %xmm10
    
    # rate = (u + sqrt(...)) * inv
    addsd %xmm8, %xmm10
    mulsd %xmm2, %xmm10
    
    # if (rate * cfl > maxrate * cfl) maxrate = rate
    movsd %xmm10, %xmm11
    mulsd %xmm1, %xmm11
    
    movsd %xmm3, %xmm12
    mulsd %xmm1, %xmm12
    
    ucomisd %xmm12, %xmm11
    jbe .Lno_update
    movsd %xmm10, %xmm3
    
.Lno_update:
    add $1, %rcx
    jmp .Lloop
    
.Lloop_end:
    # if (maxrate != 0.0) return cfl / maxrate else DBL_MAX
    xorpd %xmm4, %xmm4
    ucomisd %xmm4, %xmm3
    je .Lreturn_dbg_max
    
    movsd %xmm1, %xmm0
    divsd %xmm3, %xmm0
    ret
    
.Lreturn_dbg_max:
    mov $0x7FEFFFFFFFFFFFFF, %rax
    movq %rax, %xmm0
    ret
