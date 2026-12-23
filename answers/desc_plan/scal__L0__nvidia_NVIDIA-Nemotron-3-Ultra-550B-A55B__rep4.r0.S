.section .text
.globl scal
.type scal, @function

scal:
    # RDI = n (long)
    # XMM0 = a (double)
    # RSI = x (double*)

    # Broadcast scalar 'a' to all 4 lanes of YMM0
    vbroadcastsd %xmm0, %ymm0

    # Compute vector loop count (n / 4) and remainder (n % 4)
    mov %rdi, %rax          # copy n to rax
    shr $2, %rax            # rax = n / 4 (vector count)
    mov %rax, %rcx          # rcx = vector loop counter

    # Compute remainder: n & 3
    mov %rdi, %rdx
    and $3, %rdx            # rdx = n % 4 (scalar loop counter)

    # Vector loop (AVX2, 4 doubles per iteration)
    test %rcx, %rcx
    jz .Lscalar_loop

.Lvector_loop:
    vmovupd (%rsi), %ymm1        # load 4 doubles (unaligned)
    vmulpd %ymm0, %ymm1, %ymm1   # multiply by broadcasted 'a'
    vmovupd %ymm1, (%rsi)        # store 4 doubles (unaligned)
    add $32, %rsi                # advance pointer by 32 bytes (4*8)
    dec %rcx
    jnz .Lvector_loop

# Scalar cleanup loop (handles remaining 0-3 elements)
.Lscalar_loop:
    test %rdx, %rdx
    jz .Ldone

.Lscalar_iter:
    movsd (%rsi), %xmm1          # load one double
    mulsd %xmm0, %xmm1           # multiply by scalar 'a' (still in xmm0)
    movsd %xmm1, (%rsi)          # store back
    add $8, %rsi                 # advance pointer by 8 bytes
    dec %rdx
    jnz .Lscalar_iter

.Ldone:
    ret

.size scal, .-scal
