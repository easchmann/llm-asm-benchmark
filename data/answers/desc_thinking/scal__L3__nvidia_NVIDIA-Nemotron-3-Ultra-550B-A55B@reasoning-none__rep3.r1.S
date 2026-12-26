.section .text
.globl scal
.type scal, @function

scal:
    # System V AMD64 calling convention:
    # rdi = n (long, 64-bit integer)
    # xmm0 = a (double)
    # rsi = x (double*, 64-bit pointer)

    # Broadcast scalar 'a' (in xmm0) to all 4 lanes of ymm0
    vbroadcastsd ymm0, xmm0

    # Check if n < 4
    cmp rdi, 4
    jl .L_scalar_loop

    # Vector loop: process 4 doubles per iteration using YMM registers
    # rdx = n - 4 (max start index for a full vector)
    mov rdx, rdi
    sub rdx, 4
    xor rcx, rcx                # rcx = index = 0

.L_vector_loop:
    vmovupd ymm1, [rsi + rcx*8] # Load 4 doubles (unaligned)
    vmulpd ymm1, ymm1, ymm0     # Multiply by a
    vmovupd [rsi + rcx*8], ymm1 # Store 4 doubles
    add rcx, 4
    cmp rcx, rdx
    jle .L_vector_loop          # Loop while index <= n-4

    # Scalar cleanup loop for remaining 0-3 elements
.L_scalar_loop:
    cmp rcx, rdi
    jge .L_done

    vmovsd xmm1, [rsi + rcx*8]  # Load 1 double
    vmulsd xmm1, xmm1, xmm0     # Multiply by a (xmm0 still holds 'a' in low 64 bits)
    vmovsd [rsi + rcx*8], xmm1  # Store 1 double
    inc rcx
    jmp .L_scalar_loop

.L_done:
    vzeroupper                  # Clean upper YMM state for ABI compliance
    ret

.size scal, .-scal
