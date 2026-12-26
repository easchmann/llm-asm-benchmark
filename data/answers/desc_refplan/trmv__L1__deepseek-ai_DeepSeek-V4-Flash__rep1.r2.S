.globl trmv
.text

trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    xorl    %r8d, %r8d          # i = 0

.Lrow_loop:
    cmpq    %rdi, %r8
    jge     .Ldone

    # Prepare vector / scalar limits
    leaq    1(%r8), %r10        # r10 = i+1
    movq    %r10, %r11
    andq    $-4, %r11           # r11 = (i+1) & ~3

    vxorpd  %ymm0, %ymm0, %ymm0

    # Vector part: j = 0 .. r11-1 step 4
    testq   %r11, %r11
    jz      .Lreduce

    xorl    %r9d, %r9d
.Lvector_loop:
    vmovupd (%rsi,%r9,8), %ymm1
    vmulpd  (%rdx,%r9,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r9
    cmpq    %r11, %r9
    jl      .Lvector_loop

.Lreduce:
    # horizontal reduction of ymm0 into xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0   # xmm0 = lane0 + lane1

    # now xmm0 has 2 doubles: [ a+b, c+d ]
    movaps  %xmm0, %xmm1
    shufpd  $1, %xmm0, %xmm1      # xmm1 = [ c+d, a+b ]
    addsd   %xmm1, %xmm0          # low double = total sum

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
    leaq    (%rsi,%rdi,8), %rsi   # L += 8*n
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret
