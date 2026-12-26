    .section .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # System V calling convention:
    #   %rdi = n (long)
    #   %rsi = x (const double *)
    #   return value in %xmm0

    # Initialize accumulator to 0
    xorps   %xmm0, %xmm0      # sum = 0.0
    xorps   %xmm1, %xmm1      # temp register for x[i]

    movq    %rdi, %rcx        # rcx = n (remaining count)
    movq    %rsi, %r8         # r8 = x pointer

.Lmain_loop:
    testq   %rcx, %rcx
    jle     .Ldone             # if n <= 0, done

    # Load one double from x
    movsd   (%r8), %xmm1       # xmm1 = x[i]
    mulsd   %xmm1, %xmm1       # xmm1 = x[i]^2
    addsd   %xmm1, %xmm0       # xmm0 += x[i]^2

    addq    $8, %r8            # x += 8 bytes (one double)
    subq    $1, %rcx           # n -= 1

    jmp     .Lmain_loop

.Ldone:
    sqrtsd  %xmm0, %xmm0      # xmm0 = sqrt(sum of squares)
    ret

    .size nrm2, .-nrm2
