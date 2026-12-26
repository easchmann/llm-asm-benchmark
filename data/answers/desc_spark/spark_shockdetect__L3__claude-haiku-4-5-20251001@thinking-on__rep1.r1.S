.section .rodata
.align 8
.half: .double 0.5
.tenth: .double -0.1

.text
.globl spark_shockdetect
spark_shockdetect:
    # Arguments (System V AMD64 calling convention):
    # %rdi = n
    # %rsi = q
    # %xmm0 = tiny
    # %rdx = shock
    
    pushq %rbp
    movq %rsp, %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq %rdi, %r12        # r12 = n
    movq %rsi, %r13        # r13 = q
    movq %rdx, %r14        # r14 = shock
    movsd %xmm0, %xmm14    # xmm14 = tiny
    
    # Load constants
    movsd .half(%rip), %xmm13   # xmm13 = 0.5
    movsd .tenth(%rip), %xmm12  # xmm12 = -0.1
    
    xorq %r15, %r15        # r15 = i = 0
    
.loop:
    cmpq %r12, %r15
    jge .done
    
    # Compute byte offset: 56*i (each cell is 7 doubles = 56 bytes)
    movq %r15, %rax
    imulq $56, %rax
    
    # Load pressures from cells i-1, i, i+1
    # Pressure is at +32 within each cell
    movsd 32(%r13, %rax), %xmm0        # p[i-1]
    movsd 88(%r13, %rax), %xmm1        # p[i]
    movsd 144(%r13, %rax), %xmm2       # p[i+1]
    
    # Find minimum pressure
    movsd %xmm0, %xmm3
    minsd %xmm1, %xmm3
    minsd %xmm2, %xmm3    # xmm3 = min_p
    
    # Compute |p[i+1] - p[i-1]|
    movsd %xmm2, %xmm4
    subsd %xmm0, %xmm4    # xmm4 = p[i+1] - p[i-1]
    
    # Absolute value: |x| = max(x, -x)
    movsd %xmm4, %xmm5
    xorpd %xmm6, %xmm6
    subsd %xmm4, %xmm6    # xmm6 = -(p[i+1] - p[i-1])
    maxsd %xmm6, %xmm5    # xmm5 = |p[i+1] - p[i-1]|
    
    # Condition 1: |p[i+1] - p[i-1]| >= 1.0 * min_p
    # (equivalent to: |p[i+1] - p[i-1]|/2 >= 0.5 * min_p)
    comisd %xmm3, %xmm5
    jb .set_zero        # Jump if condition 1 fails
    
    # Load x-velocities from cells i-1, i, i+1
    # Velocity x is at +8 within each cell
    movsd 8(%r13, %rax), %xmm0         # u[i-1]
    movsd 64(%r13, %rax), %xmm1        # u[i]
    movsd 120(%r13, %rax), %xmm2       # u[i+1]
    
    # Compute (u[i+1] - u[i-1]) / 2
    movsd %xmm2, %xmm3
    subsd %xmm0, %xmm3    # xmm3 = u[i+1] - u[i-1]
    mulsd %xmm13, %xmm3   # xmm3 = (u[i+1] - u[i-1]) / 2
    
    # Compute sound speed for cell i-1: c = sqrt(gamma * p / max(rho, tiny))
    movsd (%r13, %rax), %xmm0             # rho[i-1]
    movsd 40(%r13, %rax), %xmm1           # gamma[i-1]
    movsd 32(%r13, %rax), %xmm2           # p[i-1]
    maxsd %xmm14, %xmm0                   # max(rho[i-1], tiny)
    mulsd %xmm2, %xmm1                    # gamma * p
    divsd %xmm0, %xmm1                    # / rho
    sqrtsd %xmm1, %xmm0                   # c[i-1]
    
    # Compute sound speed for cell i
    movsd 56(%r13, %rax), %xmm1           # rho[i]
    movsd 96(%r13, %rax), %xmm2           # gamma[i]
    movsd 88(%r13, %rax), %xmm4           # p[i]
    maxsd %xmm14, %xmm1                   # max(rho[i], tiny)
    mulsd %xmm4, %xmm2                    # gamma * p
    divsd %xmm1, %xmm2                    # / rho
    sqrtsd %xmm2, %xmm1                   # c[i]
    
    # Compute sound speed for cell i+1
    movsd 112(%r13, %rax), %xmm2          # rho[i+1]
    movsd 152(%r13, %rax), %xmm4          # gamma[i+1]
    movsd 144(%r13, %rax), %xmm5          # p[i+1]
    maxsd %xmm14, %xmm2                   # max(rho[i+1], tiny)
    mulsd %xmm5, %xmm4                    # gamma * p
    divsd %xmm2, %xmm4                    # / rho
    sqrtsd %xmm4, %xmm2                   # c[i+1]
    
    # Find minimum sound speed
    minsd %xmm1, %xmm0
    minsd %xmm2, %xmm0    # xmm0 = min_c
    
    # Condition 2: (u[i+1] - u[i-1]) / 2 <= -0.1 * min_c
    mulsd %xmm12, %xmm0   # xmm0 = -0.1 * min_c
    comisd %xmm0, %xmm3
    ja .set_zero        # Jump if du > -0.1 * min_c (condition fails)
    
    # Both conditions passed, set shock[i] = 1
    movq $1, (%r14, %r15, 8)
    jmp .next_cell
    
.set_zero:
    movq $0, (%r14, %r15, 8)
    
.next_cell:
    incq %r15
    jmp .loop
    
.done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    ret
