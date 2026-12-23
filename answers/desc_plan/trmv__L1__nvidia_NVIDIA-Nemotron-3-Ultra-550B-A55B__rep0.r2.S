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

    xorq    %r9, %r9                # i = 0
    movq    %rsi, %r11              # L_row = L
    leaq    (,%rdi,8), %r8          # stride = n * 8

.outer_loop:
    vxorpd  %ymm0, %ymm0, %ymm0     # clear vector accumulator
    vxorpd  %xmm3, %xmm3, %xmm3     # clear scalar remainder accumulator
    xorq    %r10, %r10              # j = 0

    # compute i-3 once for vector loop bound
    leaq    -3(%r9), %rax           # rax = i - 3

.vector_loop:
    cmpq    %rax, %r10
    jg      .vector_done            # exit if j > i-3 (signed)

    vmovupd (%r11,%r10,8), %ymm1    # load L[i][j..j+3]
    vmovupd (%rdx,%r10,8), %ymm2    # load x[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1     # multiply
    vaddpd  %ymm1, %ymm0, %ymm0     # accumulate
    addq    $4, %r10                # j += 4
    jmp     .vector_loop

.vector_done:
.remainder_loop:
    cmpq    %r9, %r10
    jg      .remainder_done         # exit if j > i

    vmovsd  (%r11,%r10,8), %xmm1    # L[i][j]
    vmovsd  (%rdx,%r10,8), %xmm2    # x[j]
    vmulsd  %xmm2, %xmm1, %xmm1     # multiply
    vaddsd  %xmm1, %xmm3, %xmm3     # scalar accumulate
    incq    %r10
    jmp     .remainder_loop

.remainder_done:
    # horizontal reduction of ymm0
    vextractf128 $1, %ymm0, %xmm2   # high 128 bits
    vaddpd       %xmm2, %xmm0, %xmm0 # low + high -> two partial sums
    vhaddpd      %xmm0, %xmm0, %xmm0 # horizontal add -> total in both lanes
    vaddsd       %xmm3, %xmm0, %xmm0 # add scalar remainder

    # store result
    vmovsd  %xmm0, (%rcx,%r9,8)     # y[i] = sum

    # next row
    addq    %r8, %r11               # L_row += stride
    incq    %r9                     # i++
    cmpq    %rdi, %r9
    jl      .outer_loop

    ret
.size trmv, .-trmv
