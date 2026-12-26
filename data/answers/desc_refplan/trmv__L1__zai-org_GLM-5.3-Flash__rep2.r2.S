# void trmv(long n, const double *L, const double *x, double *y)
#
# Computes y[i] = sum_{j=0..i} L[i][j] * x[j] for each row i,
# where L is row-major n x n and only j <= i is used.
#
# System V AMD64, GNU assembler, AT&T syntax.
# Uses AVX (256-bit) plus a scalar tail. No AVX-512, no calls.

    .code64
    .text
    .p2align 4
    .globl  trmv
    .type   trmv, @function

# Register usage (System V):
#   rdi = n, rsi = L, rdx = x, rcy = y  (rcx = y)
#   rax = 8*n (row stride in bytes)
#   r8  = row index i
#   r9  = column index j
#   r10 = i + 1  (number of valid entries in this row)
#   r11 = (i + 1) & -4  (vector-part bound, multiple of 4, <= i+1)
#   ymm0 = accumulator (4 partial sums, one per lane)
#   ymm1/ymm2, xmm0/xmm1/xmm2 = temporaries
# All registers used are caller-saved; nothing is saved.

trmv:
    movq    %rdi, %rax          # rax = n
    shlq    $3, %rax            # rax = 8*n = bytes per row of L
    xorl    %r8d, %r8d          # i = 0

.Lrow_loop:
    vxorpd  %ymm0, %ymm0, %ymm0     # accumulator = 0

    leaq    1(%r8), %r10        # r10 = i + 1 (valid entries in this row)
    movq    %r10, %r11
    andq    $-4, %r11           # r11 = (i+1) & ~3 : vector-part bound

    xorl    %r9d, %r9d          # j = 0

.Lvec_loop:
    cmpq    %r11, %r9           # while (j < (i+1)&~3)
    jge     .Lvec_done
    vmovupd (%rdx,%r9,8), %ymm2          # x[j..j+3]
    vmulpd  (%rsi,%r9,8), %ymm2, %ymm1   # L[i][j..j+3] * x[j..j+3]
    vaddpd  %ymm1, %ymm0, %ymm0          # accumulate per lane
    addq    $4, %r9
    jmp     .Lvec_loop

.Lvec_done:
    # Reduce the four lane sums (P0..P3) in ymm0 to one scalar:
    # xmm1 = {P2, P3}; then xmm1 = {P0+P2, P1+P3};
    # vhaddpd low lane = (P0+P2) + (P1+P3) = total sum.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm0

    # Scalar tail: j from r11 while j <= i (i.e., j < i+1)
.Ltail_loop:
    cmpq    %r10, %r9
    jge     .Lstore
    vmovsd  (%rdx,%r9,8), %xmm2          # x[j]
    vmulsd  (%rsi,%r9,8), %xmm2, %xmm1   # L[i][j] * x[j]
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r9
    jmp     .Ltail_loop

.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)          # y[i] = sum

    addq    %rax, %rsi                   # advance L to the next row
    incq    %r8                          # i++
    cmpq    %rdi, %r8
    jl      .Lrow_loop

    vzeroupper
    ret

    .size   trmv, .-trmv
