    .text
    .globl trmv
    .type trmv, @function

trmv:
    # System V calling convention:
    #   rdi = n, rsi = L, rdx = x, rcx = y
    # We will use r8 = row index i, r9 = column index j, r10 = row length used,
    # r11 = vector iteration count.

    xorl    %r8d, %r8d          # i = 0
    xorl    %r9d, %r9d          # j = 0 (for later use)

.Lrow_loop:
    cmpq    %r8, %rdi           # while (i < n)
    jge     .Lend

    # r10 = i + 1 (number of used entries in this row)
    leaq    1(%r8), %r10

    # r11 = r10 & -4  (vector count, multiple of 4 ≤ used)
    movq    %r10, %r11
    andq    $-4, %r11

    vxorpd  %ymm0, %ymm0, %ymm0   # clear accumulator

    # Vector loop: for j=0; j<r11; j+=4
    xorl    %r9d, %r9d
    testq   %r11, %r11
    jz      .Lscalar_start

.Lvector_loop:
    vmovupd (%rsi,%r9,8), %ymm1          # load 4 L[i][j..j+3]
    vmulpd  (%rdx,%r9,8), %ymm1, %ymm1   # multiply by x[j..j+3]
    vaddpd  %ymm1, %ymm0, %ymm0          # add to accumulator

    addq    $4, %r9
    cmpq    %r11, %r9
    jl      .Lvector_loop

    # Reduce ymm0 to scalar sum
    vhaddpd %ymm0, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0

    # Extract low 64-bit
    vmovq   %xmm0, %rax
.Lscalar_start:
    # scalar loop: j = r11; while j <= i  (j < r10)
    movq    %r11, %r9
    cmpq    %r10, %r9
    jge     .Lstore

.Lscalar_loop:
    movsd   (%rsi,%r9,8), %xmm1
    mulsd   (%rdx,%r9,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %r9
    cmpq    %r10, %r9
    jl      .Lscalar_loop

.Lstore:
    movsd   %xmm0, (%rcx,%r8,8)    # y[i] = sum

    # Advance row pointer: rsi += 8*n
    leaq    (%rsi,%rdi,8), %rsi

    incq    %r8
    jmp     .Lrow_loop

.Lend:
    vzeroupper
    ret
    .size trmv, .-trmv
