.globl trmv
.text

trmv:
    # Registers:
    # rdi = n, rsi = L, rdx = x, rcx = y
    # r8 = i (row), r9 = j (column)
    # r10 = i+1, r11 = (i+1) & -4
    # ymm0 = accumulator, ymm1 = temporary

    xor     %r8, %r8               # i = 0

row_loop:
    cmp     %rdi, %r8
    jge     done

    vxorpd  %ymm0, %ymm0, %ymm0   # sum = 0

    lea     1(%r8), %r10           # r10 = i + 1
    mov     %r10, %r11
    and     $-4, %r11              # r11 = (i+1) & -4  (largest multiple of 4 <= i+1)

    xor     %r9, %r9               # j = 0
    cmp     %r11, %r9
    jge     vector_done

vector_loop:
    # Load 4 elements from row L[i][j..j+3] and x[j..j+3]
    vmovupd (%rsi,%r9,8), %ymm1    # L[i][j..j+3]
    vmulpd  (%rdx,%r9,8), %ymm1, %ymm1   # L * x
    vaddpd  %ymm1, %ymm0, %ymm0    # accumulate

    add     $4, %r9
    cmp     %r11, %r9
    jl      vector_loop

vector_done:
    # Reduce ymm0 to scalar in xmm0
    vhaddpd %ymm0, %ymm0, %ymm0    # [a+b, c+d, e+f, g+h]
    vperm2f128 $0x01, %ymm0, %ymm0, %ymm1  # get upper half
    vaddpd  %ymm1, %ymm0, %ymm0    # sum both halves
    vmovsd  %xmm0, %xmm0, %xmm0    # move low 64 bits to scalar position

    # Scalar loop for remaining j: j from r11 up to i
    jmp     scalar_test

scalar_loop:
    movsd   (%rsi,%r9,8), %xmm1    # L[i][j]
    mulsd   (%rdx,%r9,8), %xmm1    # * x[j]
    addsd   %xmm1, %xmm0           # add to sum

    inc     %r9
scalar_test:
    cmp     %r10, %r9              # j <= i?
    jl      scalar_loop

    # Store result to y[i]
    movsd   %xmm0, (%rcx,%r8,8)

    # Advance row pointer
    imul    $8, %rdi, %rax
    add     %rax, %rsi

    inc     %r8
    jmp     row_loop

done:
    vzeroupper
    ret
