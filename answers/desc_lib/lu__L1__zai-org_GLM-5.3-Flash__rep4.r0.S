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
    push    %r15

    movq    %rsi, %rbx            # rbx = A
    movq    %rdi, %r12            # r12 = n
    xorl    %r15d, %r15d          # r15 = info = 0

    # xmm8 = 0x7FFF...F in each qword lane: absolute-value mask for doubles
    vpcmpeqd %xmm8, %xmm8, %xmm8
    vpsrlq  $1, %xmm8, %xmm8
    # xmm2 = +0.0 (used for the pivot != 0 test)
    vpxor   %xmm2, %xmm2, %xmm2

    xorl    %r13d, %r13d          # r13 = k = 0
.Louter:
    # ---------------- pivot search: argmax_{i>=k} |A[i][k]| ----------------
    movq    %r13, %rax
    imulq   %r12, %rax            # k*n
    shlq    $3, %rax              # k*n*8 (byte offset of row k)
    leaq    (%rbx,%rax), %r9      # r9 = &A[k][0]
    movsd   (%r9,%r13,8), %xmm0   # A[k][k]
    vandpd  %xmm8, %xmm0, %xmm0   # max = |A[k][k]|
    movq    %r13, %r10            # p = k
    leaq    1(%r13), %r11         # i = k+1
    leaq    (%r9,%r12,8), %rsi    # rsi = &A[k+1][0]
.Lpiv:
    cmpq    %r12, %r11
    jge     .LpivDone
    movsd   (%rsi,%r13,8), %xmm1  # A[i][k]
    vandpd  %xmm8, %xmm1, %xmm1   # |A[i][k]|
    comisd  %xmm0, %xmm1          # compare with current max
    jbe     .LpivSkip             # not strictly greater -> keep earlier max
    movapd  %xmm1, %xmm0
    movq    %r11, %r10            # p = i
.LpivSkip:
    incq    %r11
    leaq    (%rsi,%r12,8), %rsi   # advance to next row (+= n*8 bytes)
    jmp     .Lpiv
.LpivDone:
    movq    %r10, (%rdx,%r13,8)   # ipiv[k] = p

    # ---------------- test A[p][k] != 0 ----------------
    movq    %r10, %rax
    imulq   %r12, %rax            # p*n
    addq    %r13, %rax            # p*n + k
    shlq    $3, %rax
    movsd   (%rbx,%rax), %xmm1
    comisd  %xmm2, %xmm1          # compare with 0.0
    jne     .Lnonzero

    # A[p][k] == 0: if info == 0 -> info = k+1
    testq   %r15, %r15
    jne     .LelimSetup
    leaq    1(%r13), %r15
    jmp     .LelimSetup

.Lnonzero:
    # ---------------- swap rows k and p (all n columns) ----------------
    movq    %r13, %rax
    imulq   %r12, %rax
    shlq    $3, %rax
    leaq    (%rbx,%rax), %rsi     # rsi = &A[k][0]
    movq    %r10, %rax
    imulq   %r12, %rax
    shlq    $3, %rax
    leaq    (%rbx,%rax), %rdi     # rdi = &A[p][0]
    xorl    %eax, %eax            # j = 0
.Lswap:
    movsd   (%rsi,%rax,8), %xmm1
    movsd   (%rdi,%rax,8), %xmm3
    movsd   %xmm3, (%rsi,%rax,8)
    movsd   %xmm1, (%rdi,%rax,8)
    incq    %rax
    cmpq    %r12, %rax
    jl      .Lswap

    # ---------------- divide column: A[i][k] /= A[k][k] ----------------
    movq    %r13, %rax
    imulq   %r12, %rax
    addq    %r13, %rax            # k*n + k
    shlq    $3, %rax
    movsd   (%rbx,%rax), %xmm3    # xmm3 = pivot A[k][k]
    movq    %r13, %rax
    imulq   %r12, %rax
    shlq    $3, %rax
    leaq    (%rax,%r12,8), %rax   # (k+1)*n*8
    leaq    (%rbx,%rax), %rsi     # rsi = &A[k+1][0]
    leaq    1(%r13), %r11         # i = k+1
.Ldiv:
    cmpq    %r12, %r11
    jge     .LelimSetup
    movsd   (%rsi,%r13,8), %xmm1  # A[i][k]
    divsd   %xmm3, %xmm1
    movsd   %xmm1, (%rsi,%r13,8)
    incq    %r11
    leaq    (%rsi,%r12,8), %rsi
    jmp     .Ldiv

    # ---------------- elimination: A[i][j] -= A[i][k]*A[k][j] ----------------
.LelimSetup:
    movq    %r12, %rcx
    subq    %r13, %rcx
    subq    $1, %rcx              # rcx = m = n - k - 1
    jle     .LnextK               # no trailing submatrix
    movq    %rcx, %r8             # r8 = m (outer i loop counter)

    movq    %r13, %rax
    imulq   %r12, %rax
    addq    %r13, %rax            # k*n + k
    shlq    $3, %rax
    leaq    8(%rbx,%rax), %r9     # r9 = &A[k][k+1] (row k, from column k+1)

    movq    %r13, %rax
    imulq   %r12, %rax
    shlq    $3, %rax
    leaq    (%rax,%r12,8), %rax   # (k+1)*n*8
    leaq    (%rbx,%rax), %rsi     # rsi = &A[k+1][0]
.LelimI:
    vbroadcastsd (%rsi,%r13,8), %ymm4   # xmm4/ymm4 = A[i][k] (the factor)
    movq    %r9, %r10             # r10 = running row-k pointer
    leaq    (%rsi,%r13,8), %r11   # &A[i][k]
    addq    $8, %r11              # r11 = &A[i][k+1]
    movq    %r8, %rcx             # rcx = m elements to process
.LelimVec:
    cmpq    $4, %rcx
    jl      .LelimTail
    vmovupd (%r10), %ymm0
    vmulpd  %ymm4, %ymm0, %ymm0   # factor * A[k][j..j+3]
    vmovupd (%r11), %ymm1
    vsubpd  %ymm0, %ymm1, %ymm1   # A[i][j..j+3] - ...
    vmovupd %ymm1, (%r11)
    addq    $32, %r10
    addq    $32, %r11
    subq    $4, %rcx
    jmp     .LelimVec
.LelimTail:
    testq   %rcx, %rcx
    je      .LelimNext
    vmovsd  (%r10), %xmm0
    vmulsd  %xmm4, %xmm0, %xmm0
    vmovsd  (%r11), %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r11)
    addq    $8, %r10
    addq    $8, %r11
    decq    %rcx
    jmp     .LelimTail
.LelimNext:
    leaq    (%rsi,%r12,8), %rsi   # next row i
    decq    %r8
    jne     .LelimI

.LnextK:
    vzeroupper                    # clear dirty upper YMM halves (AVX/SSE handshake)
    incq    %r13                  # k++
    cmpq    %r12, %r13
    jl      .Louter

    movq    %r15, %rax            # return info
    pop     %r15
    pop     %r12
    pop     %r13
    pop     %rbx
    ret
.Lsize_lu:
    .size lu, .Lsize_lu - lu
