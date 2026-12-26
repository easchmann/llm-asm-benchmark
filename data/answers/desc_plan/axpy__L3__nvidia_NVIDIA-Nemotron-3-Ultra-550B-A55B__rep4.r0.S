.text
.globl axpy
.type axpy, @function

axpy:
    # RDI = n (long)
    # XMM0 = a (double)
    # RSI = x (const double *)
    # RDX = y (double *)

    # Broadcast scalar a to all lanes of YMM0
    vbroadcastsd %xmm0, %ymm0

    # Vector loop counter: n / 4
    mov %rdi, %rcx
    shr $2, %rcx              # RCX = n >> 2

    # Skip vector loop if n < 4
    test %rcx, %rcx
    jz remainder_setup

vector_loop:
    vmovupd (%rsi), %ymm1         # load 4 doubles from x
    vmulpd %ymm0, %ymm1, %ymm1    # ymm1 = a * x
    vmovupd (%rdx), %ymm2         # load 4 doubles from y
    vaddpd %ymm1, %ymm2, %ymm2    # ymm2 = y + a*x
    vmovupd %ymm2, (%rdx)         # store result to y

    add $32, %rsi                 # advance x by 4 doubles (32 bytes)
    add $32, %rdx                 # advance y by 4 doubles (32 bytes)

    dec %rcx
    jnz vector_loop

remainder_setup:
    # Compute remainder: n % 4 (original n still in RDI)
    and $3, %rdi                  # RDI = n & 3
    test %rdi, %rdi
    jz done

scalar_loop:
    movsd (%rsi), %xmm1           # load one double from x
    mulsd %xmm0, %xmm1            # multiply by a
    addsd (%rdx), %xmm1           # add y[i]
    movsd %xmm1, (%rdx)           # store back to y

    add $8, %rsi                  # advance by 1 double (8 bytes)
    add $8, %rdx
    dec %rdi
    jnz scalar_loop

done:
    vzeroupper                    # avoid AVX-SSE transition penalty
    ret

.size axpy, .-axpy
