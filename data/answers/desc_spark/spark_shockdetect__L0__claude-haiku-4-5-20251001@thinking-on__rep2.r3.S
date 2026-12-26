.globl spark_shockdetect
spark_shockdetect:
    # rdi = n (number of cells)
    # rsi = q (array of doubles: 7 per cell)
    # xmm0 = tiny (double)
    # rdx = shock (output array of longs)
    
    push %rbp
    mov %rsp, %rbp
    sub $8, %rsp
    
    # Save tiny parameter on stack
    movsd %xmm0, -8(%rbp)
    
    # Main loop: for (long i = 0; i < n; i++)
    xor %r9, %r9             # i = 0
    
.cell_loop:
    cmp %r9, %rdi
    jle .done
    
    # Initialize minp and minc to large value
    movsd .large(%rip), %xmm1    # minp
    movsd .large(%rip), %xmm2    # minc
    
    # Inner loop through cells i-1, i, i+1 to find min pressure and sound speed
    mov $-1, %r10            # offset = -1
    
.sound_loop:
    cmp $1, %r10
    jg .sound_loop_end
    
    mov %r9, %rax
    add %r10, %rax           # ii = i + offset
    
    # Load pressure Q(ii, PRES) = q[7*(ii+1)+4]
    mov %rax, %rcx
    add $1, %rcx
    imul $7, %rcx
    add $4, %rcx
    movsd (%rsi, %rcx, 8), %xmm3
    
    # Update minp
    comisd %xmm3, %xmm1
    jle .skip_minp_update
    movsd %xmm3, %xmm1
.skip_minp_update:
    
    # Load density Q(ii, DENS) = q[7*(ii+1)+0]
    mov %rax, %rcx
    add $1, %rcx
    imul $7, %rcx
    movsd (%rsi, %rcx, 8), %xmm4
    
    # Load gamma Q(ii, GAMC) = q[7*(ii+1)+5]
    mov %rax, %rcx
    add $1, %rcx
    imul $7, %rcx
    add $5, %rcx
    movsd (%rsi, %rcx, 8), %xmm5
    
    # Compute sound speed = sqrt(gamma * pressure / max(density, tiny))
    movsd -8(%rbp), %xmm6
    comisd %xmm4, %xmm6
    jle .use_density
    movsd %xmm6, %xmm4
.use_density:
    movsd %xmm3, %xmm7
    mulsd %xmm5, %xmm7
    divsd %xmm4, %xmm7
    sqrtsd %xmm7, %xmm7
    
    # Update minc
    comisd %xmm7, %xmm2
    jle .skip_minc_update
    movsd %xmm7, %xmm2
.skip_minc_update:
    
    add $1, %r10
    jmp .sound_loop
    
.sound_loop_end:
    
    # Compute divv = 0.5 * (Q(i+1, VELX) - Q(i-1, VELX))
    mov %r9, %rax
    add $2, %rax
    imul $7, %rax
    add $1, %rax
    movsd (%rsi, %rax, 8), %xmm3
    
    mov %r9, %rax
    imul $7, %rax
    add $1, %rax
    movsd (%rsi, %rax, 8), %xmm4
    
    subsd %xmm4, %xmm3
    movsd .half(%rip), %xmm4
    mulsd %xmm4, %xmm3       # xmm3 = divv
    
    # Compute gradp = 0.5 * (Q(i+1, PRES) - Q(i-1, PRES))
    mov %r9, %rax
    add $2, %rax
    imul $7, %rax
    add $4, %rax
    movsd (%rsi, %rax, 8), %xmm5
    
    mov %r9, %rax
    imul $7, %rax
    add $4, %rax
    movsd (%rsi, %rax, 8), %xmm6
    
    subsd %xmm6, %xmm5
    movsd .half(%rip), %xmm6
    mulsd %xmm6, %xmm5
    
    # Take absolute value of gradp using max(x, -x)
    movsd %xmm5, %xmm6
    mulsd .neg_one(%rip), %xmm6
    maxsd %xmm6, %xmm5
    
    # Check condition 1: gradp >= 0.5 * minp
    movsd .half(%rip), %xmm6
    mulsd %xmm1, %xmm6
    comisd %xmm6, %xmm5
    jl .shock_false
    
    # Check condition 2: -(0.1 * minc) >= divv
    movsd .neg_point1(%rip), %xmm6
    mulsd %xmm2, %xmm6
    comisd %xmm3, %xmm6
    jl .shock_false
    
    # Both conditions true: shock[i] = 1
    movq $1, (%rdx, %r9, 8)
    jmp .shock_end
    
.shock_false:
    movq $0, (%rdx, %r9, 8)
    
.shock_end:
    inc %r9
    jmp .cell_loop
    
.done:
    mov %rbp, %rsp
    pop %rbp
    ret

.section .rodata
.align 8
.half:          .double 0.5
.neg_point1:    .double -0.1
.neg_one:       .double -1.0
.large:         .double 1e300
