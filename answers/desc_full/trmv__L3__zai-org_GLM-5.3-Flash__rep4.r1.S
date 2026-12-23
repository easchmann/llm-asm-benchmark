# void trmv(long n, const double *L, const double *x, double *y)
# y[i] = sum_{j<=i} L[i*n+j] * x[j]   (lower triangular, row-major)
#
# GNU assembler, AT&T syntax, System V x86-64 Linux.
# Uses AVX (256-bit), no AVX-512, no calls.
#
# Register usage:
#   %r10 : n
#   %rsi : L base pointer (unchanged)
#   %r8  : x base pointer
#   %r9  : current y output pointer
#   %r11 : row index i
#   %rax : current pointer into row of L
#   %rcx : current pointer into x (advanced in lockstep with %rax)
#   %rdi : remaining bytes of the current row to process
#   %ymm0..%ymm3 : dot-product accumulators (4 x 4 doubles per 128-byte chunk)
#   %ymm4..%ymm7 : temporaries

    .text
    .globl  trmv
    .type   trmv, @function
trmv:
    movq    %rdi, %r10              # r10 = n
    movq    %rdx, %r8               # r8  = x
    movq    %rcx, %r9               # r9  = y
    xorl    %r11d, %r11d            # i = 0

.Lrow_loop:
    # rax = &L[i*n] (row start)
    movq    %r11, %rax
    imulq   %r10, %rax
    leaq    (%rsi,%rax,8), %rax     # L + i*n elements
    movq    %r8, %rcx               # x pointer restarts at x[0]
    leaq    1(%r11), %rdi
    shlq    $3, %rdi                # remaining bytes = 8*(i+1)

    vpxor   %ymm0, %ymm0, %ymm0
    vpxor   %ymm1, %ymm1, %ymm1
    vpxor   %ymm2, %ymm2, %ymm2
    vpxor   %ymm3, %ymm3, %ymm3

    .p2align 4
.Linner128:
    cmpq    $128, %rdi
    jb      .Lchk64
    vmovupd    (%rax),  %ymm4
    vmulpd     (%rcx),  %ymm4, %ymm4
    vaddpd     %ymm4, %ymm0, %ymm0
    vmovupd    32(%rax), %ymm5
    vmulpd     32(%rcx), %ymm5, %ymm5
    vaddpd     %ymm5, %ymm1, %ymm1
    vmovupd    64(%rax), %ymm6
    vmulpd     64(%rcx), %ymm6, %ymm6
    vaddpd     %ymm6, %ymm2, %ymm2
    vmovupd    96(%rax), %ymm7
    vmulpd     96(%rcx), %ymm7, %ymm7
    vaddpd     %ymm7, %ymm3, %ymm3
    addq    $128, %rax
    addq    $128, %rcx
    subq    $128, %rdi
    jmp     .Linner128

.Lchk64:
    cmpq    $64, %rdi
    jb      .Ltail
    vmovupd    (%rax),  %ymm4
    vmulpd     (%rcx),  %ymm4, %ymm4
    vaddpd     %ymm4, %ymm0, %ymm0
    vmovupd    32(%rax), %ymm5
    vmulpd     32(%rcx), %ymm5, %ymm5
    vaddpd     %ymm5, %ymm1, %ymm1
    addq    $64, %rax
    addq    $64, %rcx
    subq    $64, %rdi

.Ltail:
    testq   %rdi, %rdi
    jz      .Lhsum
.Ltail_loop:
    vmovsd  (%rax), %xmm4
    vmulsd  (%rcx), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0     # accumulate into low lane of ymm0
    addq    $8, %rax
    addq    $8, %rcx
    subq    $8, %rdi
    jnz     .Ltail_loop

.Lhsum:
    # reduce ymm0..ymm3
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    vextractf128 $1, %ymm1, %xmm4
    vaddpd  %xmm4, %xmm1, %xmm1
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0     # xmm0 = [u0, u1], total = u0 + u1
    vpermilpd $1, %xmm0, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0     # horizontal add of the two lanes
    vmovsd  %xmm0, (%r9)            # y[i] = result

    addq    $8, %r9
    incq    %r11
    cmpq    %r10, %r11
    jb      .Lrow_loop
    ret

    .size   trmv, .-trmv
