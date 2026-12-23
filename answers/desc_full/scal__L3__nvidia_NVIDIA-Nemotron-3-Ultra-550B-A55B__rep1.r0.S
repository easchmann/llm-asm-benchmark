.text
.globl scal
.type scal, @function
.align 16
scal:
    # RDI = n (long)
    # XMM0 = a (double)
    # RSI = x (double*)

    # Broadcast scalar a to all 4 lanes of YMM0
    vbroadcastsd ymm0, xmm0

    # Compute vector loop count (n / 4)
    mov rcx, rdi
    shr rcx, 2                  # rcx = n >> 2
    test rcx, rcx
    jz .Lscalar                 # if n < 4, skip vector loop

.Lvector:
    vmovupd ymm1, [rsi]         # load 4 doubles (unaligned)
    vmulpd ymm1, ymm1, ymm0     # multiply by a
    vmovupd [rsi], ymm1         # store back
    add rsi, 32                 # advance pointer by 4*8 = 32 bytes
    dec rcx
    jnz .Lvector

.Lscalar:
    # Handle remainder (n % 4) elements
    and edi, 3                  # edi = n & 3
    test edi, edi
    jz .Ldone

    # Use scalar SSE2 instructions for remainder
    # XMM0 still holds a in its low 64 bits
    mov ecx, edi                # remainder count
.Lscalar_loop:
    movsd xmm1, [rsi]           # load one double
    mulsd xmm1, xmm0            # multiply by a
    movsd [rsi], xmm1           # store back
    add rsi, 8
    dec ecx
    jnz .Lscalar_loop

.Ldone:
    ret
.size scal, .-scal
