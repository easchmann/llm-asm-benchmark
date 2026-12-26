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
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # rdi = n, xmm0 = a, rsi = x, rdx = y
    # Save a in xmm0, x in rsi, y in rdx, n in rdi
    # We need to be careful: rdi will be modified

    movq %rdi, %r15   # r15 = n
    # rsi = x pointer
    # rdx = y pointer

    # a is in xmm0
    # Broadcast a to all 4 lanes for AVX, or we can use scalar mul

    # We'll process 4 doubles at a time (32 bytes) using AVX
    # Loop: process chunks of 8 doubles (64 bytes) if possible for better throughput
    # Actually, let's do 4 doubles per iteration with AVX (ymm registers)

    # Check if n >= 4 for AVX main loop
    cmpq $4, %r15
    jl .Ltail

.Lmain:
    # Process 4 doubles per iteration
    # Load 4 doubles from x (32 bytes)
    vmovupd (%rsi), %ymm0      # ymm0 = x[i..i+3]
    # Load 4 doubles from y (32 bytes)
    vmovupd (%rdx), %ymm1      # ymm1 = y[i..i+3]
    # ymm1 = a * x[i..i+3] + y[i..i+3]
    # First: multiply x by a
    vmulpd %xmm0, %ymm0, %ymm2 # ymm2 = a * x[i..i+3]
    # Add y
    vaddpd %ymm1, %ymm2, %ymm1 # ymm1 = a*x + y
    # Store back
    vmovupd %ymm1, (%rdx)      # y[i..i+3] = result

    addq $32, %rsi
    addq $32, %rdx
    subq $4, %r15

    cmpq $4, %r15
    jge .Lmain

# Tail: handle remaining 1-3 elements
.Ltail:
    # If n >= 1, process remaining elements
    cmpq $1, %r15
    jl .Ldone

    # Process remaining elements one at a time (or in groups)
    # For simplicity, handle up to 3 remaining with scalar or scalar SSE
.Ltail_loop:
    cmpq $0, %r15
    je .Ldone

    # Scalar: load x[i], multiply by a, add y[i], store
    movsd (%rsi), %xmm1        # xmm1 = x[i]
    vmulsd %xmm0, %xmm1, %xmm1 # xmm1 = a * x[i]
    addsd (%rdx), %xmm1        # xmm1 = a*x[i] + y[i]
    movsd %xmm1, (%rdx)        # y[i] = result

    addq $8, %rsi
    addq $8, %rdx
    subq $1, %r15

    jmp .Ltail_loop

.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size axpy, .-axpy
