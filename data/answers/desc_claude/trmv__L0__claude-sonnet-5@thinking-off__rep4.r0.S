// void trmv(long n, const double *L, const double *x, double *y)
//
// rdi = n, rsi = L, rdx = x, rcx = y
//
// for i in 0..n-1:
//   y[i] = sum_{j=0..i} L[i*n+j] * x[j]

.globl trmv
.type trmv, @function

trmv:
    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %r8, %r8            // i = 0
    movq    %rsi, %r9           // r9 = pointer to start of row i (L + i*n)

.Lrow_loop:
    // row pointer for this i is r9
    vxorpd  %xmm0, %xmm0, %xmm0  // accumulator (scalar low lane)
    vxorpd  %ymm1, %ymm1, %ymm1  // accumulator (vector)

    xorq    %r10, %r10           // j = 0
    leaq    1(%r8), %r11         // count = i+1 elements to sum

    movq    %r11, %rax
    andq    $-4, %rax            // rax = floor(count/4)*4

.Lvec_loop:
    cmpq    %rax, %r10
    jge     .Lvec_done
    vmovupd (%r9,%r10,8), %ymm2        // L[i*n + j .. j+3]
    vmovupd (%rdx,%r10,8), %ymm3       // x[j .. j+3]
    vfmadd231pd %ymm3, %ymm2, %ymm1
    addq    $4, %r10
    jmp     .Lvec_loop

.Lvec_done:
    // horizontal sum of ymm1 into xmm0
    vextractf128 $1, %ymm1, %xmm4
    vaddpd  %xmm4, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lscalar_loop:
    cmpq    %r11, %r10
    jge     .Lrow_done
    vmovsd  (%r9,%r10,8), %xmm5
    vmovsd  (%rdx,%r10,8), %xmm6
    vfmadd231sd %xmm6, %xmm5, %xmm0
    incq    %r10
    jmp     .Lscalar_loop

.Lrow_done:
    vmovsd  %xmm0, (%rcx,%r8,8)

    addq    %rdi, %r9           // advance row pointer by n elements
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Lrow_loop

.Ldone:
    vzeroupper
    ret

.size trmv, .-trmv
