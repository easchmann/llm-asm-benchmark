.globl jacobi1d
.text

jacobi1d:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    testq %rdi, %rdi
    jle .return
    
    cmpq $3, %rsi
    jl .return
    
    leaq -1(%rsi), %r8    # r8 = n - 1
    
    xorq %r10, %r10       # r10 = t (time step counter)
    
.time_loop:
    cmpq %rdi, %r10
    jge .return
    
    # First loop: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    movq $1, %r11         # r11 = i = 1
    movsd one_third(%rip), %xmm7  # xmm7 = 1/3.0
    
.first_loop:
    cmpq %r8, %r11
    jge .second_loop
    
    # Load A[i-1], A[i], A[i+1]
    movsd -8(%rdx, %r11, 8), %xmm0
    movsd (%rdx, %r11, 8), %xmm1
    movsd 8(%rdx, %r11, 8), %xmm2
    
    # Compute (A[i-1] + A[i] + A[i+1]) / 3.0
    addsd %xmm0, %xmm1
    addsd %xmm2, %xmm1
    mulsd %xmm7, %xmm1
    
    # Store B[i]
    movsd %xmm1, (%rcx, %r11, 8)
    
    incq %r11
    jmp .first_loop
    
.second_loop:
    movq $1, %r11         # r11 = i = 1
    
.second_loop_inner:
    cmpq %r8, %r11
    jge .next_timestep
    
    # Load B[i-1], B[i], B[i+1]
    movsd -8(%rcx, %r11, 8), %xmm0
    movsd (%rcx, %r11, 8), %xmm1
    movsd 8(%rcx, %r11, 8), %xmm2
    
    # Compute (B[i-1] + B[i] + B[i+1]) / 3.0
    addsd %xmm0, %xmm1
    addsd %xmm2, %xmm1
    mulsd %xmm7, %xmm1
    
    # Store A[i]
    movsd %xmm1, (%rdx, %r11, 8)
    
    incq %r11
    jmp .second_loop_inner
    
.next_timestep:
    incq %r10
    jmp .time_loop
    
.return:
    ret

.section .rodata
.align 8
one_third:
    .double 0.3333333333333333
