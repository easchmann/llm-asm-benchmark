.section .text
.globl scal
.type scal, @function
scal:
    # Arguments: n in %rdi, a in %xmm0, x in %rsi
    # Broadcast scalar a to all lanes of %ymm0
    vbroadcastsd %xmm0, %ymm0

    # Process vectors of 4 doubles (AVX 256-bit)
    mov %rdi, %rcx            # copy n to rcx
    shr $2, %rcx              # rcx = n / 4
    jz .Lremainder            # if n < 4, skip vector loop

.Lvector_loop:
    vmovupd (%rsi), %ymm1     # load 4 doubles (unaligned)
    vmulpd %ymm0, %ymm1, %ymm1 # multiply by a
    vmovupd %ymm1, (%rsi)     # store back
    add $32, %rsi             # advance pointer by 4*8 bytes
    dec %rcx
    jnz .Lvector_loop

.Lremainder:
    # Process remaining 0-3 elements (scalar)
    mov %rdi, %rax
    and $3, %rax              # rax = n % 4
    jz .Ldone

.Lscalar_loop:
    vmovsd (%rsi), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rsi)
    add $8, %rsi
    dec %rax
    jnz .Lscalar_loop

.Ldone:
    ret

.size scal, .-scal
