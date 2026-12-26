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

    # rdi = n, rsi = x, rdx = y, xmm0 = a
    # Save callee-saved registers we use: rbx, r12, r13
    # We'll use r12 for loop counter (remaining n)
    # We need to preserve xmm0 (a) - it's caller-saved but we're using it directly

    movq %rdi, %r12          # r12 = n (loop counter)

    # Broadcast a to all 4 lanes of ymm0
    # a is in xmm0 (low 64 bits)
    vmovddup %xmm0, %xmm1     # xmm1 = {a, a}
    vinsertf128 $1, %xmm1, %ymm0, %ymm0  # ymm0 = {a,a,a,a}

    # Check if n >= 4 for main AVX loop
    cmpq $4, %r12
    jl .Ltail

.Lmain:
    # Load 4 doubles from x
    vmovupd (%rsi), %ymm1
    # Load 4 doubles from y  
    vmovupd (%rdx), %ymm2
    # ymm1 = a * x (a in ymm0 has all lanes set)
    vmulpd %ymm0, %ymm1, %ymm1
    # ymm2 = a*x + y
    vaddpd %ymm1, %ymm2, %ymm2
    # Store back to y
    vmovupd %ymm2, (%rdx)
    
    addq $32, %rsi
    addq $32, %rdx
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
    movsd (%rsi), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    # addsd (%rdx), %xmm1 would modify xmm1 in place incorrectly
    # We need: xmm1 = a*x[0] + y[0]
    # Let's load y[0] separately
    movsd (%rdx), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    movsd %xmm2, (%rdx)
    
    addq $8, %rsi
    addq $8, %rdx
    subq $1, %r12
    
    jmp .Ltail_loop

.Ldone:
    vzeroupper
    ret

.size axpy, .-axpy
