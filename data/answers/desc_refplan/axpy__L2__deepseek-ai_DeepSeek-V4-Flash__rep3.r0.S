// axpy.S
// void axpy(long n, double a, const double *x, double *y)
// y[i] = a * x[i] + y[i], for i in [0, n)

.globl axpy
.type axpy, @function

axpy:
    // System V: n in rdi, a in xmm0, x in rsi, y in rdx
    
    // Broadcast a into all lanes of ymm0
    vbroadcastsd %xmm0, %ymm0
    
    // Vector part: number of full 4-element blocks
    movq %rdi, %rax
    andq $-4, %rax          // rax = n & ~3, count of elements in vector part
    
    xorq %rcx, %rcx         // i = 0
    
    // Vector loop
.Lvector_loop:
    cmpq %rax, %rcx
    jge .Lscalar_loop       // if i >= rax, done with vector loop
    
    // Load x[i..i+3] (unaligned)
    vmovupd (%rsi,%rcx,8), %ymm1
    
    // ymm1 = a * x
    vmulpd %ymm0, %ymm1, %ymm1
    
    // Load y[i..i+3] and add
    vaddpd (%rdx,%rcx,8), %ymm1, %ymm1
    
    // Store back to y
    vmovupd %ymm1, (%rdx,%rcx,8)
    
    addq $4, %rcx
    jmp .Lvector_loop
    
.Lscalar_loop:
    cmpq %rdi, %rcx
    jge .Ldone
    
    // y[i] += a * x[i]  (scalar)
    vmovsd (%rsi,%rcx,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%rdx,%rcx,8), %xmm1, %xmm1
    vmovsd %xmm1, (%rdx,%rcx,8)
    
    incq %rcx
    jmp .Lscalar_loop
    
.Ldone:
    vzeroupper
    ret

.size axpy, .-axpy
