.section .text
.p2align 4
.globl axpy
.type axpy, @function

axpy:
    # System V AMD64 ABI:
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = x (const double*)
    # rdx = y (double*)

    movq    %rdi, %rcx            # rcx = n
    shrq    $2, %rcx              # rcx = n / 4 (number of AVX2 iterations)
    je      1f                    # if n < 4, skip vector loop

    vbroadcastsd %xmm0, %ymm0     # ymm0 = [a, a, a, a]

    .p2align 4
2:  # Vectorized loop (4 doubles per iteration)
    vmovupd (%rsi), %ymm1         # load x[i..i+3]
    vmovupd (%rdx), %ymm2         # load y[i..i+3]
    vfmadd231pd %ymm0, %ymm1, %ymm2  # ymm2 = a * x + y
    vmovupd %ymm2, (%rdx)         # store y[i..i+3]
    addq    $32, %rsi             # advance x by 4*8 bytes
    addq    $32, %rdx             # advance y by 4*8 bytes
    decq    %rcx
    jne     2b

1:  # Remainder handling (n % 4 elements)
    andq    $3, %rdi              # rdi = n % 4
    je      3f                    # if remainder 0, done

    # Scalar cleanup loop (xmm0 still holds 'a' in low 64 bits)
    .p2align 4
3:
    movsd   (%rsi), %xmm1         # load x[i]
    movsd   (%rdx), %xmm2         # load y[i]
    mulsd   %xmm0, %xmm1          # xmm1 = a * x[i]
    addsd   %xmm1, %xmm2          # xmm2 = a*x[i] + y[i]
    movsd   %xmm2, (%rdx)         # store y[i]
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jne     3b

4:
    ret

.size axpy, .-axpy
