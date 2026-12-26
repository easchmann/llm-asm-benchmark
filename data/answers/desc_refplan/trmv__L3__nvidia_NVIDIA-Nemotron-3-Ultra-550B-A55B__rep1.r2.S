.file "trmv.S"
.text
.globl trmv
.type trmv, @function
trmv:
    # System V AMD64 calling convention:
    #   rdi = n (long)
    #   rsi = L (const double *)
    #   rdx = x (const double *)
    #   rcx = y (double *)

    test    %rdi, %rdi          # n <= 0 guard (spec says n >= 1)
    jle     .L_return

    xor     %r8, %r8            # r8 = row index i = 0

.L_outer_loop:
    cmp     %r8, %rdi           # if i >= n, done
    jge     .L_return

    vxorpd  %ymm0, %ymm0, %ymm0 # clear vector accumulator (ymm0 = 0)

    mov     %r8, %r10
    inc     %r10                # r10 = i + 1 (number of valid columns in row i)
    mov     %r10, %r11
    and     $-4, %r11           # r11 = (i + 1) & -4  (largest multiple of 4 <= i+1)

    xor     %r9, %r9            # r9 = column index j = 0

.L_vector_loop:
    cmp     %r9, %r11           # while j < r11
    jge     .L_reduce

    # Load 4 doubles from L[row + j] and x[j]
    vmovupd (%rsi, %r9, 8), %ymm1     # ymm1 = L[i][j..j+3]
    vmovupd (%rdx, %r9, 8), %ymm2     # ymm2 = x[j..j+3]

    # Multiply and accumulate: ymm0 += ymm1 * ymm2
    vmulpd  %ymm2, %ymm1, %ymm1       # ymm1 = ymm1 * ymm2
    vaddpd  %ymm1, %ymm0, %ymm0       # ymm0 = ymm0 + ymm1

    add     $4, %r9
    jmp     .L_vector_loop

.L_reduce:
    # Horizontal reduction of ymm0 (4 lanes) to scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1     # xmm1 = high 128 bits of ymm0
    vaddpd  %xmm1, %xmm0, %xmm0       # xmm0 = low128 + high128 (two partial sums)
    vhaddpd %xmm0, %xmm0, %xmm0       # xmm0 = horizontal add -> sum in low 64 bits

    # Scalar cleanup for remaining columns j = r11 .. i
.L_scalar_loop:
    cmp     %r9, %r8           # if j > i, done
    jg      .L_store           # use jg (signed) since indices are non-negative

    vmovsd  (%rsi, %r9, 8), %xmm1     # xmm1 = L[i][j]
    vmovsd  (%rdx, %r9, 8), %xmm2     # xmm2 = x[j]
    vmulsd  %xmm2, %xmm1, %xmm1       # xmm1 = L[i][j] * x[j]
    vaddsd  %xmm1, %xmm0, %xmm0       # xmm0 += xmm1

    inc     %r9
    jmp     .L_scalar_loop

.L_store:
    vmovsd  %xmm0, (%rcx, %r8, 8)     # y[i] = sum

    # Advance to next row: L += n * sizeof(double)
    lea     (%rsi, %rdi, 8), %rsi

    inc     %r8
    jmp     .L_outer_loop

.L_return:
    vzeroupper
    ret

.size trmv, .-trmv
