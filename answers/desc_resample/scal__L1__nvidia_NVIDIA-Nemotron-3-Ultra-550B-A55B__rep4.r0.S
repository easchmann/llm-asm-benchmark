.section .text
.globl scal
.type scal, @function
scal:
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = x (double *)

    # Broadcast scalar a to all four lanes of ymm0
    vbcastsd ymm0, xmm0

    # Compute number of full 4-element vectors
    mov rax, rdi
    shr rax, 2               # rax = n / 4
    test rax, rax
    jz .Lremainder

.Lvec_loop:
    vmovupd ymm1, [rsi]      # Load 4 doubles (unaligned)
    vmulpd ymm1, ymm1, ymm0  # Multiply by a
    vmovupd [rsi], ymm1      # Store 4 doubles (unaligned)
    add rsi, 32              # Advance pointer by 4*8 = 32 bytes
    dec rax
    jnz .Lvec_loop

.Lremainder:
    and rdi, 3               # rdi = n % 4
    jz .Lend

.Lscalar_loop:
    movsd xmm1, [rsi]        # Load one double
    mulsd xmm1, xmm0         # Multiply by a (xmm0 still holds original a)
    movsd [rsi], xmm1        # Store result
    add rsi, 8
    dec rdi
    jnz .Lscalar_loop

.Lend:
    ret
.size scal, .-scal
