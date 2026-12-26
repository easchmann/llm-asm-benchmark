.text
.globl trmv
.type trmv, @function
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    movq    %rdi, %r8           # r8 = n (loop bound)
    salq    $3, %rdi            # rdi = n * 8 (row stride in bytes)
    movq    %rsi, %r11          # r11 = current row of L
    xorq    %r9, %r9            # r9 = i = 0

.Louter:
    vxorpd  %ymm0, %ymm0, %ymm0 # clear vector accumulator (4 doubles)
    xorq    %r10, %r10          # r10 = j = 0

    # Vector loop limit: i - 3 (process 4 elements per iteration while j <= i-3)
    movq    %r9, %rax
    subq    $3, %rax
    js      .Lscalar_start      # if i < 3, skip vector loop entirely

.Lvector:
    vmovupd (%r11,%r10,8), %ymm1   # load L[i, j..j+3]
    vmovupd (%rdx,%r10,8), %ymm2   # load x[j..j+3]
    vfmadd231pd %ymm1, %ymm2, %ymm0 # ymm0 += ymm1 * ymm2 (fused multiply-add)
    addq    $4, %r10               # j += 4
    cmpq    %rax, %r10
    jle     .Lvector               # continue while j <= i-3

.Lscalar_start:
    # Horizontal reduction of ymm0 (4 doubles) -> xmm0 (low 64 bits)
    vextractf128 $1, %ymm0, %xmm1  # high 128 bits
    vaddpd       %xmm1, %xmm0, %xmm0 # add low + high
    vhaddpd      %xmm0, %xmm0, %xmm0 # horizontal add -> sum in low 64 bits

.Lscalar:
    cmpq    %r9, %r10           # compare j with i
    jg      .Lstore             # if j > i, done
    vmovsd  (%r11,%r10,8), %xmm1
    vmovsd  (%rdx,%r10,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm1 # xmm1 = L[i,j] * x[j]
    vaddsd  %xmm1, %xmm0, %xmm0 # accumulate
    incq    %r10
    jmp     .Lscalar

.Lstore:
    vmovsd  %xmm0, (%rcx,%r9,8) # y[i] = result

    incq    %r9                 # i++
    addq    %rdi, %r11          # advance to next row (L += n*8)
    cmpq    %r8, %r9
    jl      .Louter

    ret
.size trmv, .-trmv
