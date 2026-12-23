.section .text
.globl spark_cfldt

# double spark_cfldt(long n, const double *q, double dx, double cfl)
# rdi = n
# rsi = q (pointer to array of doubles)
# xmm0 = dx
# xmm1 = cfl

spark_cfldt:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    
    # r12 = n
    # r13 = q (pointer)
    # xmm12 = dx
    # xmm13 = cfl
    mov r12, rdi
    mov r13, rsi
    movsd xmm12, xmm0
    movsd xmm13, xmm1
    
    # Initialize max_rate to 0.0
    xorpd xmm14, xmm14        # xmm14 = max_rate = 0.0
    
    # Loop through cells
    xor r8, r8                 # r8 = i = 0
    
.loop_cells:
    cmp r8, r12
    jge .loop_end
    
    # Calculate offset: 7*i*8 bytes
    mov rax, r8
    imul rax, 56               # 7 * 8 = 56 bytes per cell
    
    # Load values from q[7*i+v]
    # q[7*i + 0] = density
    movsd xmm2, [r13 + rax]    # xmm2 = density
    
    # q[7*i + 1] = x-velocity
    movsd xmm3, [r13 + rax + 8]  # xmm3 = vx
    
    # q[7*i + 4] = pressure
    movsd xmm4, [r13 + rax + 32] # xmm4 = pressure
    
    # q[7*i + 5] = gamma
    movsd xmm5, [r13 + rax + 40] # xmm5 = gamma
    
    # Calculate sound speed: sqrt(gamma * pressure / density)
    # xmm6 = gamma * pressure
    movsd xmm6, xmm5
    mulsd xmm6, xmm4
    
    # xmm6 = gamma * pressure / density
    divsd xmm6, xmm2
    
    # xmm6 = sqrt(gamma * pressure / density)
    sqrtsd xmm6, xmm6
    
    # Calculate rate: |vx| + sound_speed
    # xmm3 = |vx|
    movsd xmm7, xmm3
    andpd xmm7, [rip + .abs_mask]  # Use absolute value mask
    
    # rate = |vx| + sound_speed
    addsd xmm7, xmm6
    
    # rate = rate / dx
    divsd xmm7, xmm12
    
    # Update max_rate if rate > max_rate
    comisd xmm7, xmm14
    jbe .skip_update
    movsd xmm14, xmm7
    
.skip_update:
    inc r8
    jmp .loop_cells
    
.loop_end:
    # Check if max_rate is zero
    xorpd xmm15, xmm15
    comisd xmm14, xmm15
    je .return_max_double
    
    # Return cfl / max_rate
    movsd xmm0, xmm13
    divsd xmm0, xmm14
    jmp .cleanup
    
.return_max_double:
    # Return DBL_MAX
    mov rax, 0x7fefffffffffffff
    movq xmm0, rax
    
.cleanup:
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.section .rodata
.abs_mask:
    .quad 0x7fffffffffffffff  # Mask to clear sign bit for absolute value
