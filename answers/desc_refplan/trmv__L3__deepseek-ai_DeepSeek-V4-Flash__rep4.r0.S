    .text
    .globl  trmv
    .type   trmv, @function

trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    test    %rdi, %rdi          # if n == 0? (n >= 1 per spec, but safe)
    jle     .Ldone

    xorl    %r8d, %r8d          # i = 0 (row index)

.Lrow_loop:
    vxorpd  %ymm0, %ymm0, %ymm0 # accumulator = 0

    leaq    (%r8), %r10         # r10 = i
    incq    %r10                # r10 = i+1
    movq    %r10, %r11
    andq    $-4, %r11           # r11 = (i+1) & ~3  (multiple of 4)

    # ---- vector loop over j = 0..r11-1, step 4 ----
    xorl    %r9d, %r9d          # j = 0
    cmpq    %r11, %r9
    jge     .Lvector_done

    .align 16
.Lvector_loop:
    vmovupd (%rsi,%r9,8), %ymm1   # load L[i][j..j+3]
    vmulpd  (%rdx,%r9,8), %ymm1, %ymm1  # L * x
    vaddpd  %ymm1, %ymm0, %ymm0   # accumulate
    addq    $4, %r9
    cmpq    %r11, %r9
    jl      .Lvector_loop

.Lvector_done:
    # Reduce ymm0 into scalar (horizontal sum of 4 doubles)
    vpermq   $0x4e, %ymm0, %ymm1    # ymm1 = high lane of ymm0
    vaddpd   %ymm1, %ymm0, %ymm0    # low lane = sum of two lanes
    vhaddpd  %ymm0, %ymm0, %ymm0    # horizontal add -> low 64 bits = sum
    vmovq    %xmm0, %rax            # move sum to rax (low 64 bits)

    # ---- scalar remainder: j = r11 .. i (inclusive) ----
    cmpq     %r10, %r11
    jge      .Lscalar_done          # if r11 >= i+1, nothing left

    movq     %r11, %r9
    .align 16
.Lscalar_loop:
    movsd    (%rsi,%r9,8), %xmm1      # L[i][j]
    mulsd    (%rdx,%r9,8), %xmm1      # * x[j]
    addsd    %xmm1, %xmm0             # accumulate (using xmm0 low part)
    incq     %r9
    cmpq     %r10, %r9
    jl       .Lscalar_loop

.Lscalar_done:
    # store result to y[i]
    movsd    %xmm0, (%rcx,%r8,8)

    # advance row pointer by n elements (each 8 bytes)
    leaq     (%rsi,%rdi,8), %rsi
    incq     %r8
    cmpq     %rdi, %r8
    jl       .Lrow_loop

.Ldone:
    vzeroupper
    ret

    .size   trmv, .-trmv
