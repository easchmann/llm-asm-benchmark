    .text
    .globl  trmv
    .type   trmv, @function
trmv:
    xor     %r8d, %r8d                  # i = 0

.row_loop:
    cmp     %rdi, %r8                   # compute i - n; jump if i >= n
    jae     .done

    lea     1(%r8), %r10                # r10 = i + 1 valid entries in this row
    mov     %r10, %r11
    and     $-4, %r11                   # r11 = (i+1) & ~3 : vector part j = 0..r11-1

    vxorps  %ymm0, %ymm0, %ymm0         # zero accumulator (also needed when r11 == 0)
    xor     %r9d, %r9d                  # j = 0

.vec_loop:
    cmp     %r11, %r9                   # compute j - r11; exit if j >= r11
    jae     .reduce
    vmovupd (%rsi,%r9,8), %ymm1         # ymm1 = L[i][j..j+3]
    vmulpd  (%rdx,%r9,8), %ymm1, %ymm1  # ymm1 = L * x[j..j+3]
    vaddpd  %ymm1, %ymm0, %ymm0         # accumulate 4-lane partial sums
    add     $4, %r9
    jmp     .vec_loop

.reduce:
    # Horizontal reduction of the four partial sums in ymm0.
    vextractf128 $1, %ymm0, %xmm1       # xmm1 = high two partial sums
    vaddpd  %xmm1, %xmm0, %xmm1         # xmm1 = {lo0+hi0, lo1+hi1}
    vhaddpd %xmm1, %xmm1, %xmm1         # lane 0 = total of the vector part

    # Scalar remainder: j from r11 to i inclusive.
    mov     %r11, %r9
.scal_loop:
    cmp     %r8, %r9                    # compute j - i; exit if j > i
    ja      .scal_end
    vmovsd  (%rsi,%r9,8), %xmm2         # xmm2 = L[i][j]
    vmulsd  (%rdx,%r9,8), %xmm2, %xmm2  # xmm2 = L[i][j] * x[j]
    vaddsd  %xmm2, %xmm1, %xmm1         # accumulate
    inc     %r9
    jmp     .scal_loop

.scal_end:
    vmovsd  %xmm1, (%rcx,%r8,8)         # y[i] = sum
    lea     (%rsi,%rdi,8), %rsi         # advance row pointer by 8*n bytes
    inc     %r8
    jmp     .row_loop

.done:
    vzeroupper
    ret
    .size   trmv, .-trmv
