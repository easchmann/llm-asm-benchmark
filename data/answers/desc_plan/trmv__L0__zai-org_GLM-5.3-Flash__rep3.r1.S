# void trmv(long n, const double *L, const double *x, double *y)
#
# y[i] = sum_{j=0..i} L[i*n + j] * x[j]   (lower triangle, row-major)
#
# System V AMD64, GNU assembler, AT&T syntax. AVX (256-bit) only, no AVX-512,
# no external calls. n >= 1, no array overlap, y is write-only.

    .text
    .globl  trmv
    .type   trmv, @function
trmv:
    # %rdi = n, %rsi = L, %rdx = x, %rcx = y

    leaq    0(,%rdi,8), %r9         # %r9 = row stride in bytes = 8*n
    xorl    %r8d, %r8d              # %r8 = i = 0

outer:
    # --- per-row setup ---
    vxorpd  %xmm0, %xmm0, %xmm0     # accumulator = 0 (all 4 lanes)
    leaq    1(%r8), %r11            # count = i+1 elements in this row
    andq    $-4, %r11               # veclen = count & ~3 (multiple of 4)
    xorl    %r10d, %r10d            # j = 0

    # --- vector part: j in [0, veclen), step 4 ---
.Lvec:
    cmpq    %r11, %r10
    jae     .Lreduce
    vmovupd (%rsi,%r10,8), %ymm1    # L[i, j..j+3]  (j+3 <= veclen-1 <= i)
    vmovupd (%rdx,%r10,8), %ymm2    # x[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r10
    jmp     .Lvec

    # --- horizontal reduction: 4 lanes -> low lane of %xmm0 ---
.Lreduce:
    vextractf128 $1, %ymm0, %xmm1   # %xmm1 = [a2, a3]
    vaddpd  %xmm1, %xmm0, %xmm0     # %xmm0 = [a0+a2, a1+a3]
    vhaddpd %xmm0, %xmm0, %xmm0     # low lane = total vector partial sum

    # --- scalar tail: j in [veclen, i] ---
.Ltail:
    cmpq    %r8, %r10               # while (j <= i)
    ja      .Lstore
    vmovsd  (%rsi,%r10,8), %xmm1    # L[i, j]
    vmulsd  (%rdx,%r10,8), %xmm1, %xmm1   # * x[j]
    vaddsd  %xmm1, %xmm0, %xmm0     # accumulate
    incq    %r10
    jmp     .Ltail

    # --- store y[i], advance row pointers ---
.Lstore:
    vmovsd  %xmm0, (%rcx)           # y[i]
    addq    %r9, %rsi               # L row pointer += 8*n
    addq    $8, %rcx                # y pointer += 8
    incq    %r8                     # i++
    cmpq    %rdi, %r8
    jl      outer                   # loop while i < n

    vzeroupper
    xorl    %eax, %eax
    ret
    .size   trmv, .-trmv
