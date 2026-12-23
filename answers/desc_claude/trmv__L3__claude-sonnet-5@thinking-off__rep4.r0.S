// void trmv(long n, const double *L, const double *x, double *y)
// y[i] = sum_{j=0}^{i} L[i*n+j] * x[j]
//
// rdi = n, rsi = L, rdx = x, rcx = y

.globl trmv
.type trmv, @function

trmv:
    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %r8, %r8          // r8 = i, current row index

.Lrow_loop:
    cmpq    %rdi, %r8
    jge     .Ldone

    // row pointer: L + i*n  (in r9)
    movq    %r8, %r9
    imulq   %rdi, %r9
    leaq    (%rsi,%r9,8), %r9   // r9 = &L[i*n]

    vxorpd  %ymm0, %ymm0, %ymm0  // accumulator vector
    xorq    %r10, %r10          // j = 0

    // number of elements to sum: i+1
    leaq    1(%r8), %r11        // r11 = i+1

    movq    %r11, %rax
    andq    $-4, %rax           // rax = floor((i+1)/4)*4  -> vector limit

.Lvec_loop:
    cmpq    %rax, %r10
    jge     .Lvec_done

    vmovupd (%r9,%r10,8), %ymm1      // L[i*n + j .. j+3]
    vmovupd (%rdx,%r10,8), %ymm2     // x[j .. j+3]
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    addq    $4, %r10
    jmp     .Lvec_loop

.Lvec_done:
    // horizontal sum of ymm0 into scalar xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    // xmm0 low double = partial sum

.Lscalar_loop:
    cmpq    %r11, %r10
    jge     .Lstore

    vmovsd  (%r9,%r10,8), %xmm1
    vmovsd  (%rdx,%r10,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %r10
    jmp     .Lscalar_loop

.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)

    incq    %r8
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret

.size trmv, .-trmv
