.globl axpy
.text

axpy:
    # System V: rdi = n, xmm0 = a, rsi = x, rdx = y
    # We need to compute y[i] += a * x[i] for i in [0, n)
    # Use AVX2 for 256-bit (4 doubles) operations.
    
    xorl %eax, %eax              # i = 0
    
    # Check if we can use vector width 4 (needs n >= 4)
    cmpq $4, %rdi
    jb .Lscalar_loop              # if n < 4, scalar
    
    # Vector loop for full 4-element blocks
.Lvector_loop:
    # Load 4 doubles from x and y
    vmovupd (%rsi,%rax,8), %ymm1   # ymm1 = x[i..i+3]
    vmovupd (%rdx,%rax,8), %ymm2   # ymm2 = y[i..i+3]
    
    # Compute y = a*x + y
    vfmadd231pd %ymm1, %ymm0, %ymm2   # ymm2 = ymm2 + a*ymm1
    
    # Store back
    vmovupd %ymm2, (%rdx,%rax,8)
    
    addq $4, %rax
    cmpq %rdi, %rax
    jb .Lvector_loop
    
    # Handle remaining elements (n % 4 != 0)
    jmp .Lremainder

.Lscalar_loop:
    # Scalar fallback for n < 4
    cmpq %rax, %rdi
    je .Ldone
    movsd (%rsi,%rax,8), %xmm1
    movsd (%rdx,%rax,8), %xmm2
    vfmadd231sd %xmm1, %xmm0, %xmm2   # xmm2 = xmm2 + a*xmm1
    movsd %xmm2, (%rdx,%rax,8)
    incq %rax
    jmp .Lscalar_loop

.Lremainder:
    # Handle leftover elements after vector loop
    cmpq %rdi, %rax
    jae .Ldone
    movsd (%rsi,%rax,8), %xmm1
    movsd (%rdx,%rax,8), %xmm2
    vfmadd231sd %xmm1, %xmm0, %xmm2   # xmm2 = xmm2 + a*xmm1
    movsd %xmm2, (%rdx,%rax,8)
    incq %rax
    jmp .Lremainder

.Ldone:
    ret
