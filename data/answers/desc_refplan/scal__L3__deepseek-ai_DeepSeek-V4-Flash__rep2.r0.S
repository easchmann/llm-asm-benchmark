.globl scal
scal:
    # rdi = n, rsi = x, xmm0 = a

    # Broadcast a to all four lanes of ymm0 for vector processing
    vbroadcastsd %xmm0, %ymm0

    # Compute end of vector part: n & -4
    movq %rdi, %rax
    andq $-4, %rax

    # Initialize index
    xorq %rcx, %rcx

    # Vector loop
    cmpq %rax, %rcx
    jge .Lscalar_loop

.Lvector_loop:
    vmovupd (%rsi, %rcx, 8), %ymm1   # load 4 doubles
    vmulpd %ymm0, %ymm1, %ymm1       # multiply by a
    vmovupd %ymm1, (%rsi, %rcx, 8)   # store back
    addq $4, %rcx
    cmpq %rax, %rcx
    jl .Lvector_loop

.Lscalar_loop:
    cmpq %rdi, %rcx
    jge .Ldone

    # Scalar part using xmm0's low lane (still contains a)
    vmulsd (%rsi, %rcx, 8), %xmm0, %xmm1
    vmovsd %xmm1, (%rsi, %rcx, 8)
    incq %rcx
    jmp .Lscalar_loop

.Ldone:
    vzeroupper
    ret
