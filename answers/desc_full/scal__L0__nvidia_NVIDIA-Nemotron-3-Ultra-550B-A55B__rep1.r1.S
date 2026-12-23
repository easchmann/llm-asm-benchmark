.text
.globl scal
.type scal, @function

scal:
    # Arguments:
    #   rdi = n (long)
    #   xmm0 = a (double)
    #   rsi = x (double*)

    # Broadcast scalar a to all lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    # Prepare loop counters
    mov %rdi, %rcx            # rcx = n
    mov %rdi, %rdx            # rdx = n
    and $3, %rdx              # rdx = n % 4 (remainder)
    shr $2, %rcx              # rcx = n / 4 (vector iterations)

    test %rcx, %rcx
    jz .Lscalar_loop          # Skip vector loop if n < 4

.Lvector_loop:
    vmovupd (%rsi), %ymm1     # Load 4 doubles (unaligned)
    vmulpd %ymm0, %ymm1, %ymm1 # Multiply by a
    vmovupd %ymm1, (%rsi)     # Store 4 doubles (unaligned)
    add $32, %rsi             # Advance pointer by 4*8 = 32 bytes
    dec %rcx
    jnz .Lvector_loop

.Lscalar_loop:
    test %rdx, %rdx
    jz .Ldone
    movsd (%rsi), %xmm1       # Load one double
    mulsd %xmm0, %xmm1        # Multiply by a (low 64 bits of xmm0)
    movsd %xmm1, (%rsi)       # Store result
    add $8, %rsi              # Advance pointer by 8 bytes
    dec %rdx
    jnz .Lscalar_loop

.Ldone:
    vzeroupper                # Clean up AVX state
    ret

.size scal, .-scal
