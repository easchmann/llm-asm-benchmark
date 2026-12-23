    .text
    .globl  trmv
trmv:
    # rdi = n, rsi = L (row pointer), rdx = x, rcx = y
    # r8 = i (row index), r9 = j (column index)
    # r10 = i + 1 (used entries in row), r11 = r10 & -4
    xor     %r8d, %r8d
.row:                                       # for i = 0; i < n; i++
    lea     1(%r8), %r10                    # r10 = i + 1
    mov     %r10, %r11
    and     $-4, %r11                       # r11 = r10 rounded down to multiple of 4
    vxorpd  %ymm0, %ymm0, %ymm0             # accumulator = 0
    xor     %r9d, %r9d                      # j = 0
.vec:                                       # vector part: j = 0; j < r11; j += 4
    cmp     %r11, %r9
    jae     .vec_done
    vmovupd (%rsi,%r9,8), %ymm1             # L[i][j..j+3]
    vmulpd  (%rdx,%r9,8), %ymm1, %ymm1      # * x[j..j+3]
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %r9
    jmp     .vec
.vec_done:
    # horizontal reduction of ymm0: low double of xmm0 becomes the total sum
    vperm2f128 $1, %ymm0, %ymm0, %ymm1      # ymm1 = [hi(ymm0), lo(ymm0)]
    vaddpd  %ymm1, %ymm0, %ymm0             # lane sums in xmm0 low 128
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0             # total in low double of xmm0
.scalar:                                    # scalar tail: j = r11; j < r10; j++
    cmp     %r10, %r9
    jae     .scalar_done
    vmovsd  (%rsi,%r9,8), %xmm1             # L[i][j]
    vmulsd  (%rdx,%r9,8), %xmm1, %xmm1      # * x[j]
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %r9
    jmp     .scalar
.scalar_done:
    vmovsd  %xmm0, (%rcx,%r8,8)             # y[i] = sum
    lea     (%rsi,%rdi,8), %rsi             # advance L row pointer by 8*n
    inc     %r8
    cmp     %rdi, %r8
    jb      .row
    vzeroupper
    ret
