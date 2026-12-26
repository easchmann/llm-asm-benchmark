.globl spark_shockdetect
spark_shockdetect:
    # Arguments:
    # rdi = n
    # rsi = q (base address)
    # xmm0 = tiny
    # rdx = shock (output array)
    
    movsd %xmm0, %xmm15  # Preserve tiny in xmm15
    
    xor %r8, %r8  # i = 0
    
.loop_i:
    cmp %r8, %rdi
    jge .end_loop_i  # if i >= n, done
    
    # Initialize minp and minc to DBL_MAX
    movsd .dbl_max(%rip), %xmm1  # minp
    movsd .dbl_max(%rip), %xmm2  # minc
    
    # Inner loop: process cells ii = i-1, i, i+1
    mov $-1, %r9  # offset: -1, 0, +1
    
.loop_ii:
    cmp $2, %r9
    jg .end_loop_ii
    
    # Calculate cell index: ii = i + r9
    mov %r8, %r10
    add %r9, %r10  # r10 = i + r9 = ii
    
    # Calculate byte offset for cell ii: 56 * (ii + 1)
    mov %r10, %r11
    add $1, %r11
    imul $56, %r11
    
    # Load pressure and update minp
    movsd 32(%rsi, %r11), %xmm3  # PRES at offset 4*8=32
    minsd %xmm3, %xmm1
    
    # Load density and gamma for sound speed calculation
    movsd 0(%rsi, %r11), %xmm4   # DENS at offset 0
    movsd 40(%rsi, %r11), %xmm5  # GAMC at offset 5*8=40
    
    # Calculate sound speed: sqrt(gamma * pressure / max(dens, tiny))
    maxsd %xmm15, %xmm4  # max(dens, tiny)
    movsd %xmm3, %xmm6
    mulsd %xmm5, %xmm6  # gamma * pressure
    divsd %xmm4, %xmm6  # / max(dens, tiny)
    sqrtsd %xmm6, %xmm6  # sqrt
    
    # Update minc
    minsd %xmm6, %xmm2
    
    inc %r9
    jmp .loop_ii
    
.end_loop_ii:
    
    # Calculate divv = 0.5 * (Q(i+1, VELX) - Q(i-1, VELX))
    # Q(i+1, VELX) at byte offset 56*(i+2) + 8
    mov %r8, %r10
    add $2, %r10
    imul $56, %r10
    movsd 8(%rsi, %r10), %xmm3  # Q(i+1, VELX)
    
    # Q(i-1, VELX) at byte offset 56*i + 8
    mov %r8, %r10
    imul $56, %r10
    movsd 8(%rsi, %r10), %xmm4  # Q(i-1, VELX)
    
    subsd %xmm4, %xmm3
    mulsd .half(%rip), %xmm3  # divv = 0.5 * (...)
    
    # Calculate gradp = 0.5 * |Q(i+1, PRES) - Q(i-1, PRES)|
    mov %r8, %r10
    add $2, %r10
    imul $56, %r10
    movsd 32(%rsi, %r10), %xmm4  # Q(i+1, PRES)
    
    mov %r8, %r10
    imul $56, %r10
    movsd 32(%rsi, %r10), %xmm5  # Q(i-1, PRES)
    
    subsd %xmm5, %xmm4
    
    # Take absolute value
    movsd %xmm4, %xmm6
    xorpd %xmm7, %xmm7
    comisd %xmm7, %xmm6
    jnc .abs_skip
    mulsd .minus_one(%rip), %xmm4
.abs_skip:
    
    movsd %xmm4, %xmm6
    mulsd .half(%rip), %xmm6  # gradp = 0.5 * |...|
    
    # Condition 1: gradp >= 0.5 * minp
    movsd %xmm1, %xmm7
    mulsd .half(%rip), %xmm7  # 0.5 * minp
    
    comisd %xmm6, %xmm7  # compare 0.5*minp with gradp
    setbe %r10b  # set if 0.5*minp <= gradp
    
    # Condition 2: -(0.1 * minc) >= divv
    movsd %xmm2, %xmm7
    mulsd .point_one(%rip), %xmm7
    mulsd .minus_one(%rip), %xmm7  # -(0.1 * minc)
    
    comisd %xmm3, %xmm7  # compare -(0.1*minc) with divv
    setae %r11b  # set if -(0.1*minc) >= divv
    
    # Result = cond1 && cond2
    movzx %r10b, %r10
    movzx %r11b, %r11
    and %r11, %r10
    mov %r10, (%rdx, %r8, 8)
    
    inc %r8
    jmp .loop_i
    
.end_loop_i:
    ret

.section .rodata
.dbl_max:
    .double 1.7976931348623157e+308
.half:
    .double 0.5
.point_one:
    .double 0.1
.minus_one:
    .double -1.0
