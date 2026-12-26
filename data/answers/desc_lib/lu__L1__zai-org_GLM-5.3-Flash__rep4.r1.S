# long lu(long n, double *A, long *ipiv)
# LU factorization with partial (row) pivoting, row-major A.
# GNU assembler, AT&T syntax, x86-64 System V. Uses SSE2/AVX/AVX2 (no AVX-512).

    .text
    .p2align 4
    .globl lu
    .type  lu, @function
lu:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    movq    %rdi, %r12            # r12 = n
    movq    %rsi, %r13            # r13 = A
    movq    %rdx, %r14            # r14 = ipiv

    # xmm8 = sign mask for |x| (0x7fffffffffffffff in the low lane)
    vpcmpeqd %xmm8, %xmm8, %xmm8
    vpsrlq  $1, %xmm8, %xmm8
    # xmm2 = +0.0 (pivot != 0 test)
    vpxor   %xmm2, %xmm2, %xmm2

    xorl    %ebx, %ebx            # rbx = info = 0
    xorl    %r15d, %r15d          # r15 = k = 0

.Louter:
    # r9 = &A[k][0]
    movq    %r15, %rax
    imulq   %r12, %rax            # k*n
    shlq    $3, %rax              # *8 bytes
    leaq    (%r13,%rax), %r9

    # max = |A[k][k]|, p = k
    vmovsd  (%r9,%r15,8), %xmm0   # A[k][k]
    vandpd  %xmm8, %xmm0, %xmm0   # |A[k][k]|
    movq    %r15, %r10            # p = k
    leaq    1(%r15), %r11         # i = k+1
    leaq    (%r9,%r12,8), %rsi    # rsi = &A[k+1][0]
.Lpiv:
    cmpq    %r12, %r11
    jge     .LpivDone
    vmovsd  (%rsi,%r15,8), %xmm1  # A[i][k]
    vandpd  %xmm8, %xmm1, %xmm1   # |A[i][k]|
    vcomisd %xmm0, %xmm1          # compare candidate vs current max
    jbe     .LpivSkip             # candidate <= max (ties keep smaller index)
    vmovapd %xmm1, %xmm0          # new max
    movq    %r11, %r10            # p = i
.LpivSkip:
    incq    %r11
    leaq    (%rsi,%r12,8), %rsi   # rsi += n doubles (next row)
    jmp     .Lpiv
.LpivDone:
    movq    %r10, (%r14,%r15,8)   # ipiv[k] = p

    # r8 = &A[p][0]
    movq    %r10, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %r8

    vmovsd  (%r8,%r15,8), %xmm1   # A[p][k]
    vcomisd %xmm2, %xmm1          # A[p][k] vs 0.0
    jne     .Lnonzero             # nonzero -> swap + divide

    # A[p][k] == 0: if info == 0 -> info = k + 1 (no swap)
    testq   %rbx, %rbx
    jne     .Lelim
    leaq    1(%r15), %rax
    movq    %rax, %rbx            # info = k + 1
    jmp     .Lelim

.Lnonzero:
    # ---------------- swap rows k (r9) and p (r8), all n columns ----------
    xorl    %eax, %eax
.Lswap:
    vmovsd  (%r9,%rax,8), %xmm0
    vmovsd  (%r8,%rax,8), %xmm1
    vmovsd  %xmm1, (%r9,%rax,8)
    vmovsd  %xmm0, (%r8,%rax,8)
    incq    %rax
    cmpq    %r12, %rax
    jl      .Lswap

    # ---------------- divide column: A[i][k] /= A[k][k] -------------------
    vmovsd  (%r9,%r15,8), %xmm3   # pivot = A[k][k]
    leaq    (%r9,%r12,8), %rsi    # rsi = &A[k+1][0]
    leaq    1(%r15), %r11         # i = k+1
.Ldiv:
    cmpq    %r12, %r11
    jge     .Lelim
    vmovsd  (%rsi,%r15,8), %xmm0  # A[i][k]
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r15,8)
    incq    %r11
    leaq    (%rsi,%r12,8), %rsi   # next row
    jmp     .Ldiv

    # ---------------- elimination: A[i][j] -= A[i][k]*A[k][j] -------------
.Lelim:
    movq    %r12, %rcx
    subq    %r15, %rcx
    subq    $1, %rcx              # rcx = m = n - k - 1
    jle     .Lnext                # nothing below the diagonal row k
    movq    %rcx, %r8             # r8 = m (outer loop: rows i = k+1 .. n-1)

    leaq    8(%r9,%r15,8), %rdi   # rdi = &A[k][k+1]
    leaq    (%r9,%r12,8), %rsi    # rsi = &A[k+1][0]
.LelimI:
    vbroadcastsd (%rsi,%r15,8), %ymm4   # ymm4 = A[i][k] (the factor)
    leaq    8(%rsi,%r15,8), %r11  # r11 = &A[i][k+1]
    movq    %r8, %rcx             # rcx = m elements to process
    movq    %rdi, %r10            # r10 = &A[k][k+1] (row k running pointer)
.LelimV:
    cmpq    $4, %rcx
    jb      .LelimT
    vmovupd (%r10), %ymm0         # A[k][j..j+3]
    vmulpd  %ymm4, %ymm0, %ymm0   # factor * A[k][j..j+3]
    vmovupd (%r11), %ymm1         # A[i][j..j+3]
    vsubpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r11)
    addq    $32, %r10
    addq    $32, %r11
    subq    $4, %rcx
    jmp     .LelimV
.LelimT:
    testq   %rcx, %rcx
    je      .LelimN
    vmovsd  (%r10), %xmm0         # A[k][j]
    vmulsd  %xmm4, %xmm0, %xmm0   # factor * A[k][j]
    vmovsd  (%r11), %xmm1         # A[i][j]
    vsubsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r11)
    addq    $8, %r10
    addq    $8, %r11
    decq    %rcx
    jmp     .LelimT
.LelimN:
    leaq    (%rsi,%r12,8), %rsi   # next row i
    decq    %r8
    jne     .LelimI

.Lnext:
    vzeroupper                    # clear dirty upper YMM halves
    incq    %r15                  # k++
    cmpq    %r12, %r15
    jl      .Louter

    movq    %rbx, %rax            # return info
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
.Lsize_lu:
    .size lu, .Lsize_lu - lu
