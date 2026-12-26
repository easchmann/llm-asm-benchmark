.section .text
.globl scal
.type scal, @function
scal:
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = x (double*)

    mov %rdi, %rcx              # Copy n to rcx for loop counter
    vbroadcastsd %xmm0, %ymm0   # Broadcast scalar 'a' to all 4 lanes of ymm0 (AVX2)
    test %rcx, %rcx
    jle .Lend                   # Guard for n <= 0 (though spec says n >= 1)

.Lvec_loop:
    cmp $4, %rcx
    jl .Lscalar_loop            # If less than 4 elements remain, go to scalar cleanup

    vmovupd (%rsi), %ymm1       # Load 4 doubles (unaligned)
    vmulpd %ymm0, %ymm1, %ymm1  # Multiply by broadcasted 'a'
    vmovupd %ymm1, (%rsi)       # Store 4 doubles (unaligned)

    add $32, %rsi               # Advance pointer by 4 * 8 = 32 bytes
    sub $4, %rcx                # Decrement count by 4
    jmp .Lvec_loop

.Lscalar_loop:
    test %rcx, %rcx
    jz .Lend                    # No elements left

    vmovsd (%rsi), %xmm1        # Load 1 double
    vmulsd %xmm0, %xmm1, %xmm1  # Multiply by 'a' (low 64 bits of xmm0)
    vmovsd %xmm1, (%rsi)        # Store 1 double

    add $8, %rsi                # Advance pointer by 8 bytes
    dec %rcx                    # Decrement count
    jmp .Lscalar_loop

.Lend:
    vzeroupper                  # Clean upper YMM state for caller
    ret

.size scal, .-scal
