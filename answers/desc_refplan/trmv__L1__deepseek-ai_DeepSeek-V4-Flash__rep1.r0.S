.globl trmv
.text

trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    xorl    %r8d, %r8d          # i = 0
    leaq    (%rdi,%rdi,8), %rax # 9*n
    subq    %rax, %rsi          # rsi points to row - (8*n) initially
    # we will add back 8*n each iteration (better than recomputing)

.Lrow_loop:
    cmpq    %rdi, %r8
    jge     .Ldone

    # Prepare loop limits
    leaq    1(%r8), %r10        # r10 = i+1
    movq    %r10, %r11
    andq    $-4, %r11           # r11 = (i+1) & ~3

    vxorpd  %ymm0, %ymm0, %ymm0   # sum = 0

    testq   %r11, %r11
    jz      .Lreduce

    # Vector part: j = 0 .. r11-1 step 4
    xorl    %r9d, %r9d
.Lvector_loop:
    vmovupd (%rsi,%r9,8), %ymm1    # L[i][j..j+3]
    vmulpd  (%rdx,%r9,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r9
    cmpq    %r11, %r9
    jl      .Lvector_loop

.Lreduce:
    # horizontal add: sum lanes
    vhaddpd %ymm0, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vperm2f128 $1, %ymm0, %ymm0, %ymm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # scalar tail: j = r11 .. i
    cmpq    %r10, %r11
    jge     .Lstore

.Lscalar_loop:
    movsd   (%rsi,%r11,8), %xmm1
    mulsd   (%rdx,%r11,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %r11
    cmpq    %r10, %r11
    jl      .Lscalar_loop

.Lstore:
    movsd   %xmm0, (%rcx,%r8,8)

    # next row
    incq    %r8
    addq    $8, %rcx            # y pointer increment
    # advance L pointer by 8*n
    leaq    (%rsi,%rdi,8), %rsi
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret
