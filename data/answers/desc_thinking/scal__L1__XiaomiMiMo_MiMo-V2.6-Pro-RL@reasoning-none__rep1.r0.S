.scal:
.globl scal
scal:
    # System V calling convention:
    #   rdi: long n (number of elements)
    #   xmm0: double a (scalar multiplier)
    #   rsi: double *x (pointer to array)

    # Broadcast the scalar 'a' (in xmm0) to all 4 lanes of ymm0
    vbroadcastsd ymm0, xmm0

    # Vector loop: process 4 doubles (32 bytes) at a time
.loop_vec:
    cmpq $4, %rdi
    jl .loop_scalar

    vmovupd (%rsi), %ymm1          # load 4 doubles from x
    vmulpd %ymm0, %ymm1, %ymm1     # multiply by a
    vmovupd %ymm1, (%rsi)          # store back to x

    addq $32, %rsi                 # advance x pointer
    subq $4, %rdi                  # decrease n

    jmp .loop_vec

.loop_scalar:
    # Process remaining 1-3 elements
    cmpq $0, %rdi
    jle .done

    vmovsd (%rsi), %xmm1           # load 1 double
    vmulsd %xmm0, %xmm1, %xmm1     # multiply
    vmovsd %xmm1, (%rsi)           # store back

    addq $8, %rsi
    subq $1, %rdi

    jmp .loop_scalar

.done:
    vzeroupper                     # clean up AVX state
    ret
