    .text
    .globl  trmv
    .type   trmv, @function
# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y
trmv:
    # rax = 8*n = row stride of L in bytes
    movq    %rdi, %rax
    shlq    $3, %rax
    # r8 = row index i
    xorq    %r8, %r8
.Lrow:
    # r10 = i + 1 (number of valid entries in this row)
    leaq    1(%r8), %r10
    # r11 = (i+1) & ~3  (length of vector part, multiple of 4, <= i+1)
    movq    %r10, %r11
    andq    $-4, %r11
    # ymm0 = accumulator
    vxorpd  %ymm0, %ymm0, %ymm0
    # vector part: j = 0 .. r11-1, step 4
    xorq    %r9, %r9
.Lvec:
    cmpq    %r11, %r9
    jae     .Lvec_done
    vmovupd (%rsi,%r9,8), %ymm1
    vmulpd  (%rdx,%r9,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r9
    jmp     .Lvec
.Lvec_done:
    # horizontal reduction of ymm0 (4 partial sums -> low lane of xmm0)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    # scalar tail: j = r11 while j <= i
    # (r9 already equals r11 at this point)
.Lscal:
    cmpq    %r8, %r9
    ja      .Lscal_done
    vmovsd  (%rsi,%r9,8), %xmm1
    vmulsd  (%rdx,%r9,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r9
    jmp     .Lscal
.Lscal_done:
    # y[i] = sum
    vmovsd  %xmm0, (%rcx)
    addq    $8, %rcx
    # advance L to next row, i++
    addq    %rax, %rsi
    incq    %r8
    cmpq    %rdi, %r8
    jb      .Lrow
    vzeroupper
    ret
    .size   trmv, .-trmv
