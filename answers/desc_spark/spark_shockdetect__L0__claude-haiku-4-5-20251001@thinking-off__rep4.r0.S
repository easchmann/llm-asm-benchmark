.globl spark_shockdetect
.section .text
spark_shockdetect:
    # Arguments:
    # rdi = n
    # rsi = q (pointer to double array)
    # xmm0 = tiny (passed as double)
    # rdx = shock (pointer to long array)
    
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # Save arguments
    mov r12, rdi            # r12 = n
    mov r13, rsi            # r13 = q
    movsd xmm15, xmm0       # xmm15 = tiny
    mov r14, rdx            # r14 = shock
    
    # Check n >= 1
    test r12, r12
    jle .done
    
    xor r15, r15            # r15 = i (loop counter)
    
.loop_i:
    cmp r15, r12
    jge .done
    
    # Initialize minp and minc to DBL_MAX
    movsd xmm1, [rip + .dbl_max]  # xmm1 = DBL_MAX (minp)
    movsd xmm2, [rip + .dbl_max]  # xmm2 = DBL_MAX (minc)
    
    # Inner loop: ii from i-1 to i+1
    mov r8, r15
    sub r8, 1               # r8 = ii = i - 1
    
.loop_ii:
    cmp r8, r15
    jg .loop_ii_end
    add r8, 1
    cmp r8, r15
    jle .loop_ii_body
    
.loop_ii_body:
    # Get Q(ii, PRES) and sound(q, ii, tiny)
    # Q(ii, v) = q[7 * (ii + 1) + v]
    
    mov rax, r8
    add rax, 1              # rax = ii + 1
    imul rax, 7
    imul rax, 8             # rax = 7 * (ii + 1) * 8 bytes
    
    # Get pressure Q(ii, PRES) where PRES = 4
    movsd xmm3, [r13 + rax + 32]  # xmm3 = Q(ii, PRES)
    
    # Compute sound speed: sqrt(gamma * pres / max(dens, tiny))
    movsd xmm4, [r13 + rax]       # xmm4 = Q(ii, DENS)
    movsd xmm5, xmm15             # xmm5 = tiny
    
    # max(dens, tiny)
    comisd xmm4, xmm15
    jb .use_tiny
    movsd xmm5, xmm4              # xmm5 = dens
    jmp .compute_sound
    
.use_tiny:
    movsd xmm5, xmm15             # xmm5 = tiny
    
.compute_sound:
    movsd xmm6, [r13 + rax + 40]  # xmm6 = Q(ii, GAMC) where GAMC = 5
    mulsd xmm6, xmm3              # xmm6 = gamma * pres
    divsd xmm6, xmm5              # xmm6 = gamma * pres / dens
    sqrtsd xmm6, xmm6             # xmm6 = sqrt(...)  (sound speed)
    
    # Update minp = min(minp, p)
    comisd xmm1, xmm3
    jbe .skip_minp_update
    movsd xmm1, xmm3
.skip_minp_update:
    
    # Update minc = min(minc, c)
    comisd xmm2, xmm6
    jbe .skip_minc_update
    movsd xmm2, xmm6
.skip_minc_update:
    
    cmp r8, r15
    je .loop_ii_end
    add r8, 1
    cmp r8, r15
    jle .loop_ii_body
    
.loop_ii_end:
    
    # Compute divv = 0.5 * (Q(i+1, VELX) - Q(i-1, VELX))
    # VELX = 1
    
    mov rax, r15
    add rax, 2              # rax = i + 1 + 1 = i + 2
    imul rax, 7
    imul rax, 8
    movsd xmm3, [r13 + rax + 8]   # xmm3 = Q(i+1, VELX)
    
    mov rax, r15            # rax = i + 1
    imul rax, 7
    imul rax, 8
    movsd xmm4, [r13 + rax + 8]   # xmm4 = Q(i-1, VELX)
    
    subsd xmm3, xmm4        # xmm3 = Q(i+1, VELX) - Q(i-1, VELX)
    mulsd xmm3, [rip + .half]     # xmm3 = 0.5 * (...)  (divv)
    
    # Compute gradp = 0.5 * (Q(i+1, PRES) - Q(i-1, PRES))
    mov rax, r15
    add rax, 2
    imul rax, 7
    imul rax, 8
    movsd xmm4, [r13 + rax + 32]  # xmm4 = Q(i+1, PRES)
    
    mov rax, r15
    add rax, 1
    imul rax, 7
    imul rax, 8
    movsd xmm5, [r13 + rax + 32]  # xmm5 = Q(i-1, PRES)
    
    subsd xmm4, xmm5        # xmm4 = Q(i+1, PRES) - Q(i-1, PRES)
    mulsd xmm4, [rip + .half]     # xmm4 = 0.5 * (...)
    
    # gradp = abs(gradp)
    movsd xmm5, xmm4
    comisd xmm4, [rip + .zero]
    jae .gradp_positive
    xorpd xmm5, [rip + .sign_mask]  # negate
.gradp_positive:
    # xmm5 = abs(gradp)
    
    # Compute thresholds
    mulsd xmm1, [rip + .half]     # xmm1 = 0.5 * minp
    mulsd xmm2, [rip + .neg_0_1]  # xmm2 = -0.1 * minc
    
    # Check: gradp >= 0.5 * minp && -0.1 * minc >= divv
    xor rcx, rcx            # rcx = 0 (shock = false)
    
    comisd xmm5, xmm1
    jb .not_shocked
    
    comisd xmm2, xmm3
    jb .not_shocked
    
    mov rcx, 1              # rcx = 1 (shock = true)
    
.not_shocked:
    # Store shock[i] = rcx
    mov [r14 + r15 * 8], rcx
    
    inc r15
    jmp .loop_i
    
.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.section .data
.align 8
.dbl_max:   .quad 0x7fefffffffffffff  # DBL_MAX
.half:      .quad 0x3fe0000000000000  # 0.5
.neg_0_1:   .quad 0xbfb999999999999a  # -0.1
.zero:      .quad 0x0000000000000000  # 0.0
.sign_mask: .quad 0x8000000000000000  # sign bit mask for double
