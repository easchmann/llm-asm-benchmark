    .text
    .globl trmv
    .type trmv, @function
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    xor %r8, %r8            # i = 0
    mov %rsi, %r9            # row_ptr = L + i*n (starts at L)
.Louter:
    cmp %rdi, %r8
    jge .Lend

    lea 1(%r8), %r10         # count = i + 1
    vxorpd %ymm0, %ymm0, %ymm0   # vector accumulator = 0
    xor %r11, %r11            # j = 0

.Lvec_loop:
    lea 4(%r11), %rax
    cmp %r10, %rax
    jg .Lvec_tail             # if j+4 > count, fall to tail
    vmovupd (%r9,%r11,8), %ymm1   # L[i][j..j+3]
    vmovupd (%rdx,%r11,8), %ymm2  # x[j..j+3]
    vmulpd %ymm2, %ymm1, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0
    add $4, %r11
    jmp .Lvec_loop

.Lvec_tail:
    # horizontal-sum the 4 partial sums in ymm0 into xmm0[0]
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.Lscalar_loop:
    cmp %r10, %r11
    jge .Lstore
    vmovsd (%r9,%r11,8), %xmm1
    vmovsd (%rdx,%r11,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    inc %r11
    jmp .Lscalar_loop

.Lstore:
    vmovsd %xmm0, (%rcx,%r8,8)   # y[i] = sum
    lea (%r9,%rdi,8), %r9         # advance row pointer by n elements
    inc %r8
    jmp .Louter

.Lend:
    ret
    .size trmv, .-trmv
