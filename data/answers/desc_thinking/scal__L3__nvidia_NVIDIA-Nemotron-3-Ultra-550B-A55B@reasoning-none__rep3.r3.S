.section .text
.globl scal
.type scal, @function

scal:
    # System V AMD64 calling convention:
    # rdi = n (long, 64-bit integer)
    # xmm0 = a (double)
    # rsi = x (double*, 64-bit pointer)

    # Broadcast scalar 'a' (in xmm0) to all 4 lanes of ymm0
    vbroadcastsd xmm0, ymm0

    # Check if n < 4
    cmpq $4, %rdi
    jl .L_scalar_loop

    # Vector loop: process 4 doubles per iteration using YMM registers
    # rdx = n - 4 (max start index for a full vector)
    movq %rdi, %rdx
    subq $4, %rdx
    xorq %rcx, %rcx                # rcx = index = 0

.L_vector_loop:
    vmovupd (%rsi, %rcx, 8), %ymm1 # Load 4 doubles (unaligned)
    vmulpd %ymm0, %ymm1, %ymm1     # Multiply by a
    vmovupd %ymm1, (%rsi, %rcx, 8) # Store 4 doubles
    addq $4, %rcx
    cmpq %rdx, %rcx
    jle .L_vector_loop             # Loop while index <= n-4

    # Scalar cleanup loop for remaining 0-3 elements
.L_scalar_loop:
    cmpq %rdi, %rcx
    jge .L_done

    vmovsd (%rsi, %rcx, 8), %xmm1  # Load 1 double
    vmulsd %xmm0, %xmm1, %xmm1     # Multiply by a (xmm0 still holds 'a' in low 64 bits)
    vmovsd %xmm1, (%rsi, %rcx, 8)  # Store 1 double
    incq %rcx
    jmp .L_scalar_loop

.L_done:
    vzeroupper                     # Clean upper YMM state for ABI compliance
    ret

.size scal, .-scal
