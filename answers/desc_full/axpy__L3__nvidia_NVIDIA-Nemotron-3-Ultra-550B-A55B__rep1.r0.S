.section .text
.globl axpy
.type axpy, @function
axpy:
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = x (const double *)
    # rdx = y (double *)

    vbroadcastsd %xmm0, %ymm0          # Broadcast 'a' to all 4 lanes of ymm0.
                                       # xmm0 (low 128 bits of ymm0) now holds [a, a] for 2-element ops.

    cmp $4, %rdi
    jl .L_remainder_2

.L_loop4:
    vmovupd (%rsi), %ymm1              # Load 4 doubles from x (unaligned)
    vmovupd (%rdx), %ymm2              # Load 4 doubles from y (unaligned)
    vmulpd %ymm0, %ymm1, %ymm1         # ymm1 = x * a
    vaddpd %ymm1, %ymm2, %ymm2         # ymm2 = y + x*a
    vmovupd %ymm2, (%rdx)              # Store result to y
    add $32, %rsi                      # Advance x by 4 elements (32 bytes)
    add $32, %rdx                      # Advance y by 4 elements
    sub $4, %rdi                       # Decrement count
    cmp $4, %rdi
    jge .L_loop4

.L_remainder_2:
    cmp $2, %rdi
    jl .L_remainder_1

    vmovupd (%rsi), %xmm1              # Load 2 doubles from x
    vmovupd (%rdx), %xmm2              # Load 2 doubles from y
    vmulpd %xmm0, %xmm1, %xmm1         # xmm1 = x * a (xmm0 contains [a, a])
    vaddpd %xmm1, %xmm2, %xmm2         # xmm2 = y + x*a
    vmovupd %xmm2, (%rdx)              # Store result to y
    add $16, %rsi
    add $16, %rdx
    sub $2, %rdi

.L_remainder_1:
    cmp $1, %rdi
    jl .L_done

    vmovsd (%rsi), %xmm1               # Load 1 double from x
    vmulsd %xmm0, %xmm1, %xmm1         # xmm1 = x * a (low 64 bits of xmm0)
    vaddsd (%rdx), %xmm1, %xmm1        # xmm1 += y
    vmovsd %xmm1, (%rdx)               # Store result to y

.L_done:
    vzeroupper                         # Clean upper YMM state for SSE compatibility
    ret

.size axpy, .-axpy
