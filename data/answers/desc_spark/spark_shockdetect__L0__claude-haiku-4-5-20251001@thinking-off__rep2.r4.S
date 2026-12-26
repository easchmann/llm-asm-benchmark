.globl spark_shockdetect
.section .rodata
.align 8
dbl_max: .quad 0x7FF0000000000000
half: .double 0.5
tenth: .double 0.1
sign_mask: .quad 0x8000000000000000

.text
spark_shockdetect:
    # Arguments:
    # rdi = n
    # rsi = q
    # rdx = tiny (as double)
    # rcx = shock
    
    # Guard against n < 1
    cmp $0, %rdi
    jle .return
    
    # Load tiny into xmm7
    movq %rdx, %xmm7
    
    # Load constants
    lea dbl_max(%rip), %r8
    movsd (%r8), %xmm15             # xmm15 = DBL_MAX
    lea half(%rip), %r9
    movsd (%r9), %xmm14             # xmm14 = 0.5
    lea tenth(%rip), %r10
    movsd (%r10), %xmm13            # xmm13 = 0.1
    lea sign_mask(%rip), %r10
    movsd (%r10), %xmm12            # xmm12 = sign_mask for negation
    
    # rax = loop counter i
    xor %rax, %rax
    
.loop_i:
    cmp %rax, %rdi
    jge .return
    
    # Initialize minp = DBL_MAX and minc = DBL_MAX
    movsd %xmm15, %xmm0             # minp
    movsd %xmm15, %xmm1             # minc
    
    # Loop through ii = i-1, i, i+1
    mov %rax, %r11
    sub $1, %r11                    # ii = i - 1
    
    mov $0, %r10                    # counter for ii loop
    
.loop_ii:
    cmp $3, %r10
    jge .end_ii_loop
    
    # Calculate memory offset for Q(ii, DENS) and Q(ii, PRES)
    # Q(ii, v) = q[7*(ii+1)+v]
    mov %r11, %r12
    add $1, %r12                    # r12 = ii + 1
    mov %r12, %r13
    imul $7, %r13                   # r13 = 7*(ii+1)
    
    # Get density Q(ii, DENS) where DENS=0
    movsd (%rsi, %r13, 8), %xmm2    # xmm2 = density
    
    # Get pressure Q(ii, PRES) where PRES=4
    mov %r13, %r14
    add $4, %r14
    movsd (%rsi, %r14, 8), %xmm3    # xmm3 = pressure
    
    # Update minp = min(minp, pressure)
    minsd %xmm3, %xmm0
    
    # Get gamma Q(ii, GAMC) where GAMC=5
    mov %r13, %r14
    add $5, %r14
    movsd (%rsi, %r14, 8), %xmm4    # xmm4 = gamma
    
    # Calculate sound speed: sqrt(gamma * pressure / max(density, tiny))
    movsd %xmm2, %xmm5
    comisd %xmm7, %xmm5             # compare density with tiny
    ja .use_actual_density
    movsd %xmm7, %xmm5              # use tiny
.use_actual_density:
    movsd %xmm4, %xmm6
    mulsd %xmm3, %xmm6              # xmm6 = gamma * pressure
    divsd %xmm5, %xmm6              # xmm6 = gamma * pressure / density_or_tiny
    sqrtsd %xmm6, %xmm6             # xmm6 = sqrt(...)
    
    # Update minc = min(minc, c)
    minsd %xmm6, %xmm1
    
    # Next ii
    add $1, %r11
    add $1, %r10
    jmp .loop_ii
    
.end_ii_loop:
    # Now calculate divv = 0.5 * (Q(i+1, VELX) - Q(i-1, VELX))
    # VELX = 1
    
    # Q(i+1, VELX): index = 7*(i+1+1)+1 = 7*(i+2)+1
    mov %rax, %r11
    add $2, %r11
    imul $7, %r11
    add $1, %r11
    movsd (%rsi, %r11, 8), %xmm2    # xmm2 = Q(i+1, VELX)
    
    # Q(i-1, VELX): index = 7*(i-1+1)+1 = 7*i+1
    mov %rax, %r11
    imul $7, %r11
    add $1, %r11
    movsd (%rsi, %r11, 8), %xmm3    # xmm3 = Q(i-1, VELX)
    
    subsd %xmm3, %xmm2              # xmm2 = Q(i+1, VELX) - Q(i-1, VELX)
    mulsd %xmm14, %xmm2             # xmm2 = 0.5 * difference = divv
    
    # Calculate gradp = 0.5 * (Q(i+1, PRES) - Q(i-1, PRES))
    # PRES = 4
    
    # Q(i+1, PRES): index = 7*(i+2)+4
    mov %rax, %r11
    add $2, %r11
    imul $7, %r11
    add $4, %r11
    movsd (%rsi, %r11, 8), %xmm4    # xmm4 = Q(i+1, PRES)
    
    # Q(i-1, PRES): index = 7*i+4
    mov %rax, %r11
    imul $7, %r11
    add $4, %r11
    movsd (%rsi, %r11, 8), %xmm5    # xmm5 = Q(i-1, PRES)
    
    subsd %xmm5, %xmm4              # xmm4 = Q(i+1, PRES) - Q(i-1, PRES)
    mulsd %xmm14, %xmm4             # xmm4 = 0.5 * difference
    
    # Take absolute value of gradp
    andpd %xmm12, %xmm4             # xmm4 = |gradp| (masks out sign bit, but sign_mask is for negation)
    movq %xmm4, %r11
    and $0x7FFFFFFFFFFFFFFF, %r11   # clear sign bit for absolute value
    movq %r11, %xmm4
    
    # Check condition 1: |gradp| >= 0.5 * minp
    movsd %xmm0, %xmm6
    mulsd %xmm14, %xmm6             # xmm6 = 0.5 * minp
    comisd %xmm6, %xmm4             # compare |gradp| with 0.5*minp
    jb .shock_false                 # if |gradp| < 0.5*minp, shock = 0
    
    # Check condition 2: -(0.1 * minc) >= divv
    # This is equivalent to: divv <= -(0.1 * minc)
    movsd %xmm1, %xmm5
    mulsd %xmm13, %xmm5             # xmm5 = 0.1 * minc
    
    # Negate it using xorpd with sign_mask
    xorpd %xmm12, %xmm5             # xmm5 = -(0.1*minc)
    
    # Compare: is divv <= -(0.1*minc)?
    # comisd compares xmm5 with xmm2, sets flags
    # we need divv <= threshold, so compare threshold >= divv
    comisd %xmm2, %xmm5             # compare -(0.1*minc) with divv
    jbe .shock_false                # if -(0.1*minc) < divv, shock = 0
    
    # Both conditions true: shock[i] = 1
    mov $1, %r11
    jmp .store_shock
    
.shock_false:
    xor %r11, %r11                  # shock[i] = 0
    
.store_shock:
    # shock[i] = r11
    mov %r11, (%rcx, %rax, 8)
    
    # Next i
    add $1, %rax
    jmp .loop_i
    
.return:
    ret
