# axpy: y = a * x + y
# void axpy(long n, double a, const double *x, double *y)
#
# System V AMD64 ABI:
#   rdi = n
#   xmm0 = a
#   rsi = x
#   rdx = y

.text
.globl axpy
.type axpy, @function

axpy:
    # Check if n == 0 (defensive, spec says n >= 1)
    cmpq $0, %rdi
    jle .Ldone

    # Save callee-saved registers we'll use
    pushq %rbx
    pushq %r12
    pushq %r13

    # r12 = n (loop counter)
    movq %rdi, %r12

    # Broadcast a to all 4 lanes of ymm0
    # a is in xmm0 (low 64 bits)
    vmovddup %xmm0, %xmm1     # xmm1 = {a, a}
    vinsertf128 $1, %xmm1, %ymm0, %ymm0  # ymm0 = {a,a,a,a}

    # Save original x and y pointers
    movq %rsi, %rbx           # rbx = x pointer (working)
    movq %rdx, %r13           # r13 = y pointer (working)

    # Check if n >= 4 for main AVX loop
    cmpq $4, %r12
    jl .Ltail

.Lmain:
    # Load 4 doubles from x
    vmovupd (%rbx), %ymm1
    # Load 4 doubles from y  
    vmovupd (%r13), %ymm2
    # ymm1 = a * x (a in ymm0 has all lanes set)
    vmulpd %ymm0, %ymm1, %ymm1
    # ymm2 = a*x + y
    vaddpd %ymm1, %ymm2, %ymm2
    # Store back to y
    vmovupd %ymm2, (%r13)
    
    addq $32, %rbx
    addq $32, %r13
    subq $4, %r12
    
    cmpq $4, %r12
    jge .Lmain

# Tail: handle remaining 1-3 elements
.Ltail:
    cmpq $0, %r12
    jle .Ldone

.Ltail_loop:
    cmpq $0, %r12
    je .Ldone
    
    # Scalar SSE2: load, multiply, add, store
    # a is still in xmm0
    movsd (%rbx), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    # Load y[0] separately
    movsd (%r13), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    movsd %xmm2, (%r13)
    
    addq $8, %rbx
    addq $8, %r13
    subq $1, %r12
    
    jmp .Ltail_loop

.Ldone:
    vzeroupper
    popq %r13
    popq %r12
    popq %rbx
    ret

.size axpy, .-axpy
