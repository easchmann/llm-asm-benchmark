# void trmm(long m, long n, double alpha, const double *A, double *B)
# A: m x m unit lower triangular (only entries below diagonal used)
# B: m x n, overwritten with alpha * (B[i][j] + sum_{k>i} A[k][i]*B[k][j])
# GNU/AT&T, System V, AVX/AVX2 (no FMA, no AVX-512)

    .text
    .globl trmm
    .type  trmm, @function
trmm:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    # rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    mov    %rcx, %rbx              # rbx = B (base of current row i)
    mov    %rdx, %rbp              # rbp = A + 8*i (column header for col i)
    mov    %rdi, %r13
    shl    $3, %r13                # r13 = m8 = 8*m (row stride of A)
    mov    %rsi, %r14
    shl    $3, %r14                # r14 = n8 = 8*n (row stride of B)
    mov    %r14, %r11
    and    $24, %r11               # r11 = remBytes = n8 & 24 (tail size info)
    mov    %r14, %rdx
    and    $-32, %rdx              # rdx = fullBytes = 8*(n & ~3)
    lea    (%rbp,%r13), %r15       # r15 = A + m8 (k-walk start for i = 0)
    mov    %rdi, %r12
    sub    $1, %r12                # r12 = kcount = m - 1 - i (starts m-1)
    vbroadcastsd %xmm0, %ymm15    # ymm15 = {alpha x4}
                                    # rdi = m (outer row counter)

.Louter:
    xor    %eax, %eax              # rax = byte offset within B row

    # ---- vector loop: 4 doubles per block ----
.Lvec:
    cmp    %rdx, %rax
    jae    .LvecEnd
    vxorpd %ymm0, %ymm0, %ymm0
    mov    %r12, %rcx
    test   %rcx, %rcx
    je     .Lvecep
    mov    %r15, %r10              # r10 -> A[k][i]
    lea    (%rbx,%r14), %r9        # r9 -> B[i+1] (row i+1)
.LvecK:
    vbroadcastsd (%r10), %ymm2    # ymm2 = A[k][i] broadcast (AVX2 mem->ymm)
    vmovupd (%r9,%rax), %ymm3     # ymm3 = B[k][j..j+3]
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0
    add    %r13, %r10
    add    %r14, %r9
    dec    %rcx
    jnz    .LvecK
.Lvecep:
    vmovupd (%rbx,%rax), %ymm4    # B[i][j..j+3]
    vaddpd %ymm4, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0   # * alpha
    vmovupd %ymm0, (%rbx,%rax)    # store back
    add    $32, %rax
    jmp    .Lvec
.LvecEnd:

    # ---- 2-double tail (rem in {2,3}) ----
    test   $16, %r11
    je     .Lskip2
    mov    %rdx, %rax              # offset = fullBytes
    vxorpd %xmm0, %xmm0, %xmm0
    mov    %r12, %rcx
    test   %rcx, %rcx
    je     .L2ep
    mov    %r15, %r10
    lea    (%rbx,%r14), %r9
.L2K:
    vmovddup (%r10), %xmm2        # xmm2 = {A[k][i], A[k][i]} (AVX, m64 duplicate)
    vmovupd (%r9,%rax), %xmm3
    vmulpd %xmm2, %xmm3, %xmm3
    vaddpd %xmm3, %xmm0, %xmm0
    add    %r13, %r10
    add    %r14, %r9
    dec    %rcx
    jnz    .L2K
.L2ep:
    vmovupd (%rbx,%rax), %xmm4
    vaddpd %xmm4, %xmm0, %xmm0
    vmulpd %xmm15, %xmm0, %xmm0   # low 128 bits of ymm15 = {alpha, alpha}
    vmovupd %xmm0, (%rbx,%rax)
.Lskip2:

    # ---- scalar tail (rem in {1,3}) ----
    test   $8, %r11
    je     .Lskip1
    mov    %r14, %rax
    sub    $8, %rax                # offset = n8 - 8 (element n-1)
    vxorpd %xmm0, %xmm0, %xmm0
    mov    %r12, %rcx
    test   %rcx, %rcx
    je     .L1ep
    mov    %r15, %r10
    lea    (%rbx,%r14), %r9
.L1K:
    vmovsd (%r9,%rax), %xmm1
    vmulsd (%r10), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    add    %r13, %r10
    add    %r14, %r9
    dec    %rcx
    jnz    .L1K
.L1ep:
    vaddsd (%rbx,%rax), %xmm0, %xmm0
    vmulsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, (%rbx,%rax)
.Lskip1:

    # ---- advance per-row state ----
    add    %r14, %rbx              # rbx += n8 (next B row)
    add    $8, %rbp                # rbp += 8 (next A column)
    lea    8(%r15,%r13), %r15      # r15 += m8 + 8
    dec    %r12                    # kcount--
    dec    %rdi
    jnz    .Louter

    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret

    .size trmm, .-trmm
