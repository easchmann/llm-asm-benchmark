.section .rodata
.align 32
.LC3_vec:
    .double 3.0, 3.0, 3.0, 3.0
.align 16
.LC3_scalar:
    .double 3.0

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Convert tsteps to half-steps (2 * tsteps)
    shl     $1, %rdi

    # r9 = n - 1 (end of interior, exclusive upper bound for scalar loop)
    mov     %rsi, %r9
    dec     %r9

    # r8 = 1 + ((n - 2) & -4) (end of vector loop, exclusive upper bound)
    mov     %rsi, %rax
    sub     $2, %rax            # n - 2
    and     $-4, %rax           # align down to multiple of 4
    add     $1, %rax            # start index 1 + aligned_count
    mov     %rax, %r8

    # Load constant 3.0 into ymm2 (broadcast to 4 lanes)
    vmovapd .LC3_vec(%rip), %ymm2

.L_half_step_loop:
    test    %rdi, %rdi
    jz      .L_end

    # Vectorized loop: i = 1, 5, 9, ... while i < r8
    mov     $1, %rax            # i = 1
.L_vector_loop:
    cmp     %r8, %rax
    jge     .L_scalar_loop

    # Load src[i-1 .. i+2] (4 elements starting at i-1)
    vmovupd -8(%rdx,%rax,8), %ymm0
    # Load src[i .. i+3] and add
    vmovupd (%rdx,%rax,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    # Load src[i+1 .. i+4] and add
    vmovupd 8(%rdx,%rax,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    # Divide by 3.0
    vdivpd  %ymm2, %ymm0, %ymm0
    # Store to dst[i .. i+3]
    vmovupd %ymm0, (%rcx,%rax,8)

    add     $4, %rax
    jmp     .L_vector_loop

.L_scalar_loop:
    # Scalar loop: i from current rax while i < r9 (n-1)
    cmp     %r9, %rax
    jge     .L_swap

    # dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0
    vmovsd  -8(%rdx,%rax,8), %xmm0      # src[i-1]
    vaddsd  (%rdx,%rax,8), %xmm0, %xmm0 # + src[i]
    vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0 # + src[i+1]
    vdivsd  .LC3_scalar(%rip), %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%rax,8)

    inc     %rax
    jmp     .L_scalar_loop

.L_swap:
    # Swap source (rdx) and destination (rcx) pointers
    mov     %rdx, %rax
    mov     %rcx, %rdx
    mov     %rax, %rcx

    dec     %rdi
    jmp     .L_half_step_loop

.L_end:
    vzeroupper
    ret

.size jacobi1d, .-jacobi1d
