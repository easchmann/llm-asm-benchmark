.globl spark_shockdetect
.text
spark_shockdetect:
    # Arguments:
    # rdi = n
    # rsi = q
    # rdx = tiny
    # rcx = shock
    
    # Guard against n < 1 (though spec says n >= 1)
    cmp $0, %rdi
    jle .return
    
    # We'll process each cell i from 0 to n-1
    # rax will be our loop counter i
    xor %rax, %rax
    
.loop_i:
    cmp %rax, %rdi
    jge .return
    
    # For cell i, we need to check cells i-1, i, i+1
    # Initialize minp = DBL_MAX and minc = DBL_MAX
    mov $0x7FF0000000000000, %r8   # DBL_MAX exponent bits
    movq %r8, %xmm0               # minp in xmm0
    movq %r8, %xmm1               # minc in xmm1
    
    # Loop through ii = i-1, i, i+1
    mov %rax, %r9
    sub $1, %r9                    # ii = i - 1
    
    mov $0, %r10                   # counter for ii loop (0, 1, 2)
    
.loop_ii:
    cmp $3, %r10
    jge .end_ii_loop
    
    # Calculate index for Q access: Q(ii, v) = q[7*(ii+1)+v]
    # ii + 1 = ii + G where G=1
    mov %r9, %r11
    add $1, %r11                   # r11 = ii + 1
    
    # Get pressure Q(ii, PRES) where PRES=4
    mov $7, %r12
    imul %r11, %r12                # r12 = 7*(ii+1)
    add $4, %r12                   # r12 = 7*(ii+1)+4 (PRES offset)
    movsd (%rsi, %r12, 8), %xmm2   # xmm2 = pressure
    
    # Update minp = min(minp, p)
    minsd %xmm2, %xmm0
    
    # Calculate sound speed c = sqrt(gamma * pressure / (r > tiny ? r : tiny))
    # Get density Q(ii, DENS) where DENS=0
    mov $7, %r12
    imul %r11, %r12                # r12 = 7*(ii+1)
    movsd (%rsi, %r12, 8), %xmm3   # xmm3 = density
    
    # Get gamma Q(ii, GAMC) where GAMC=5
    mov $7, %r12
    imul %r11, %r12
    add $5, %r12
    movsd (%rsi, %r12, 8), %xmm4   # xmm4 = gamma
    
    # Compare r with tiny
    movsd %rdx, %xmm5              # xmm5 = tiny
    comisd %xmm5, %xmm3            # compare density with tiny
    jbe .use_tiny
    movsd %xmm3, %xmm6             # use density
    jmp .calc_sound
.use_tiny:
    movsd %xmm5, %xmm6             # use tiny
.calc_sound:
    # c = sqrt(gamma * pressure / r_effective)
    movsd %xmm4, %xmm7
    mulsd %xmm2, %xmm7             # xmm7 = gamma * pressure
    divsd %xmm6, %xmm7             # xmm7 = gamma * pressure / r
    sqrtsd %xmm7, %xmm7            # xmm7 = sqrt(...)
    
    # Update minc = min(minc, c)
    minsd %xmm7, %xmm1
    
    # Next ii
    add $1, %r9
    add $1, %r10
    jmp .loop_ii
    
.end_ii_loop:
    # Now calculate divv = 0.5 * (Q(i+1, VELX) - Q(i-1, VELX))
    # VELX = 1
    # Q(i+1, VELX) = q[7*(i+1+1)+1] = q[7*i+14+1]
    mov %rax, %r11
    add $2, %r11                   # r11 = i+1+1
    mov $7, %r12
    imul %r11, %r12
    add $1, %r12                   # offset for VELX
    movsd (%rsi, %r12, 8), %xmm2   # xmm2 = Q(i+1, VELX)
    
    # Q(i-1, VELX) = q[7*(i-1+1)+1] = q[7*i+1]
    mov %rax, %r11                 # r11 = i
    mov $7, %r12
    imul %r11, %r12
    add $1, %r12                   # offset for VELX
    movsd (%rsi, %r12, 8), %xmm3   # xmm3 = Q(i-1, VELX)
    
    subsd %xmm3, %xmm2             # xmm2 = Q(i+1, VELX) - Q(i-1, VELX)
    movsd $0.5, %xmm3
    mulsd %xmm3, %xmm2             # xmm2 = 0.5 * (difference) = divv
    
    # Calculate gradp = 0.5 * (Q(i+1, PRES) - Q(i-1, PRES))
    # PRES = 4
    mov %rax, %r11
    add $2, %r11                   # r11 = i+2
    mov $7, %r12
    imul %r11, %r12
    add $4, %r12                   # offset for PRES
    movsd (%rsi, %r12, 8), %xmm4   # xmm4 = Q(i+1, PRES)
    
    mov %rax, %r11                 # r11 = i
    mov $7, %r12
    imul %r11, %r12
    add $4, %r12                   # offset for PRES
    movsd (%rsi, %r12, 8), %xmm5   # xmm5 = Q(i-1, PRES)
    
    subsd %xmm5, %xmm4             # xmm4 = Q(i+1, PRES) - Q(i-1, PRES)
    movsd $0.5, %xmm5
    mulsd %xmm5, %xmm4             # xmm4 = 0.5 * (difference)
    
    # Take absolute value of gradp
    mov $0x7FFFFFFFFFFFFFFF, %r11
    movq %r11, %xmm5
    andpd %xmm5, %xmm4             # xmm4 = |gradp|
    
    # Check condition 1: gradp >= 0.5 * minp
    movsd $0.5, %xmm5
    mulsd %xmm0, %xmm5             # xmm5 = 0.5 * minp
    comisd %xmm5, %xmm4            # compare |gradp| with 0.5*minp
    jb .shock_false                # if |gradp| < 0.5*minp, shock = 0
    
    # Check condition 2: -(0.1 * minc) >= divv
    # This means: divv <= -(0.1 * minc)
    movsd $0.1, %xmm5
    mulsd %xmm1, %xmm5             # xmm5 = 0.1 * minc
    mov $0x8000000000000000, %r11
    movq %r11, %xmm6
    xorpd %xmm6, %xmm5             # xmm5 = -(0.1 * minc)
    
    comisd %xmm2, %xmm5            # compare -(0.1*minc) with divv
    jbe .shock_false               # if -(0.1*minc) < divv, shock = 0
    
    # Both conditions true: shock[i] = 1
    mov $1, %r11
    jmp .store_shock
    
.shock_false:
    xor %r11, %r11                 # shock[i] = 0
    
.store_shock:
    # shock[i] = r11
    mov %r11, (%rcx, %rax, 8)
    
    # Next i
    add $1, %rax
    jmp .loop_i
    
.return:
    ret
