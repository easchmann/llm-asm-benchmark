	.text
	.globl scal
	.type scal, @function

scal:
    # Arguments (System V AMD64 ABI):
    # rdi  = n
    # xmm0 = a
    # rsi  = x

    # Move 'a' from xmm0 to xmm1
    movsd   xmm1, xmm0

    # Broadcast 'a' to all 4 lanes of ymm1
    vmovddup ymm1, xmm1

    # Compute vector count (rcx = n / 4) and remainder (rdi = n % 4)
    mov     rcx, rdi
    shr     rcx, 2
    and     rdi, 3

    # Skip vector loop if no full groups of 4
    test    rcx, rcx
    jz      .Lscalar_loop

.Lvector_loop:
    # Load 4 doubles (32 bytes) unaligned
    vmovupd ymm0, (rsi)

    # Multiply by 'a' (broadcast in ymm1)
    vmulpd  ymm0, ymm0, ymm1

    # Store back
    vmovupd (rsi), ymm0

    # Advance pointer by 32 bytes
    add     rsi, 32

    # Decrement counter
    dec     rcx
    jnz     .Lvector_loop

.Lscalar_loop:
    # Check if there are any remaining scalar elements
    test    rdi, rdi
    jz      .Lend

.Lscalar_iter:
    # Load 1 double
    movsd   xmm0, (rsi)

    # Multiply by 'a' (low 64 bits of xmm1)
    mulsd   xmm0, xmm1

    # Store back
    movsd   (rsi), xmm0

    # Advance pointer by 8 bytes
    add     rsi, 8

    # Decrement counter
    dec     rdi
    jnz     .Lscalar_iter

.Lend:
    # Clear upper parts of YMM registers to avoid SSE/AVX transition penalty
    vzeroupper

    ret

	.size scal, .-scal
