.globl spark_shockdetect
.section .text
spark_shockdetect:
    # Arguments:
    # rdi = n
    # rsi = q (pointer to double array)
    # xmm0 = tiny (passed as double)
    # rdx = shock (pointer to long array)
    
    push %rbp
    mov %rsp, %rbp
    sub $16, %rsp            # Local space for tiny
    
    # Save arguments
    mov %rdi, %r8            # r8 = n
    mov %rsi, %r9            # r9 = q
    movsd %xmm0, -8(%rbp)    # store tiny on stack
    mov %rdx, %r10           # r10 = shock
    
    # Check n >= 1
    test %r8, %r8
    jle .Ldone
    
    xor %r11, %r11           # r11 = i (loop counter)
    
.Lloop_i:
    cmp %r8, %r11
    jge .Ldone
    
    # Initialize minp and minc to DBL_MAX
    movsd .Ldbl_max(%rip), %xmm1   # xmm1 = DBL_MAX (minp)
    movsd .Ldbl_max(%rip), %xmm2   # xmm2 = DBL_MAX (minc)
    
    # Inner loop: ii from i-1 to i+1
    mov %r11, %rax
    sub $1, %rax             # rax = ii = i - 1
    
.Lloop_ii:
    cmp $2, %rax
    jg .Lloop_ii_end
    
    # ii is in range [i-1, i+1]
    # Calculate index into q array: q[7 * (ii + 1) + v]
    # Offset in bytes: (7 * (ii + 1) + v) * 8
    
    mov %rax, %rcx           # rcx = ii
    add %r11, %rcx           # rcx = ii + i
    mov %rcx, %rcx           # copy
    add $1, %rcx             # rcx = ii + i + 1 (should be ii + 1)
    
    # Actually, let me recalculate correctly:
    # ii ranges from i-1 to i+1
    # We want ii + 1, which ranges from i to i+2
    mov %r11, %rcx
    add %rax, %rcx           # rcx = i + ii = i + (i-1) to i + (i+1)
    
    # Let me be more careful. ii is stored in %rax
    # ii goes from (i-1) to (i+1)
    # rax starts as i-1, then becomes i, then i+1
    mov %rax, %rcx
    add $1, %rcx             # rcx = ii + 1
    imul $56, %rcx           # rcx = (ii + 1) * 56 = (ii+1)*7*8 (offset in bytes)
    
    # Get pressure Q(ii, PRES) where PRES = 4
    movsd 32(%r9,%rcx), %xmm3   # xmm3 = Q(ii, PRES) at offset (ii+1)*56 + 4*8
    
    # Compute sound speed: sqrt(gamma * pres / max(dens, tiny))
    movsd (%r9,%rcx), %xmm4     # xmm4 = Q(ii, DENS)
    movsd -8(%rbp), %xmm5       # xmm5 = tiny
    
    # max(dens, tiny)
    comisd %xmm5, %xmm4
    ja .Luse_dens
    movsd %xmm5, %xmm4          # xmm4 = tiny
    jmp .Lcompute_sound
    
.Luse_dens:
    # xmm4 already has dens
    
.Lcompute_sound:
    movsd 40(%r9,%rcx), %xmm6   # xmm6 = Q(ii, GAMC)
    mulsd %xmm3, %xmm6          # xmm6 = gamma * pres
    divsd %xmm4, %xmm6          # xmm6 = gamma * pres / dens
    sqrtsd %xmm6, %xmm6         # xmm6 = sqrt(...) (sound speed)
    
    # Update minp = min(minp, p)
    comisd %xmm3, %xmm1
    jbe .Lskip_minp_update
    movsd %xmm3, %xmm1
.Lskip_minp_update:
    
    # Update minc = min(minc, c)
    comisd %xmm6, %xmm2
    jbe .Lskip_minc_update
    movsd %xmm6, %xmm2
.Lskip_minc_update:
    
    add $1, %rax             # increment ii
    jmp .Lloop_ii
    
.Lloop_ii_end:
    
    # Compute divv = 0.5 * (Q(i+1, VELX) - Q(i-1, VELX))
    # VELX = 1
    
    # Q(i+1, VELX): ii = i+1, offset = (i+1+1)*56 + 1*8 = (i+2)*56 + 8
    mov %r11, %rax
    add $2, %rax             # rax = i + 2
    imul $56, %rax           # rax = (i+2)*56
    movsd 8(%r9,%rax), %xmm3    # xmm3 = Q(i+1, VELX)
    
    # Q(i-1, VELX): ii = i-1, offset = (i-1+1)*56 + 1*8 = i*56 + 8
    mov %r11, %rax           # rax = i
    imul $56, %rax           # rax = i * 56
    movsd 8(%r9,%rax), %xmm4    # xmm4 = Q(i-1, VELX)
    
    subsd %xmm4, %xmm3       # xmm3 = Q(i+1, VELX) - Q(i-1, VELX)
    mulsd .Lhalf(%rip), %xmm3   # xmm3 = 0.5 * (...) (divv)
    
    # Compute gradp = 0.5 * (Q(i+1, PRES) - Q(i-1, PRES))
    mov %r11, %rax
    add $2, %rax
    imul $56, %rax
    movsd 32(%r9,%rax), %xmm4   # xmm4 = Q(i+1, PRES)
    
    mov %r11, %rax
    imul $56, %rax
    movsd 32(%r9,%rax), %xmm5   # xmm5 = Q(i-1, PRES)
    
    subsd %xmm5, %xmm4       # xmm4 = Q(i+1, PRES) - Q(i-1, PRES)
    mulsd .Lhalf(%rip), %xmm4   # xmm4 = 0.5 * (...)
    
    # gradp = abs(gradp)
    movapd %xmm4, %xmm5
    xorpd %xmm6, %xmm6      # xmm6 = 0.0
    comisd %xmm6, %xmm5
    jae .Lgradp_positive
    # negate by XORing with sign mask
    movsd .Lsign_mask(%rip), %xmm7
    xorpd %xmm7, %xmm5
.Lgradp_positive:
    # xmm5 = abs(gradp)
    
    # Compute thresholds
    movsd %xmm1, %xmm7
    mulsd .Lhalf(%rip), %xmm7   # xmm7 = 0.5 * minp
    
    # xmm8 = -0.1 * minc
    movsd %xmm2, %xmm8
    mulsd .Lneg_0_1(%rip), %xmm8
    
    # Check: gradp >= 0.5 * minp && -0.1 * minc >= divv
    xor %rcx, %rcx           # rcx = 0 (shock = false)
    
    comisd %xmm7, %xmm5
    jb .Lnot_shocked
    
    comisd %xmm3, %xmm8
    jb .Lnot_shocked
    
    mov $1, %rcx             # rcx = 1 (shock = true)
    
.Lnot_shocked:
    # Store shock[i] = rcx
    mov %rcx, (%r10,%r11,8)
    
    inc %r11
    jmp .Lloop_i
    
.Ldone:
    mov %rbp, %rsp
    pop %rbp
    ret

.section .rodata
.align 8
.Ldbl_max:   .quad 0x7fefffffffffffff
.Lhalf:      .quad 0x3fe0000000000000
.Lneg_0_1:   .quad 0xbfb999999999999a
.Lsign_mask: .quad 0x8000000000000000
