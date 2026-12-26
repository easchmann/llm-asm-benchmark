.section .rodata
.align 32
LCPI0_0:
    .double 3.0, 3.0, 3.0, 3.0

.text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B

    # rdi = 2 * tsteps (number of half-steps)
    shl $1, %rdi

    # r8 = 1 + ((n - 2) & -4)  -- end of vector part (exclusive)
    mov %rsi, %r8
    sub $2, %r8
    and $-4, %r8
    add $1, %r8

    # r9 = n - 1  -- end of interior (exclusive)
    mov %rsi, %r9
    dec %r9

    # ymm2 = broadcast(3.0)
    vmovapd LCPI0_0(%rip), %ymm2

.half_step_loop:
    test %rdi, %rdi
    jz .done

    # Vector loop: i = 1, 5, 9, ... while i < r8
    mov $1, %rax
.vector_loop:
    cmp %r8, %rax
    jge .scalar_loop

    # Load three overlapping vectors: src[i-1..i+2], src[i..i+3], src[i+1..i+4]
    vmovupd -8(%rdx,%rax,8), %ymm0      # src[i-1] .. src[i+2]
    vmovupd (%rdx,%rax,8), %ymm1        # src[i]   .. src[i+3]
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd 8(%rdx,%rax,8), %ymm1       # src[i+1] .. src[i+4]
    vaddpd %ymm1, %ymm0, %ymm0
    vdivpd %ymm2, %ymm0, %ymm0          # divide by 3.0
    vmovupd %ymm0, (%rcx,%rax,8)        # store to dst[i] .. dst[i+3]

    add $4, %rax
    jmp .vector_loop

.scalar_loop:
    cmp %r9, %rax
    jge .end_half_step

    # dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0
    vmovsd -8(%rdx,%rax,8), %xmm0
    vaddsd (%rdx,%rax,8), %xmm0, %xmm0
    vaddsd 8(%rdx,%rax,8), %xmm0, %xmm0
    vdivsd %xmm2, %xmm0, %xmm0          # xmm2 low lane = 3.0
    vmovsd %xmm0, (%rcx,%rax,8)

    inc %rax
    jmp .scalar_loop

.end_half_step:
    # Swap source and destination pointers
    xchg %rdx, %rcx
    dec %rdi
    jmp .half_step_loop

.done:
    vzeroupper
    ret
