.globl axpy
.type axpy, @function
axpy:
    # rdi = n, rsi = x, rdx = y, xmm0 = a

    # Round n down to multiple of 4 for vector loop
    movq %rdi, %rax          # rax = n
    andq $-4, %rax           # rax = n & -4  (floor to multiple of 4)

    # Broadcast a to all 4 lanes in ymm0
    vbroadcastsd %xmm0, %ymm0

    # Vector loop: for i=0; i<rax; i+=4
    xorl %ecx, %ecx          # i = 0 (as 32-bit, zero-extend)
    cmpq %rax, %rcx
    jge .L_scalar_start      # if i >= rax, skip vector loop

.L_vector_loop:
    # Load 4 doubles from x + 8*i
    vmovupd (%rsi,%rcx,8), %ymm1
    # Multiply by a
    vmulpd %ymm0, %ymm1, %ymm1
    # Load 4 doubles from y + 8*i
    vaddpd (%rdx,%rcx,8), %ymm1, %ymm1
    # Store back to y + 8*i
    vmovupd %ymm1, (%rdx,%rcx,8)

    addq $4, %rcx            # i += 4
    cmpq %rax, %rcx
    jl .L_vector_loop

.L_scalar_start:
    # Scalar loop: for i=rax; i<n; i++
    cmpq %rdi, %rcx
    jge .L_done

.L_scalar_loop:
    # Load x[i], multiply by a, add to y[i]
    vmovsd (%rsi,%rcx,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%rdx,%rcx,8), %xmm1, %xmm1
    vmovsd %xmm1, (%rdx,%rcx,8)

    incq %rcx                # i++
    cmpq %rdi, %rcx
    jl .L_scalar_loop

.L_done:
    vzeroupper
    ret
.size axpy, .-axpy
