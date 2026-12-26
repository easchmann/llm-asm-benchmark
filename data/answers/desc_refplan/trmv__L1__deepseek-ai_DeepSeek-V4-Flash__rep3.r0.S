.globl trmv
.text

trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y

    xor     %r8d, %r8d             # i = 0
    # We'll use r10 as number of used entries (i+1)
    # r11 as r10 & -4 for vector loop count

    # Since n >= 1, we can go straight to row loop
.row_loop:
    # if i >= n, exit
    cmp     %rdi, %r8
    jge     .done

    # r10 = i+1
    lea     1(%r8), %r10

    # vector count = r10 & -4
    mov     %r10, %r11
    and     $-4, %r11

    # sum = 0
    vxorpd  %ymm0, %ymm0, %ymm0   # ymm0 = 0

    # j = 0
    xor     %r9d, %r9d

    # vector loop
    test    %r11, %r11
    jz      .scalar_loop

.vector_loop:
    # load L[i][j..j+3] and x[j..j+3]
    vmovupd (%rsi,%r9,8), %ymm1    # L row + 8*j
    vmulpd  (%rdx,%r9,8), %ymm1, %ymm1  # * x[j..j+3]
    vaddpd  %ymm1, %ymm0, %ymm0    # accumulate

    add     $4, %r9
    cmp     %r11, %r9
    jl      .vector_loop

    # reduce ymm0 to scalar sum (we'll accumulate in xmm0)
    # horizontal add: sum all 4 lanes
    vhaddpd %ymm0, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    # ymm0[63:0] now contains the dot product of the vector part

    # move to xmm0 for scalar accumulation
    vmovsd  %xmm0, %xmm0, %xmm0   # just to avoid warnings, but fine

.scalar_loop:
    # j from r9 to i inclusive
    cmp     %r8, %r9
    jg      .store

.scalar_iter:
    # sum += L[i][j] * x[j]
    movsd   (%rsi,%r9,8), %xmm1
    mulsd   (%rdx,%r9,8), %xmm1
    addsd   %xmm1, %xmm0

    inc     %r9
    cmp     %r8, %r9
    jle     .scalar_iter

.store:
    # y[i] = sum (xmm0[63:0])
    movsd   %xmm0, (%rcx,%r8,8)

    # advance row pointer: rsi += 8*n
    lea     (%rsi,%rdi,8), %rsi

    # i++
    inc     %r8
    jmp     .row_loop

.done:
    vzeroupper
    ret

.size trmv, .-trmv
