.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Half-step counter: 2 * tsteps
    shl $1, %rdi

    # r9 = n - 1 (scalar loop limit)
    mov %rsi, %r9
    dec %r9

    # r8 = 1 + ((n - 2) & -4) (vector loop limit)
    mov %rsi, %r8
    sub $2, %r8
    and $-4, %r8
    add $1, %r8

    # Load constant 3.0 into ymm2 (broadcast to 4 lanes)
    vmovapd .LC3(%rip), %ymm2

.L_outer:
    # Vector loop: i = 1, 5, 9, ... while i < r8
    mov $1, %rax
.L_vec_loop:
    cmp %r8, %rax
    jge .L_vec_done

    # Load src[i-1..i+2], src[i..i+3], src[i+1..i+4]
    vmovupd -8(%rdx,%rax,8), %ymm0   # src[i-1], src[i], src[i+1], src[i+2]
    vmovupd (%rdx,%rax,8), %ymm1     # src[i], src[i+1], src[i+2], src[i+3]
    vmovupd 8(%rdx,%rax,8), %ymm3    # src[i+1], src[i+2], src[i+3], src[i+4]

    # Sum three vectors
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0

    # Divide by 3.0
    vdivpd %ymm2, %ymm0, %ymm0

    # Store to dst[i..i+3]
    vmovupd %ymm0, (%rcx,%rax,8)

    add $4, %rax
    jmp .L_vec_loop

.L_vec_done:
    # Scalar loop: i from current rax while i < r9 (n-1)
.L_scalar_loop:
    cmp %r9, %rax
    jge .L_scalar_done

    # dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0
    movsd -8(%rdx,%rax,8), %xmm0
    addsd (%rdx,%rax,8), %xmm0
    addsd 8(%rdx,%rax,8), %xmm0
    divsd .LC3(%rip), %xmm0
    movsd %xmm0, (%rcx,%rax,8)

    inc %rax
    jmp .L_scalar_loop

.L_scalar_done:
    # Swap src and dst pointers
    xchg %rdx, %rcx

    # Next half-step
    dec %rdi
    jnz .L_outer

    vzeroupper
    ret

.size jacobi1d, .-jacobi1d

.section .rodata
.align 32
.LC3:
    .quad 0x4008000000000000, 0x4008000000000000, 0x4008000000000000, 0x4008000000000000
