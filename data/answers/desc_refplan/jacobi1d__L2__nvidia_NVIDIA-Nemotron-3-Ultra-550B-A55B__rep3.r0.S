.section .rodata
.align 32
three_vec:
    .quad 0x4008000000000000, 0x4008000000000000, 0x4008000000000000, 0x4008000000000000

.section .text
.global jacobi1d
.type jacobi1d, @function
jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Convert tsteps to half-steps (2 * tsteps)
    shl $1, %rdi

    # r9 = n - 1 (exclusive upper bound for interior index i)
    mov %rsi, %r9
    dec %r9

    # r8 = 1 + ((n - 2) & -4) = first index after vectorizable region
    lea -2(%rsi), %r8
    and $-4, %r8
    inc %r8

    # Broadcast 3.0 to ymm2
    vmovaps three_vec(%rip), %ymm2

.half_step_loop:
    test %rdi, %rdi
    jz .done

    # rax = i = 1 (first interior element)
    mov $1, %rax

.vector_loop:
    cmp %r8, %rax
    jge .scalar_loop

    # Load three overlapping vectors: src[i-1..i+2], src[i..i+3], src[i+1..i+4]
    vmovupd -8(%rdx,%rax,8), %ymm0      # src[i-1 .. i+2]
    vmovupd (%rdx,%rax,8), %ymm1        # src[i   .. i+3]
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd 8(%rdx,%rax,8), %ymm1       # src[i+1 .. i+4]
    vaddpd %ymm1, %ymm0, %ymm0
    vdivpd %ymm2, %ymm0, %ymm0          # divide by 3.0
    vmovupd %ymm0, (%rcx,%rax,8)        # dst[i .. i+3]

    add $4, %rax
    jmp .vector_loop

.scalar_loop:
    cmp %r9, %rax
    jge .swap_pointers

    # Scalar: dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0
    vmovsd -8(%rdx,%rax,8), %xmm0       # src[i-1]
    vaddsd (%rdx,%rax,8), %xmm0, %xmm0  # + src[i]
    vaddsd 8(%rdx,%rax,8), %xmm0, %xmm0 # + src[i+1]
    vdivsd %xmm2, %xmm0, %xmm0          # / 3.0 (low lane of ymm2)
    vmovsd %xmm0, (%rcx,%rax,8)         # dst[i]

    inc %rax
    jmp .scalar_loop

.swap_pointers:
    # Swap source and destination pointers for next half-step
    xchg %rdx, %rcx
    dec %rdi
    jmp .half_step_loop

.done:
    vzeroupper
    ret

.size jacobi1d, .-jacobi1d
