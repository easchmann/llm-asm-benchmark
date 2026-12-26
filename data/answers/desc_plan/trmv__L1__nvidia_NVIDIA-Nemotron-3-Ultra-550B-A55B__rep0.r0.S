.globl trmv
.type trmv, @function
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    # r8  = stride (n * 8)
    # r9  = i (outer loop index)
    # r10 = j (inner loop index)
    # r11 = L_row (base of current row)
    # rax = temporary for i-3
    # ymm0 = vector accumulator
    # ymm1 = L chunk
    # ymm2 = x chunk
    # xmm3 = scalar remainder accumulator
    # xmm2 = temporary for horizontal reduction

    xor     r9, r9                # i = 0
    mov     r11, rsi              # L_row = L
    lea     r8, [rdi*8]           # stride = n * 8

.outer_loop:
    vxorpd  ymm0, ymm0, ymm0      # clear vector accumulator
    vxorpd  xmm3, xmm3, xmm3      # clear scalar remainder accumulator
    xor     r10, r10              # j = 0

    # compute i-3 once for vector loop bound
    lea     rax, [r9 - 3]         # rax = i - 3

.vector_loop:
    cmp     r10, rax
    jg      .vector_done          # exit if j > i-3 (signed)

    vmovupd ymm1, [r11 + r10*8]   # load L[i][j..j+3]
    vmovupd ymm2, [rdx + r10*8]   # load x[j..j+3]
    vmulpd  ymm1, ymm1, ymm2      # multiply
    vaddpd  ymm0, ymm0, ymm1      # accumulate
    add     r10, 4                # j += 4
    jmp     .vector_loop

.vector_done:
.remainder_loop:
    cmp     r10, r9
    jg      .remainder_done       # exit if j > i

    vmovsd  xmm1, [r11 + r10*8]   # L[i][j]
    vmovsd  xmm2, [rdx + r10*8]   # x[j]
    vmulsd  xmm1, xmm1, xmm2      # multiply
    vaddsd  xmm3, xmm3, xmm1      # scalar accumulate
    inc     r10
    jmp     .remainder_loop

.remainder_done:
    # horizontal reduction of ymm0
    vextractf128 xmm2, ymm0, 1    # high 128 bits
    vaddpd       xmm0, xmm0, xmm2 # low + high -> two partial sums
    vhaddpd      xmm0, xmm0, xmm0 # horizontal add -> total in both lanes
    vaddsd       xmm0, xmm0, xmm3 # add scalar remainder

    # store result
    vmovsd  [rcx + r9*8], xmm0    # y[i] = sum

    # next row
    add     r11, r8               # L_row += stride
    inc     r9                    # i++
    cmp     r9, rdi
    jl      .outer_loop

    ret
.size trmv, .-trmv
