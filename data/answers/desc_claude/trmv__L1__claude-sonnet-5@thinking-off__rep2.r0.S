// void trmv(long n, const double *L, const double *x, double *y)
// rdi = n, rsi = L, rdx = x, rcx = y
.globl trmv
.type trmv, @function

trmv:
    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %r8, %r8          // r8 = i (row index)

.Lrow_loop:
    // row pointer: rsi + i*n*8
    movq    %r8, %r9
    imulq   %rdi, %r9         // r9 = i*n
    leaq    (%rsi,%r9,8), %r10 // r10 = &L[i*n]  (row base)

    vxorpd  %ymm0, %ymm0, %ymm0  // accumulator vector
    xorq    %r11, %r11         // j = 0

    movq    %r8, %rax
    incq    %rax               // count = i+1 elements to sum
    movq    %rax, %r9
    andq    $-4, %r9           // r9 = count rounded down to multiple of 4

    testq   %r9, %r9
    jz      .Lscalar_tail

.Lvec_loop:
    vmovupd (%r10,%r11,8), %ymm1      // L[i][j..j+3]
    vmovupd (%rdx,%r11,8), %ymm2      // x[j..j+3]
    vfmadd231pd %ymm2, %ymm1, %ymm0
    addq    $4, %r11
    cmpq    %r9, %r11
    jb      .Lvec_loop

    // horizontal sum of ymm0 into scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.Lscalar_tail:
    cmpq    %rax, %r11
    jae     .Lstore_row

.Lscalar_loop:
    vmovsd  (%r10,%r11,8), %xmm1
    vmovsd  (%rdx,%r11,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r11
    cmpq    %rax, %r11
    jb      .Lscalar_loop

.Lstore_row:
    vmovsd  %xmm0, (%rcx,%r8,8)

    incq    %r8
    cmpq    %rdi, %r8
    jb      .Lrow_loop

.Ldone:
    vzeroupper
    ret
