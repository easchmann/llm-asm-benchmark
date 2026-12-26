.globl spark_shockdetect
.section .rodata
.align 8
dbl_max: .quad 0x7FF0000000000000
half: .double 0.5
tenth: .double 0.1
sign_mask: .quad 0x7FFFFFFFFFFFFFFF
neg_one_mask: .quad 0x8000000000000000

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
    
    # rax will be our loop counter i
    xor %rax, %rax
    
.loop_i:
    cmp %rax, %rdi
    jge .return
    
    # Initialize minp = DBL_MAX and minc = DBL_MAX
    lea dbl_max(%rip), %r8
    movsd (%r8), %xmm0              # minp in xmm0
    movsd (%r8), %xmm1              # minc in xmm1
    
    # Loop through ii = i-1, i, i+1
    mov %rax, %r9
    sub $1, %r9                     # ii = i - 1
    
    mov $0, %r10                    # counter for ii loop (0, 1, 2)
    
.loop_ii:
    cmp $3, %r10
    jge .end_ii_loop
    
    # Calculate index for Q access: Q(ii, v) = q[7*(ii+1)+v]
    mov %r9, %r11
    add $1, %r11                    # r11 = ii + 1 (ii + G where G=1)
    
    # Get pressure Q(ii, PRES) where PRES=4
    mov $7, %r12
    imul %r11, %r12                 # r12 = 7*(ii+1)
    add $4, %r12                    # r12 = 7*(ii+1)+4 (PRES offset)
    movsd (%rsi, %r12, 8), %xmm2    # xmm2 = pressure
    
    # Update minp = min(minp, p)
    minsd %xmm2, %xmm0
    
    # Calculate sound speed c = sqrt(gamma * pressure / (r > tiny ? r : tiny))
    # Get density Q(ii, DENS) where DENS=0
    mov $7, %r12
    imul %r11, %r12                 # r12 = 7*(ii+1)
    movsd (%rsi, %r12, 8), %xmm3    # xmm3 = density
    
    # Get gamma Q(ii, GAMC) where GAMC=5
    mov $7, %r12
    imul %r11, %r12
    add $5, %r12
    movsd (%rsi, %r12, 8), %xmm4    # xmm4 = gamma
    
    # Compare r with tiny
    movsd %xmm3, %xmm5
    comisd %xmm5, %xmm5             # check if density is NaN
    movsd %rdx, %xmm6               # xmm6 = tiny (move as 64-bit int bits)
    
    # Actually load tiny properly
    mov %rdx, %r13
    movq %r13, %xmm6                # xmm6 = tiny
    
    comisd %xmm6, %xmm3             # compare density with tiny
    ja .use_density                 # if density > tiny, use density
    movsd %xmm6, %xmm7              # use tiny
    jmp .calc_sound
.use_density:
    movsd %xmm3, %xmm7              # use density
.calc_sound:
    # c = sqrt(gamma * pressure / r_effective)
    movsd %xmm4, %xmm8
    mulsd %xmm2, %xmm8              # xmm8 = gamma * pressure
    divsd %xmm7, %xmm8              # xmm8 = gamma * pressure / r
    sqrtsd %xmm8, %xmm8             # xmm8 = sqrt(...)
    
    # Update minc = min(minc, c)
    minsd %xmm8, %xmm1
    
    # Next ii
    add $1, %r9
    add $1, %r10
    jmp .loop_ii
    
.end_ii_loop:
    # Now calculate divv = 0.5 * (Q(i+1, VELX) - Q(i-1, VELX))
    # VELX = 1
    # Q(i+1, VELX) at index i+1+1 = i+2
    mov %rax, %r11
    add $2, %r11                    # r11 = i+2
    mov $7, %r12
    imul %r11, %r12
    add $1, %r12                    # offset for VELX
    movsd (%rsi, %r12, 8), %xmm2    # xmm2 = Q(i+1, VELX)
    
    # Q(i-1, VELX) at index i-1+1 = i
    mov %rax, %r11                  # r11 = i
    mov $7, %r12
    imul %r11, %r12
    add $1, %r12                    # offset for VELX
    movsd (%rsi, %r12, 8), %xmm3    # xmm3 = Q(i-1, VELX)
    
    subsd %xmm3, %xmm2              # xmm2 = Q(i+1, VELX) - Q(i-1, VELX)
    lea half(%rip), %r11
    movsd (%r11), %xmm3
    mulsd %xmm3, %xmm2              # xmm2 = 0.5 * (difference) = divv
    
    # Calculate gradp = 0.5 * (Q(i+1, PRES) - Q(i-1, PRES))
    # PRES = 4
    mov %rax, %r11
    add $2, %r11                    # r11 = i+2
    mov $7, %r12
    imul %r11, %r12
    add $4, %r12                    # offset for PRES
    movsd (%rsi, %r12, 8), %xmm4    # xmm4 = Q(i+1, PRES)
    
    mov %rax, %r11                  # r11 = i
    mov $7, %r12
    imul %r11, %r12
    add $4, %r12                    # offset for PRES
    movsd (%rsi, %r12, 8), %xmm5    # xmm5 = Q(i-1, PRES)
    
    subsd %xmm5, %xmm4              # xmm4 = Q(i+1, PRES) - Q(i-1, PRES)
    lea half(%rip), %r11
    movsd (%r11), %xmm5
    mulsd %xmm5, %xmm4              # xmm4 = 0.5 * (difference)
    
    # Take absolute value of gradp
    lea sign_mask(%rip), %r11
    movsd (%r11), %xmm5
    andpd %xmm5, %xmm4              # xmm4 = |gradp|
    
    # Check condition 1: gradp >= 0.5 * minp
    lea half(%rip), %r11
    movsd (%r11), %xmm5
    mulsd %xmm0, %xmm5              # xmm5 = 0.5 * minp
    comisd %xmm5, %xmm4             # compare |gradp| with 0.5*minp
    jb .shock_false                 # if |gradp| < 0.5*minp, shock = 0
    
    # Check condition 2: -(0.1 * minc) >= divv
    # This means: divv <= -(0.1 * minc)
    lea tenth(%rip), %r11
    movsd (%r11), %xmm5
    mulsd %xmm1, %xmm5              # xmm5 = 0.1 * minc
    lea neg_one_mask(%rip), %r11
    movsd (%r11), %xmm6
    xorpd %xmm6, %xmm5              # xmm5 = -(0.1 * minc)
    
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
