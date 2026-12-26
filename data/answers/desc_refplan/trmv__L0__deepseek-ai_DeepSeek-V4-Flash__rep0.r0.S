.globl trmv
.type trmv, @function

trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    testq  %rdi, %rdi
    jle    .Ldone

    xorq   %r8, %r8              # i = 0

.Louter:
    leaq   1(%r8), %r10          # r10 = i + 1
    movq   %r10, %r11
    andq   $-4, %r11             # r11 = (i+1) & ~3, number of vector elements

    vxorpd %ymm0, %ymm0, %ymm0   # sum = 0.0

    # Vector loop: j = 0 .. r11-1 step 4
    xorq   %r9, %r9              # j = 0
    cmpq   %r11, %r9
    jge    .Lreduce

.Lvec:
    vmovupd (%rsi,%r9,8), %ymm1        # L[i][j..j+3]
    vmulpd  (%rdx,%r9,8), %ymm1, %ymm1 # * x[j..j+3]
    vaddpd  %ymm1, %ymm0, %ymm0        # accumulate
    addq    $4, %r9                    # j += 4
    cmpq    %r11, %r9
    jl      .Lvec

.Lreduce:
    # Reduce ymm0 to scalar: extract four doubles and add
    vhaddpd %ymm0, %ymm0, %ymm0   # reduce pairs
    vperm2f128 $1, %ymm0, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0   # sum in low 64 bits
    vmovq   %xmm0, %xmm0          # just to silence, keep in ymm0

    # Scalar loop: j = r11 .. i step 1
    cmpq    %r10, %r9             # j <= i ?
    jge     .Lstore

.Lscalar:
    movsd   (%rsi,%r9,8), %xmm1
    mulsd   (%rdx,%r9,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %r9
    cmpq    %r10, %r9
    jl      .Lscalar

.Lstore:
    movsd   %xmm0, (%rcx,%r8,8)   # y[i] = sum

    # Advance row pointer: L += n*8
    shlq    $3, %rdi              # temp: n*8
    addq    %rdi, %rsi
    shrq    $3, %rdi              # restore n

    incq    %r8                   # i++
    cmpq    %rdi, %r8
    jl      .Louter

    vzeroupper
.Ldone:
    ret
.size trmv, .-trmv
