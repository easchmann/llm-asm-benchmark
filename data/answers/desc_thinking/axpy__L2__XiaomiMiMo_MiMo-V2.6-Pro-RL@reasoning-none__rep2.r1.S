    .text
    .globl axpy
    .type axpy, @function
axpy:
    # Arguments (System V AMD64 ABI):
    #   rdi = n
    #   xmm0 = a
    #   rsi = x (pointer to const double)
    #   rdx = y (pointer to double, in/out)

    xor     %rcx, %rcx              # rcx = i (loop counter)

    cmp     $4, %rdi
    jl      .loop_scalar            # if n < 4, fallback to scalar loop

    # Broadcast 'a' to all 4 lanes of ymm4
    # vbroadcastsd reads 64 bits from memory
    sub     $8, %rsp                # Align stack to 16 bytes
    movsd   %xmm0, (%rsp)
    vbroadcastsd (%rsp), %ymm4      # ymm4 = [a, a, a, a]
    add     $8, %rsp

    mov     %rdi, %r8
    and     $-4, %r8                # r8 = n rounded down to multiple of 4

.loop_vector:
    movupd  (%rsi, %rcx, 8), %xmm5   # Load x[i], x[i+1]
    movupd  16(%rsi, %rcx, 8), %xmm6 # Load x[i+2], x[i+3]
    vextractf128 $1, %ymm4, %xmm9    # Get upper half of 'a' into xmm9

    movupd  (%rdx, %rcx, 8), %xmm7   # Load y[i], y[i+1]
    movupd  16(%rdx, %rcx, 8), %xmm8 # Load y[i+2], y[i+3]

    # y = a*x + y
    vmulpd  %xmm5, %xmm4, %xmm0      # temp = a * x_low
    vaddpd  %xmm0, %xmm7, %xmm7      # y_low = temp + y_low

    vmulpd  %xmm6, %xmm9, %xmm0      # temp = a * x_high
    vaddpd  %xmm0, %xmm8, %xmm8      # y_high = temp + y_high

    movupd  %xmm7, (%rdx, %rcx, 8)
    movupd  %xmm8, 16(%rdx, %rcx, 8)

    add     $4, %rcx
    cmp     %r8, %rcx
    jl      .loop_vector

    cmp     %rdi, %rcx
    je      .done                   # If n is multiple of 4, done

.loop_scalar:
    movsd   (%rsi, %rcx, 8), %xmm1  # Load x[i]
    mulsd   %xmm0, %xmm1            # temp = a * x[i]
    movsd   (%rdx, %rcx, 8), %xmm2  # Load y[i]
    addsd   %xmm1, %xmm2            # y[i] = temp + y[i]
    movsd   %xmm2, (%rdx, %rcx, 8)  # Store y[i]
    inc     %rcx
    cmp     %rdi, %rcx
    jl      .loop_scalar

.done:
    vzeroupper
    ret
    .size axpy, .-axpy
