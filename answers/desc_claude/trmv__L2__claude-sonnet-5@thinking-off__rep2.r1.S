# void trmv(long n, const double *L, const double *x, double *y)
# y = L * x, L lower triangular (n x n, row-major), only j <= i used.
#
# RDI = n, RSI = L, RDX = x, RCX = y

    .globl trmv
    .type trmv, @function
trmv:
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %r12

    xorq    %r8, %r8            # r8 = i, current row index

.Lrow_loop:
    cmpq    %rdi, %r8
    jge     .Lend

    vxorpd  %ymm0, %ymm0, %ymm0  # accumulator for sum (vector)
    xorq    %r9, %r9            # j = 0

    # row base pointer: L + i*n
    movq    %r8, %rax
    imulq   %rdi, %rax
    leaq    (%rsi,%rax,8), %r10  # r10 = &L[i*n]

    movq    %r8, %r11
    incq    %r11                # r11 = i+1 (number of elements to process: j in [0, i])

    movq    %r11, %rax
    andq    $-4, %rax           # rax = rounded down to multiple of 4
    movq    %rax, %r12          # limit for vectorized loop

.Lcol_vec:
    cmpq    %r12, %r9
    jge     .Lcol_vec_done
    vmovupd (%r10,%r9,8), %ymm1
    vmovupd (%rdx,%r9,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %r9
    jmp     .Lcol_vec

.Lcol_vec_done:
    # horizontal sum of ymm0 into scalar xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.Lcol_scalar:
    cmpq    %r11, %r9
    jge     .Lrow_store
    vmovsd  (%r10,%r9,8), %xmm1
    vmovsd  (%rdx,%r9,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r9
    jmp     .Lcol_scalar

.Lrow_store:
    vmovsd  %xmm0, (%rcx,%r8,8)
    incq    %r8
    jmp     .Lrow_loop

.Lend:
    popq    %r12

.Ldone:
    vzeroupper
    ret

    .size trmv, .-trmv
