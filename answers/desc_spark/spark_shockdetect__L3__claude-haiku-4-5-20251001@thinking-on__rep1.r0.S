.section .rodata
.align 8
.half: .double 0.5
.tenth: .double -0.1

.text
.globl spark_shockdetect
spark_shockdetect:
    # Arguments:
    # rdi = n (number of cells)
    # rsi = q (pointer to primitive state array)
    # xmm0 = tiny
    # rcx = shock (output array)
    
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    mov r12, rdi        # r12 = n
    mov r13, rsi        # r13 = q
    mov r14, rcx        # r14 = shock
    movsd xmm14, xmm0   # xmm14 = tiny
    
    # Load constants
    movsd xmm13, [rip + .half]
    movsd xmm12, [rip + .tenth]
    
    xor r15, r15        # r15 = i = 0
    
.loop:
    cmp r15, r12
    jge .done
    
    # Compute byte offset: 56*i (each cell is 7 doubles = 56 bytes)
    mov rax, r15
    imul rax, 56
    
    # Load pressures from cells i-1, i, i+1
    # Cell offsets: i-1 at 56*i, i at 56*i+56, i+1 at 56*i+112
    # Pressure is at +32 within each cell
    movsd xmm0, [r13 + rax + 32]        # p[i-1]
    movsd xmm1, [r13 + rax + 88]        # p[i]
    movsd xmm2, [r13 + rax + 144]       # p[i+1]
    
    # Find minimum pressure
    movsd xmm3, xmm0
    minsd xmm3, xmm1
    minsd xmm3, xmm2    # xmm3 = min_p
    
    # Compute |p[i+1] - p[i-1]|
    movsd xmm4, xmm2
    subsd xmm4, xmm0    # xmm4 = p[i+1] - p[i-1]
    
    # Absolute value: |x| = max(x, -x)
    movsd xmm5, xmm4
    xorpd xmm6, xmm6
    subsd xmm6, xmm4    # xmm6 = -(p[i+1] - p[i-1])
    maxsd xmm5, xmm6    # xmm5 = |p[i+1] - p[i-1]|
    
    # Condition 1: |p[i+1] - p[i-1]| >= 0.5 * min_p
    movsd xmm7, xmm3
    mulsd xmm7, xmm13   # xmm7 = 0.5 * min_p
    comisd xmm5, xmm7
    jb .set_zero        # Jump if condition 1 fails
    
    # Load x-velocities from cells i-1, i, i+1
    # Velocity x is at +8 within each cell
    movsd xmm0, [r13 + rax + 8]         # u[i-1]
    movsd xmm1, [r13 + rax + 64]        # u[i]
    movsd xmm2, [r13 + rax + 120]       # u[i+1]
    
    # Compute (u[i+1] - u[i-1]) / 2
    movsd xmm3, xmm2
    subsd xmm3, xmm0    # xmm3 = u[i+1] - u[i-1]
    mulsd xmm3, xmm13   # xmm3 = (u[i+1] - u[i-1]) / 2
    
    # Compute sound speed for cell i-1: c = sqrt(gamma * p / max(rho, tiny))
    # Density at +0, gamma at +40, pressure at +32
    movsd xmm0, [r13 + rax]             # rho[i-1]
    movsd xmm1, [r13 + rax + 40]        # gamma[i-1]
    movsd xmm2, [r13 + rax + 32]        # p[i-1]
    maxsd xmm0, xmm14                   # max(rho[i-1], tiny)
    mulsd xmm1, xmm2                    # gamma * p
    divsd xmm1, xmm0                    # / rho
    sqrtsd xmm0, xmm1                   # c[i-1]
    
    # Compute sound speed for cell i
    movsd xmm1, [r13 + rax + 56]        # rho[i]
    movsd xmm2, [r13 + rax + 96]        # gamma[i]
    movsd xmm4, [r13 + rax + 88]        # p[i]
    maxsd xmm1, xmm14                   # max(rho[i], tiny)
    mulsd xmm2, xmm4                    # gamma * p
    divsd xmm2, xmm1                    # / rho
    sqrtsd xmm1, xmm2                   # c[i]
    
    # Compute sound speed for cell i+1
    movsd xmm2, [r13 + rax + 112]       # rho[i+1]
    movsd xmm4, [r13 + rax + 152]       # gamma[i+1]
    movsd xmm5, [r13 + rax + 144]       # p[i+1]
    maxsd xmm2, xmm14                   # max(rho[i+1], tiny)
    mulsd xmm4, xmm5                    # gamma * p
    divsd xmm4, xmm2                    # / rho
    sqrtsd xmm2, xmm4                   # c[i+1]
    
    # Find minimum sound speed
    minsd xmm0, xmm1
    minsd xmm0, xmm2    # xmm0 = min_c
    
    # Condition 2: (u[i+1] - u[i-1]) / 2 <= -0.1 * min_c
    mulsd xmm0, xmm12   # xmm0 = -0.1 * min_c
    comisd xmm3, xmm0
    ja .set_zero        # Jump if du > -0.1 * min_c (condition fails)
    
    # Both conditions passed, set shock[i] = 1
    mov qword [r14 + r15*8], 1
    jmp .next_cell
    
.set_zero:
    mov qword [r14 + r15*8], 0
    
.next_cell:
    inc r15
    jmp .loop
    
.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
