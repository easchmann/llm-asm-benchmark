# void trmv(long n, const double *L, const double *x, double *y)
# y = L x, L lower-triangular n x n row-major (only j <= i used).
# GNU assembler, AT&T syntax, System V AMD64.
# Uses AVX (256-bit FP), no FMA, no AVX-512.

    .text
    .globl trmv
    .type  trmv, @function
trmv:
    # %rdi = n, %rsi = L (current row base), %rdx = x, %rcx = y
    xorl    %r9d, %r9d              # i = 0 (row index, also lower bound of j)

.Lrow_loop:
    leaq    1(%r9), %r8             # cnt = i + 1  (elements in row i: j = 0..i)
    vpxor   %xmm0, %xmm0, %xmm0     # zero accumulator (all lanes, ymm0)
    movq    %r8, %r10
    andq    $-4, %r10               # full4 = cnt & ~3  (multiple of 4)
    xorl    %r11d, %r11d            # j = 0

.Lquad_loop:                        # process 4 elements at a time (AVX)
    cmpq    %r10, %r11
    jae     .Lquads_done
    vmovupd (%rsi,%r11,8), %ymm1    # L[i][j..j+3]
    vmovupd (%rdx,%r11,8), %ymm2    # x[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0     # acc += Lx
    addq    $4, %r11
    jmp     .Lquad_loop

.Lquads_done:
    vpxor   %xmm3, %xmm3, %xmm3     # rem accumulator for the 0..3 leftover items
    movq    %r8, %rax
    subq    %r10, %rax              # rem = cnt - full4

    cmpl    $2, %eax
    jb      .Lscalar                # rem >= 2: one 2-wide SSE pass
    vmovupd (%rsi,%r10,8), %xmm1
    vmovupd (%rdx,%r10,8), %xmm2
    vmulpd  %xmm2, %xmm1, %xmm1
    vaddpd  %xmm1, %xmm3, %xmm3
    addq    $2, %r10
    subq    $2, %rax

.Lscalar:                           # possibly one leftover scalar element
    testq   %rax, %rax
    jz      .Lstore
    vmovsd  (%rsi,%r10,8), %xmm1
    vmovsd  (%rdx,%r10,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3

.Lstore:                            # horizontal sum of 4-wide accumulator
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     # pairs: a0+a2, a1+a3
    vaddpd  %xmm3, %xmm0, %xmm0     # fold in remainder partial sums
    vhaddpd %xmm0, %xmm0, %xmm0     # both lanes = total dot product
    vmovsd  %xmm0, (%rcx)           # y[i] = total

    addq    $8, %rcx                # advance y
    leaq    (%rsi,%rdi,8), %rsi     # advance L to next row (row i+1 starts at +n)
    incq    %r9
    cmpq    %rdi, %r9
    jb      .Lrow_loop

    vzeroupper
    ret
    .size trmv, .-trmv
