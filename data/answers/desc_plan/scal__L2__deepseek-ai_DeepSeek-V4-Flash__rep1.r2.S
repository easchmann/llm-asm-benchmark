.globl scal
scal:
    # Arguments:
    #   rdi = n
    #   xmm0 = a
    #   rdx = x

    # Broadcast a into ymm0 for AVX main loop
    vbroadcastsd %xmm0, %ymm0   # ymm0 = [a, a, a, a]

    # Main loop for 4-element chunks
    movq %rdi, %rcx
    shrq $2, %rcx              # rcx = n/4
    xorl %r8d, %r8d            # byte offset = 0

.Lmain_loop:
    testq %rcx, %rcx
    jz .Lafter_main
    vmovupd (%rdx,%r8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%r8)
    addq $32, %r8
    decq %rcx
    jmp .Lmain_loop

.Lafter_main:
    # Remainder: n % 4
    movq %rdi, %rax
    andq $3, %rax              # rax = n % 4

    # If remainder >= 2, do SSE pair
    cmpq $2, %rax
    jl .Lcheck_one
    
    # For SSE, we need [a, a] in xmm0. Since ymm0 has [a,a,a,a],
    # we can use the lower 128-bit lane, which already has [a, a].
    movupd (%rdx,%r8), %xmm1
    mulpd %xmm0, %xmm1         # multiplies low 128-bit lane of ymm0 = [a, a]
    movupd %xmm1, (%rdx,%r8)
    addq $16, %r8
    subq $2, %rax

.Lcheck_one:
    # If remainder == 1, scalar
    cmpq $1, %rax
    jl .Ldone
    movsd (%rdx,%r8), %xmm1
    mulsd %xmm0, %xmm1         # scalars multiply low 64-bit = a
    movsd %xmm1, (%rdx,%r8)

.Ldone:
    ret
