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
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save arguments
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13           # r13 = q
    movsd %xmm0, -8(%rbp)    # store tiny on stack
    mov %rdx, %r14           # r14 = shock
    
    # Check n >= 1
    test %r12, %r12
    jle .Ldone
    
    xor %r15, %r15           # r15 = i (loop counter)
    
.Lloop_i:
    cmp %r12, %r15
    jge .Ldone
    
    # Initialize minp and minc to DBL_MAX
    movsd .Ldbl_max(%rip), %xmm1   # xmm1 = DBL_MAX (minp)
    movsd .Ldbl_max(%rip), %xmm2   # xmm2 = DBL_MAX (minc)
    
    # Inner loop: ii from i-1 to i+1
    mov %r15, %r8
    sub $1, %r8              # r8 = ii = i - 1
    
.Lloop_ii:
    cmp $1, %r8
    jg .Lloop_ii_end
    add %r15, %r8            # r8 goes from i-1 to i+1
    cmp %r15, %r8
    jg .Lloop_ii_end
    
.Lloop_ii_body:
    # Get Q(ii, PRES) and sound(q, ii, tiny)
    # Q(ii, v) = q[7 * (ii + 1) + v]
    
    mov %r8, %rax
    add $1, %rax             # rax = ii + 1
    imul $56, %rax           # rax = (ii + 1) * 7 * 8 bytes
    
    # Get pressure Q(ii, PRES) where PRES = 4
    movsd 32(%r13,%rax), %xmm3   # xmm3 = Q(ii, PRES) at offset 4*8
    
    # Compute sound speed: sqrt(gamma * pres / max(dens, tiny))
    movsd (%r13,%rax), %xmm4     # xmm4 = Q(ii, DENS) at offset 0
    movsd -8(%rbp), %xmm5        # xmm5 = tiny
    
    # max(dens, tiny)
    comisd %xmm5, %xmm4
    ja .Luse_dens
    movsd %xmm5, %xmm4           # xmm4 = tiny
    jmp .Lcompute_sound
    
.Luse_dens:
    # xmm4 already has dens
    
.Lcompute_sound:
    movsd 40(%r13,%rax), %xmm6   # xmm6 = Q(ii, GAMC) at offset 5*8
    mulsd %xmm3, %xmm6           # xmm6 = gamma * pres
    divsd %xmm4, %xmm6           # xmm6 = gamma * pres / dens
    sqrtsd %xmm6, %xmm6          # xmm6 = sqrt(...)  (sound speed)
    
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
    
    cmp %r15, %r8
    je .Lloop_ii_end
    add $1, %r8
    cmp $1, %r8
    jle .Lloop_ii_body
    
.Lloop_ii_end:
    
    # Compute divv = 0.5 * (Q(i+1, VELX) - Q(i-1, VELX))
    # VELX = 1
    
    mov %r15, %rax
    add $2, %rax             # rax = i + 2
    imul $56, %rax           # rax = (i + 2) * 56
    movsd 8(%r13,%rax), %xmm3    # xmm3 = Q(i+1, VELX)
    
    mov %r15, %rax           # rax = i
    imul $56, %rax           # rax = i * 56
    movsd 8(%r13,%rax), %xmm4    # xmm4 = Q(i-1, VELX)
    
    subsd %xmm4, %xmm3       # xmm3 = Q(i+1, VELX) - Q(i-1, VELX)
    mulsd .Lhalf(%rip), %xmm3 # xmm3 = 0.5 * (...)  (divv)
    
    # Compute gradp = 0.5 * (Q(i+1, PRES) - Q(i-1, PRES))
    mov %r15, %rax
    add $2, %rax
    imul $56, %rax
    movsd 32(%r13,%rax), %xmm4   # xmm4 = Q(i+1, PRES)
    
    mov %r15, %rax
    imul $56, %rax
    movsd 32(%r13,%rax), %xmm5   # xmm5 = Q(i-1, PRES)
    
    subsd %xmm5, %xmm4       # xmm4 = Q(i+1, PRES) - Q(i-1, PRES)
    mulsd .Lhalf(%rip), %xmm4 # xmm4 = 0.5 * (...)
    
    # gradp = abs(gradp)
    movsd %xmm4, %xmm5
    comisd .Lzero(%rip), %xmm4
    jae .Lgradp_positive
    xorpd .Lsign_mask(%rip), %xmm5  # negate
.Lgradp_positive:
    # xmm5 = abs(gradp)
    
    # Compute thresholds
    movsd %xmm1, %xmm7
    mulsd .Lhalf(%rip), %xmm7 # xmm7 = 0.5 * minp
    movsd %xmm2, %xmm8
    mulsd .Lneg_0_1(%rip), %xmm8 # xmm8 = -0.1 * minc
    
    # Check: gradp >= 0.5 * minp && -0.1 * minc >= divv
    xor %rcx, %rcx           # rcx = 0 (shock = false)
    
    comisd %xmm7, %xmm5
    jb .Lnot_shocked
    
    comisd %xmm3, %xmm8
    jb .Lnot_shocked
    
    mov $1, %rcx             # rcx = 1 (shock = true)
    
.Lnot_shocked:
    # Store shock[i] = rcx
    mov %rcx, (%r14,%r15,8)
    
    inc %r15
    jmp .Lloop_i
    
.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 8
.Ldbl_max:   .quad 0x7fefffffffffffff
.Lhalf:      .quad 0x3fe0000000000000
.Lneg_0_1:   .quad 0xbfb999999999999a
.Lzero:      .quad 0x0000000000000000
.Lsign_mask: .quad 0x8000000000000000
