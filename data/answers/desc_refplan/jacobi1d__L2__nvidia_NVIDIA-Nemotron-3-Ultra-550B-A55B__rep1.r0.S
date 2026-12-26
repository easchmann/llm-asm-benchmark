.section .rodata
.align 32
const_three:
    .quad 0x4008000000000000      # double 3.0

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B
    # Convert tsteps to half-step count (2 * tsteps)
    shl $1, %rdi

    # r9 = n - 1 (scalar loop upper bound, exclusive)
    mov %rsi, %r9
    dec %r9

    # r8 = 1 + ((n - 2) & -4) (vector loop upper bound, exclusive)
    mov %rsi, %rax
    sub $2, %rax                # rax = n - 2
    and $-4, %rax               # round down to multiple of 4
    add $1, %rax                # rax = 1 + ((n - 2) & -4)
    mov %rax, %r8

    # Broadcast 3.0 to ymm2 for division
    vbroadcastsd const_three(%rip), %ymm2

.half_step_loop:
    # Vectorized loop: i = 1, 5, 9, ... while i < r8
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

    # Divide by 3.0
    vdivpd %ymm2, %ymm0, %ymm0

    # Store to dst[i..i+3]
    vmovupd %ymm0, (%rcx,%rax,8)

    add $4, %rax
    jmp .vector_loop

.scalar_loop:
    # Scalar loop: i from r8 to n-2 inclusive (i < r9)
    cmp %r9, %rax
    jge .half_step_done

    # dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0
    vmovsd -8(%rdx,%rax,8), %xmm0       # src[i-1]
    vaddsd (%rdx,%rax,8), %xmm0, %xmm0  # + src[i]
    vaddsd 8(%rdx,%rax,8), %xmm0, %xmm0 # + src[i+1]
    vdivsd %xmm2, %xmm0, %xmm0          # / 3.0 (xmm2 holds low 64 bits of ymm2 = 3.0)
    vmovsd %xmm0, (%rcx,%rax,8)         # dst[i]

    inc %rax
    jmp .scalar_loop

.half_step_done:
    # Swap source and destination pointers
    xchg %rdx, %rcx

    # Next half-step
    dec %rdi
    jnz .half_step_loop

    # Clean up upper YMM state and return
    vzeroupper
    ret

.size jacobi1d, .-jacobi1d
