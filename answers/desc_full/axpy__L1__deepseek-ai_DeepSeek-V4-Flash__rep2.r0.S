.globl axpy
axpy:
    # System V ABI: 
    # rdi = n, xmm0 = a, rsi = x, rdx = y
    # Save non-volatile registers if needed
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    
    movq %rdi, %r8        # n
    movq %rsi, %r9        # x
    movq %rdx, %r10       # y
    
    # Broadcast scalar a into all lanes of ymm0 (AVX)
    vbroadcastsd %xmm0, %ymm0
    
    xorq %r11, %r11       # i = 0
    movq %r8, %rax        # save n
    
    # Check if n >= 8
    cmpq $8, %r8
    jl  .Lscalar_loop
    
    # Vector loop: 8 doubles at a time
.Lvector_loop:
    # Load 4 doubles from x[i..i+3] and y[i..i+3] (use 256-bit loads)
    vmovupd (%r9,%r11,8), %ymm1
    vmovupd (%r10,%r11,8), %ymm2
    
    # y = a*x + y
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd %ymm1, %ymm2, %ymm2
    
    # Store result
    vmovupd %ymm2, (%r10,%r11,8)
    
    addq $4, %r11
    subq $4, %r8
    cmpq $4, %r8
    jge .Lvector_loop
    
    # Handle remainder (if n % 4 != 0)
    cmpq $0, %r8
    je  .Ldone
    
    # Scalar loop for remainder (at most 3 elements)
.Lscalar_loop:
    movsd (%r9,%r11,8), %xmm1       # x[i]
    movsd (%r10,%r11,8), %xmm2       # y[i]
    mulsd %xmm0, %xmm1               # a * x[i]
    addsd %xmm1, %xmm2               # + y[i]
    movsd %xmm2, (%r10,%r11,8)       # store
    incq %r11
    decq %r8
    jnz  .Lscalar_loop
    
.Ldone:
    # Restore registers
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
