.text
.globl spark_cfldt
.type spark_cfldt, @function

# double spark_cfldt(long n, const double *q, double dx, double cfl)
#
# System V AMD64 ABI:
#   rdi = n
#   rsi = q (pointer to array of 7*n doubles)
#   xmm0 = dx
#   xmm1 = cfl
#   return in xmm0

spark_cfldt:
    # Save callee-saved registers we'll use
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbx
    push %rax

    # Arguments:
    # n is in rdi
    # q is in rsi
    # dx is in xmm0
    # cfl is in xmm1

    # Save n to r12
    mov %rdi, %r12

    # Save q pointer to r13
    mov %rsi, %r13

    # Save dx in xmm2 (so we can reuse xmm0 for cfl and result)
    movsd %xmm0, %xmm2

    # cfl is in xmm1, save it to xmm3
    movsd %xmm1, %xmm3

    # 1/dx
    movsd $1.0, %xmm0
    divsd %xmm2, %xmm0       # xmm0 = 1/dx

    # max_rate = 0.0
    xorpd %xmm4, %xmm4      # xmm4 = max_rate = 0.0

    # Preload the absolute value mask: 0x7FFFFFFFFFFFFFFF
    movabs $0x7FFFFFFFFFFFFFFF, %rax
    movq %rax, %xmm10        # xmm10 = sign-clearing mask

    # Loop over n cells
    # Each cell has 7 doubles.
    # For cell i:
    #   density  = q[7*i + 0]  offset 0
    #   vx       = q[7*i + 1]  offset 8
    #   pressure = q[7*i + 4]  offset 32
    #   gamma    = q[7*i + 5]  offset 40
    #
    # sound_speed = sqrt(gamma * pressure / density)
    # rate = (|vx| + sound_speed) * (1/dx)
    # max_rate = max(max_rate, rate)

    # Use r14 as loop counter, r15 as current cell index
    mov %r12, %r14          # r14 = n (loop count)
    xor %r15, %r15          # r15 = 0 (cell index)

.loop:
    # Byte offset for cell i: 7*i*8 = 56*i
    # Compute rax = r15 * 56
    mov %r15, %rax
    mov $56, %rcx
    mul %rcx                  # rax = r15 * 56 (lower 64 bits)

    # base = r13 + rax
    lea (%r13, %rax), %rbx   # %rbx = q + 7*i*8 bytes

    # Load density, vx, pressure, gamma
    movsd 0(%rbx),  %xmm5    # density
    movsd 8(%rbx),  %xmm6    # vx
    movsd 32(%rbx), %xmm7    # pressure
    movsd 40(%rbx), %xmm8    # gamma

    # |vx|
    movapd %xmm6, %xmm9
    andpd %xmm10, %xmm9        # xmm9 = |vx|

    # gamma * pressure
    mulpd %xmm8, %xmm7         # xmm7 = pressure * gamma

    # Divide by density
    divpd %xmm5, %xmm7         # xmm7 = (gamma * pressure) / density = sound_speed^2

    # sqrt
    sqrtsd %xmm7, %xmm7        # xmm7 = sound_speed

    # rate = (|vx| + sound_speed) * (1/dx)
    addsd %xmm9, %xmm7         # xmm7 = |vx| + sound_speed
    mulsd %xmm0, %xmm7         # xmm7 = (|vx| + sound_speed) * (1/dx) = rate

    # max_rate = max(max_rate, rate)
    maxsd %xmm7, %xmm4         # xmm4 = max(xmm4, xmm7)

    # Decrement loop counter, increment cell index
    dec %r14
    inc %r15
    jnz .loop

    # Now compute result: cfl / max_rate, or DBL_MAX if max_rate == 0
    # xmm3 = cfl
    # xmm4 = max_rate

    # Check if max_rate == 0
    xorpd %xmm5, %xmm5
    comisd %xmm4, %xmm5        # compare max_rate with 0
    jz .return_dbmax            # if max_rate == 0, return DBL_MAX

    # result = cfl / max_rate
    divsd %xmm4, %xmm3         # xmm3 = cfl / max_rate
    movsd %xmm3, %xmm0         # return in xmm0

    pop %rax
    pop %rbx
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    ret

.return_dbmax:
    # Load DBL_MAX = 1.7976931348623157e+308
    # As bits: 0x7FEFFFFFFFFFFFFF
    movabs $0x7FEFFFFFFFFFFFFF, %rax
    movq %rax, %xmm0

    pop %rax
    pop %rbx
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    ret

.size spark_cfldt, .-spark_cfldt
