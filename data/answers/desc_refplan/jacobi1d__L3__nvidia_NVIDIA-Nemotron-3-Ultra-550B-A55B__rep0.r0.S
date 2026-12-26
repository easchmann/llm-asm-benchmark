.section .rodata
.align 32
const_3_0:
    .quad 0x4008000000000000          # 3.0 as double

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Convert tsteps to half-step count (2 * tsteps)
    shl $1, %rdi

    # r8 = 1 + ((n - 2) & -4)  -- end index (exclusive) for vector loop
    mov %rsi, %r8
    sub $2, %r8
    and $-4, %r8
    add $1, %r8

    # r9 = n - 1  -- end index (exclusive) for scalar loop (interior ends at n-2)
    mov %rsi, %r9
    dec %r9

    # Load 3.0 into ymm2 (broadcast to all four lanes)
    vbroadcastsd const_3_0(%rip), %ymm2

.half_step_loop:
    test %rdi, %rdi
    jz .done

    # Vector loop: i from 1 to r8-1, step 4
    mov $1, %rax
.vector_loop:
    cmp %r8, %rax
    jge .scalar_loop

    # ymm0 = src[i-1 .. i+2]
    vmovupd -8(%rdx,%rax,8), %ymm0
    # ymm1 = src[i .. i+3]
    vmovupd (%rdx,%rax,8), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    # ymm1 = src[i+1 .. i+4]
    vmovupd 8(%rdx,%rax,8), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    # Divide by 3.0
    vdivpd %ymm2, %ymm0, %ymm0
    # Store to dst[i .. i+3]
    vmovupd %ymm0, (%rcx,%rax,8)

    add $4, %rax
    jmp .vector_loop

.scalar_loop:
    cmp %r9, %rax
    jge .swap_pointers

    # Scalar: dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0
    vmovsd -8(%rdx,%rax,8), %xmm0
    vaddsd (%rdx,%rax,8), %xmm0, %xmm0
    vaddsd 8(%rdx,%rax,8), %xmm0, %xmm0
    vdivsd %xmm2, %xmm0, %xmm0
    vmovsd %xmm0, (%rcx,%rax,8)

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
