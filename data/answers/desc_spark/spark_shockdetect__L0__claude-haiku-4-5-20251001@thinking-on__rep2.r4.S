.globl spark_shockdetect
spark_shockdetect:
    # rdi = n
    # rsi = q  
    # xmm0 = tiny
    # rdx = shock
    
    push %rbp
    mov %rsp, %rbp
    sub $8, %rsp
    movsd %xmm0, -8(%rbp)
    
    xor %r9, %r9  # i = 0
    
.loop_i:
    cmp %r9, %rdi
    jge .done
    
    # Initialize minp and minc to DBL_MAX
    movsd .maxval(%rip), %xmm1  # minp
    movsd .maxval(%rip), %xmm2  # minc
    
    # Inner loop: ii in {i-1, i, i+1}
    mov $-1, %r10
    
.loop_ii:
    cmp $2, %r10
    jge .loop_ii_end
    
    mov %r9, %rax
    add %r10, %rax  # ii = i + offset
    
    # Load pressure Q(ii, PRES) at q[7*(ii+1)+4]
    mov %rax, %rcx
    add $1, %rcx
    imul $7, %rcx
    add $4, %rcx
    movsd (%rsi, %rcx, 8), %xmm3
    
    # minp = min(minp, pressure)
    minsd %xmm3, %xmm1
    
    # Load density Q(ii, DENS) at q[7*(ii+1)+0]
    mov %rax, %rcx
    add $1, %rcx
    imul $7, %rcx
    movsd (%rsi, %rcx, 8), %xmm4
    
    # Load gamma Q(ii, GAMC) at q[7*(ii+1)+5]
    mov %rax, %rcx
    add $1, %rcx
    imul $7, %rcx
    add $5, %rcx
    movsd (%rsi, %rcx, 8), %xmm5
    
    # Compute sound speed: sqrt(gamma * pressure / max(density, tiny))
    movsd -8(%rbp), %xmm6
    maxsd %xmm4, %xmm6  # max(density, tiny)
    
    movsd %xmm3, %xmm7  # pressure
    mulsd %xmm5, %xmm7  # gamma * pressure
    divsd %xmm6, %xmm7  # / max(density, tiny)
    sqrtsd %xmm7, %xmm7  # sound speed
    
    # minc = min(minc, sound_speed)
    minsd %xmm7, %xmm2
    
    inc %r10
    jmp .loop_ii
    
.loop_ii_end:
    
    # Compute divv = 0.5 * (Q(i+1, VELX) - Q(i-1, VELX))
    # Q(i+1, VELX) at q[7*(i+2)+1]
    mov %r9, %rax
    add $2, %rax
    imul $7, %rax
    add $1, %rax
    movsd (%rsi, %rax, 8), %xmm3
    
    # Q(i-1, VELX) at q[7*i+1]
    mov %r9, %rax
    imul $7, %rax
    add $1, %rax
    movsd (%rsi, %rax, 8), %xmm4
    
    subsd %xmm4, %xmm3
    mulsd .half(%rip), %xmm3  # divv in xmm3
    
    # Compute gradp = 0.5 * (Q(i+1, PRES) - Q(i-1, PRES))
    # Q(i+1, PRES) at q[7*(i+2)+4]
    mov %r9, %rax
    add $2, %rax
    imul $7, %rax
    add $4, %rax
    movsd (%rsi, %rax, 8), %xmm5
    
    # Q(i-1, PRES) at q[7*i+4]
    mov %r9, %rax
    imul $7, %rax
    add $4, %rax
    movsd (%rsi, %rax, 8), %xmm6
    
    subsd %xmm6, %xmm5
    mulsd .half(%rip), %xmm5  # 0.5 * (...)
    
    # Take absolute value: gradp = |gradp|
    xorpd %xmm7, %xmm7
    subsd %xmm5, %xmm7  # -gradp
    maxsd %xmm7, %xmm5  # max(gradp, -gradp) = |gradp|
    
    # Check condition 1: gradp >= 0.5 * minp
    movsd %xmm1, %xmm6
    mulsd .half(%rip), %xmm6  # 0.5 * minp
    comisd %xmm5, %xmm6  # Compare 0.5*minp with |gradp|
    ja .shock_false  # Jump if 0.5*minp > |gradp|
    
    # Check condition 2: -(0.1 * minc) >= divv
    movsd %xmm2, %xmm7
    mulsd .neg_point1(%rip), %xmm7  # -0.1 * minc
    comisd %xmm3, %xmm7  # Compare -0.1*minc with divv
    ja .shock_false  # Jump if -0.1*minc > divv
    
    # Both conditions true: shock[i] = 1
    movq $1, (%rdx, %r9, 8)
    jmp .shock_end
    
.shock_false:
    movq $0, (%rdx, %r9, 8)
    
.shock_end:
    inc %r9
    jmp .loop_i
    
.done:
    mov %rbp, %rsp
    pop %rbp
    ret

.section .rodata
.align 8
.maxval: .double 1.7976931348623157e+308
.half: .double 0.5
.neg_point1: .double -0.1
