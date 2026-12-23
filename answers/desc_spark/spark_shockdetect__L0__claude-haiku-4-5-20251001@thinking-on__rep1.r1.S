.globl spark_shockdetect

spark_shockdetect:
    # rdi = n (long)
    # rsi = q (const double *)
    # xmm0 = tiny (double)
    # rdx = shock (long *)
    
    test %rdi, %rdi
    jz .Lend
    
    push %rbp
    mov %rsp, %rbp
    sub $8, %rsp
    movsd %xmm0, (%rsp)  # Save tiny on stack
    
    xor %r8, %r8         # i = 0
    
.Louter:
    cmp %r8, %rdi
    jge .Lexit
    
    # Initialize minp and minc to +infinity
    movsd .Linf(%rip), %xmm2
    movsd .Linf(%rip), %xmm3
    
    # Inner loop: for ii in [i-1, i, i+1]
    lea -1(%r8), %r9     # ii = i - 1
    mov $3, %r10d        # 3 iterations
    
.Linner:
    test %r10d, %r10d
    jz .Lindone
    
    # Get pressure: Q(ii, PRES) where PRES=4
    # Offset = 56*(ii+1) + 32 = 56*ii + 56 + 32
    mov %r9, %r11
    add $1, %r11
    imul $56, %r11       # 56 = 7*8
    add $32, %r11        # 32 = 4*8
    
    movsd (%rsi, %r11), %xmm4  # pressure
    
    # Update minp
    comisd %xmm4, %xmm2
    jbe .Lnominp
    movsd %xmm4, %xmm2
.Lnominp:
    
    # Get density and gamma for cell ii
    mov %r9, %r11
    add $1, %r11
    imul $56, %r11
    
    movsd (%rsi, %r11), %xmm5   # density (field 0)
    movsd 40(%rsi, %r11), %xmm6 # gamma (field 5, offset 40=5*8)
    
    # sound = sqrt(gamma * pressure / max(density, tiny))
    movsd (%rsp), %xmm7  # tiny
    comisd %xmm7, %xmm5
    ja .Ldok
    movsd %xmm7, %xmm5
.Ldok:
    
    movsd %xmm4, %xmm8  # pressure
    mulsd %xmm6, %xmm8  # gamma * pressure
    divsd %xmm5, %xmm8  # / density
    sqrtsd %xmm8, %xmm8 # sqrt
    
    # Update minc
    comisd %xmm8, %xmm3
    jbe .Lnominc
    movsd %xmm8, %xmm3
.Lnominc:
    
    inc %r9
    dec %r10d
    jmp .Linner
    
.Lindone:
    # Calculate divv = 0.5 * (Q(i+1, VELX) - Q(i-1, VELX))
    # Q(i+1, VELX) at offset 56*(i+2) + 8
    mov %r8, %r9
    add $2, %r9
    imul $56, %r9
    add $8, %r9          # VELX field offset
    
    movsd (%rsi, %r9), %xmm4
    
    # Q(i-1, VELX) at offset 56*i + 8
    mov %r8, %r9
    imul $56, %r9
    add $8, %r9
    
    movsd (%rsi, %r9), %xmm5
    
    subsd %xmm5, %xmm4   # Q(i+1, VELX) - Q(i-1, VELX)
    
    movsd .Lhalf(%rip), %xmm5
    mulsd %xmm5, %xmm4   # divv = 0.5 * ...
    
    # Calculate gradp = 0.5 * (Q(i+1, PRES) - Q(i-1, PRES))
    # Q(i+1, PRES) at offset 56*(i+2) + 32
    mov %r8, %r9
    add $2, %r9
    imul $56, %r9
    add $32, %r9         # PRES field offset
    
    movsd (%rsi, %r9), %xmm6
    
    # Q(i-1, PRES) at offset 56*i + 32
    mov %r8, %r9
    imul $56, %r9
    add $32, %r9
    
    movsd (%rsi, %r9), %xmm7
    
    subsd %xmm7, %xmm6   # Q(i+1, PRES) - Q(i-1, PRES)
    mulsd %xmm5, %xmm6   # gradp = 0.5 * ...
    
    # Take absolute value of gradp
    andpd .Labs(%rip), %xmm6
    
    # Check condition 1: gradp >= 0.5 * minp
    movsd %xmm2, %xmm7
    mulsd %xmm5, %xmm7   # 0.5 * minp
    
    comisd %xmm7, %xmm6  # Compare gradp with 0.5*minp
    jb .Lshock0          # Jump if gradp < 0.5*minp
    
    # Check condition 2: -(0.1 * minc) >= divv
    movsd .Lpoint1(%rip), %xmm7
    mulsd %xmm3, %xmm7   # 0.1 * minc
    xorpd .Lsignbit(%rip), %xmm7  # Negate to get -(0.1*minc)
    
    comisd %xmm4, %xmm7  # Compare -(0.1*minc) with divv
    jb .Lshock0          # Jump if -(0.1*minc) < divv
    
    # Both conditions are true: shock[i] = 1
    movq $1, (%rdx, %r8, 8)
    jmp .Lnext
    
.Lshock0:
    # shock[i] = 0
    movq $0, (%rdx, %r8, 8)
    
.Lnext:
    inc %r8
    jmp .Louter
    
.Lexit:
    add $8, %rsp
    pop %rbp
    
.Lend:
    ret

.section .rodata
.align 8
.Linf:      .quad 0x7ff0000000000000
.Lhalf:     .double 0.5
.Lpoint1:   .double 0.1
.Labs:      .quad 0x7fffffffffffffff
.Lsignbit:  .quad 0x8000000000000000
