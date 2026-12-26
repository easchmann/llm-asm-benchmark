.text
.globl scal
.type scal, @function
.align 16
scal:
    # RDI = n (long)
    # XMM0 = a (double)
    # RSI = x (double*)

    # Broadcast scalar a to all 4 lanes of YMM0
    vbroadcastsd %xmm0, %ymm0

    # Compute vector loop count (n / 4)
    movq %rdi, %rcx
    shrq $2, %rcx                  # rcx = n >> 2
    testq %rcx, %rcx
    jz .Lscalar                    # if n < 4, skip vector loop

.Lvector:
    vmovupd (%rsi), %ymm1          # load 4 doubles (unaligned)
    vmulpd %ymm1, %ymm0, %ymm1     # multiply by a (ymm1 = ymm1 * ymm0)
    vmovupd %ymm1, (%rsi)          # store back
    addq $32, %rsi                 # advance pointer by 4*8 = 32 bytes
    decq %rcx
    jnz .Lvector

.Lscalar:
    # Handle remainder (n % 4) elements
    andl $3, %edi                  # edi = n & 3
    testl %edi, %edi
    jz .Ldone

    # Use scalar SSE2 instructions for remainder
    # XMM0 still holds a in its low 64 bits
    movl %edi, %ecx                # remainder count
.Lscalar_loop:
    movsd (%rsi), %xmm1            # load one double
    mulsd %xmm0, %xmm1             # multiply by a
    movsd %xmm1, (%rsi)            # store back
    addq $8, %rsi
    decl %ecx
    jnz .Lscalar_loop

.Ldone:
    ret
.size scal, .-scal
