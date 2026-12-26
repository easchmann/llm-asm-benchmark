.section .text
.globl trmv
.type trmv, @function
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    xor %r8, %r8              # i = 0
    test %rdi, %rdi
    jle .Lreturn              # n <= 0 (guard, though n >= 1 per spec)

.Louter:
    vxorpd %ymm0, %ymm0, %ymm0   # clear accumulator

    # r10 = i + 1, r11 = (i + 1) & -4
    mov %r8, %r10
    inc %r10
    mov %r10, %r11
    and $-4, %r11

    xor %r9, %r9              # j = 0
    test %r11, %r11
    jz .Lscalar               # skip vector loop if no full 4-element chunks

.Lvector:
    vmovupd (%rsi,%r9,8), %ymm1        # load L[i][j..j+3]
    vmovupd (%rdx,%r9,8), %ymm2        # load x[j..j+3]
    vmulpd %ymm2, %ymm1, %ymm1         # ymm1 = L * x
    vaddpd %ymm1, %ymm0, %ymm0         # accumulate
    add $4, %r9
    cmp %r11, %r9
    jl .Lvector

.Lscalar:
    # horizontal reduction of ymm0 to a scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0        # xmm0[0] = sum of 4 lanes

    # scalar loop for remaining j up to i (limit r10 = i+1)
.Lscalar_loop:
    cmp %r10, %r9
    jge .Lstore
    vmovsd (%rsi,%r9,8), %xmm1         # load L[i][j]
    vmulsd (%rdx,%r9,8), %xmm1, %xmm1  # multiply by x[j]
    vaddsd %xmm1, %xmm0, %xmm0         # accumulate
    inc %r9
    jmp .Lscalar_loop

.Lstore:
    vmovsd %xmm0, (%rcx,%r8,8)         # store y[i]

    # advance row pointer by 8 * n bytes
    lea (%rsi,%rdi,8), %rsi

    inc %r8
    cmp %rdi, %r8
    jl .Louter

.Lreturn:
    vzeroupper
    ret

.size trmv, .-trmv
