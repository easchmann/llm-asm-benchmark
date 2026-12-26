.section .rodata
.align 32
.LC_three_avx:
    .double 3.0, 3.0, 3.0, 3.0
.align 8
.LC_three_scalar:
    .double 3.0

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Convert tsteps to half-step count (2 * tsteps)
    shl     $1, %rdi

    # Load constant 3.0 into ymm2 (broadcast to 4 lanes)
    vmovapd .LC_three_avx(%rip), %ymm2

    # r9 = n - 1 (end of interior, exclusive bound for scalar loop)
    mov     %rsi, %r9
    dec     %r9

    # r8 = 1 + ((n - 2) & -4) (end of vector part, exclusive)
    mov     %rsi, %r8
    sub     $2, %r8
    and     $-4, %r8
    inc     %r8

.half_step_loop:
    test    %rdi, %rdi
    jz      .done

    # Vectorized part: process 4 doubles per iteration
    # i starts at 1 (first interior element)
    mov     $1, %rax

.vector_loop:
    cmp     %r8, %rax
    jge     .scalar_part

    # Load three overlapping vectors: src[i-1..i+2], src[i..i+3], src[i+1..i+4]
    vmovupd -8(%rdx,%rax,8), %ymm0      # src[i-1] .. src[i+2]
    vmovupd (%rdx,%rax,8), %ymm1        # src[i]   .. src[i+3]
    vmovupd 8(%rdx,%rax,8), %ymm3       # src[i+1] .. src[i+4]

    # Sum the three vectors
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    # Divide by 3.0
    vdivpd  %ymm2, %ymm0, %ymm0

    # Store to dst[i..i+3]
    vmovupd %ymm0, (%rcx,%rax,8)

    add     $4, %rax
    jmp     .vector_loop

.scalar_part:
    # Scalar cleanup for remaining interior elements
.scalar_loop:
    cmp     %r9, %rax
    jge     .swap_pointers

    # Load src[i-1], src[i], src[i+1]
    vmovsd  -8(%rdx,%rax,8), %xmm0
    vmovsd  (%rdx,%rax,8), %xmm1
    vmovsd  8(%rdx,%rax,8), %xmm3

    # Sum and divide by 3.0
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vdivsd  .LC_three_scalar(%rip), %xmm0, %xmm0

    # Store to dst[i]
    vmovsd  %xmm0, (%rcx,%rax,8)

    inc     %rax
    jmp     .scalar_loop

.swap_pointers:
    # Swap source and destination pointers for next half-step
    xchg    %rdx, %rcx

    dec     %rdi
    jmp     .half_step_loop

.done:
    vzeroupper
    ret

.size jacobi1d, .-jacobi1d
