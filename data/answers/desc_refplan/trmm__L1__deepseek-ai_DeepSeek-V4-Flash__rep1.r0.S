.globl trmm

.text

// void trmm(long m, long n, double alpha, const double *A, double *B)
//   rdi = m, rsi = n, rdx = A, rcx = B, xmm0 = alpha
trmm:
    pushq   %rbx
    pushq   %r12

    // r12 = n & -4  (vector count)
    movq    %rsi, %r12
    andq    $-4, %r12

    // broadcast alpha into ymm0
    vbroadcastsd %xmm0, %ymm0

    // r9 = i = 0
    xorl    %r9d, %r9d

.Louter:
    cmpq    %rdi, %r9          // if i >= m, done
    jge     .Ldone

    // r8 = B + i*n*8
    movq    %r9, %rax
    imulq   %rsi, %rax         // rax = i*n
    leaq    (%rcx,%rax,8), %r8 // r8 = &B[i][0]

    // r11 = k = i+1
    leaq    1(%r9), %r11

.Lkloop:
    cmpq    %rdi, %r11         // if k >= m, exit k loop
    jge     .Lscale

    // rax = &A[k][i]  => A + 8*(k*m + i)
    movq    %r11, %rax
    imulq   %rdi, %rax         // rax = k*m
    addq    %r9, %rax          // rax = k*m + i
    leaq    (%rdx,%rax,8), %rax // rax = &A[k][i]

    // r10 = &B[k][0]
    movq    %r11, %r10
    imulq   %rsi, %r10         // r10 = k*n
    leaq    (%rcx,%r10,8), %r10

    // broadcast A[k][i] into ymm2
    vbroadcastsd (%rax), %ymm2

    // vector part: j = 0; rbx = 0
    xorl    %ebx, %ebx

.Lvec:
    cmpq    %r12, %rbx         // j < vector count?
    jge     .Lscalar_tail

    vmovupd (%r10,%rbx,8), %ymm3   // B[k][j..j+3]
    vmovupd (%r8,%rbx,8), %ymm4     // B[i][j..j+3]
    vmulpd  %ymm2, %ymm3, %ymm3     // A[k][i] * B[k][j]
    vaddpd  %ymm3, %ymm4, %ymm4     // B[i][j] += product
    vmovupd %ymm4, (%r8,%rbx,8)

    addq    $4, %rbx
    jmp     .Lvec

.Lscalar_tail:
    cmpq    %rsi, %rbx         // j < n?
    jge     .Lnext_k

    vmovsd  (%r10,%rbx,8), %xmm3
    vmovsd  (%r8,%rbx,8), %xmm4
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r8,%rbx,8)

    incq    %rbx
    jmp     .Lscalar_tail

.Lnext_k:
    incq    %r11
    jmp     .Lkloop

.Lscale:
    // scale row i by alpha
    xorl    %ebx, %ebx

.Lscale_vec:
    cmpq    %r12, %rbx
    jge     .Lscale_scalar

    vmovupd (%r8,%rbx,8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)
    addq    $4, %rbx
    jmp     .Lscale_vec

.Lscale_scalar:
    cmpq    %rsi, %rbx
    jge     .Lnext_row

    vmovsd  (%r8,%rbx,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)
    incq    %rbx
    jmp     .Lscale_scalar

.Lnext_row:
    incq    %r9
    jmp     .Louter

.Ldone:
    vzeroupper
    popq    %r12
    popq    %rbx
    ret
