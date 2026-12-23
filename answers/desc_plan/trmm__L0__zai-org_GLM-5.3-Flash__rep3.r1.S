# void trmm(long m, long n, double alpha, const double *A, double *B)
# System V ABI: m -> rdi, n -> rsi, alpha -> xmm0, A -> rdx, B -> rcx
#
# Computes (bottom-up over rows i so that rows k > i are already final):
#   for i = m-1 .. 0:
#     for each j:
#       acc = B[i][j]; for k = i+1 .. m-1: acc += A[k][i] * B[k][j];
#       B[i][j] = alpha * acc
# Vector lanes hold distinct columns j, so per-column rounding order
# matches the scalar reference exactly (no FMA used).

    .text
    .p2align 4
    .globl trmm
    .type  trmm, @function
trmm:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # --- setup ---
    movq    %rsi, %r11              # r11 = n (kept for tail decomposition)
    leaq    (%rdi,%rdi,8), %rbx     # rbx = 8*m  (A row stride in bytes)
    shlq    $3, %rsi                # rsi = 8*n  (B row stride in bytes)
    movq    %rsi, %rax
    imulq   %rdi, %rax              # rax = 8*n*m
    leaq    (%rcx,%rax), %r14
    subq    %rsi, %r14              # r14 = B + 8*n*(m-1): row i = m-1 of B

    # r12 = A + 8*((i+1)*m + i) with i = m-1:
    #   = A + 8*m*m + 8*m - 8
    # (first k element of the pass is A[(i+1)][i]; for i = m-1 the k loop
    #  has zero trips so this initial pointer is never dereferenced)
    leaq    1(%rdi), %rax
    imulq   %rbx, %rax              # rax = 8*m*(m+1)
    leaq    (%rdx,%rax), %r12
    subq    $8, %r12

    xorl    %r9d, %r9d              # r9 = cumulative k count (0 for i = m-1)
    vbroadcastsd %xmm0, %ymm15      # alpha in all 4 lanes (AVX2)
    vunpcklpd %xmm0, %xmm0, %xmm4   # alpha in both xmm lanes (2-wide tail)

    # --- outer loop: rows i = m-1 down to 0 ---
.Louter:
    movq    %r11, %r8
    shrq    $2, %r8                 # number of full 4-column blocks
    xorl    %r10d, %r10d            # r10 = byte offset j within the row

    # --- ymm phase: 4 columns at a time ---
.Lyloop:
    testq   %r8, %r8
    jz      .Lpair
    vmovupd (%r14,%r10), %ymm0      # acc = B[i][j..j+3]
    movq    %r12, %r13              # A element pointer, element A[i+1][i]
    leaq    (%r14,%rsi), %r15       # B row k = i+1 pointer
    movq    %r9, %rax               # k loop counter
    testq   %rax, %rax
    jz      .Lymul
.Lyk:
    vbroadcastsd (%r13), %ymm2      # A[k][i] -> all lanes
    vmovupd (%r15,%r10), %ymm3      # B[k][j..j+3]
    vmulpd  %ymm3, %ymm2, %ymm2     # A[k][i]*B[k][j..j+3]
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    %rbx, %r13              # next A row (+8*m)
    addq    %rsi, %r15              # next B row (+8*n)
    decq    %rax
    jnz     .Lyk
.Lymul:
    vmulpd  %ymm15, %ymm0, %ymm0    # * alpha after the full sum
    vmovupd %ymm0, (%r14,%r10)      # store B[i][j..j+3]
    addq    $32, %r10
    decq    %r8
    jnz     .Lyloop

    # --- pair tail: at most one 2-column block (iff n mod 4 >= 2) ---
.Lpair:
    testq   $2, %r11
    jz      .Lscal
    vmovupd (%r14,%r10), %xmm3      # acc = B[i][j..j+1]
    movq    %r12, %r13
    leaq    (%r14,%rsi), %r15
    movq    %r9, %rax
    testq   %rax, %rax
    jz      .Lpmul
.Lpk:
    vmovsd  (%r13), %xmm2
    vunpcklpd %xmm2, %xmm2, %xmm2   # A[k][i] -> both lanes
    vmovupd (%r15,%r10), %xmm5      # B[k][j..j+1]
    vmulpd  %xmm5, %xmm2, %xmm2
    vaddpd  %xmm2, %xmm3, %xmm3
    addq    %rbx, %r13
    addq    %rsi, %r15
    decq    %rax
    jnz     .Lpk
.Lpmul:
    vmulpd  %xmm4, %xmm3, %xmm3
    vmovupd %xmm3, (%r14,%r10)
    addq    $16, %r10

    # --- scalar tail: at most one element (iff n is odd) ---
.Lscal:
    testq   $1, %r11
    jz      .Louterupd
    vmovsd  (%r14,%r10), %xmm3      # acc = B[i][j]
    movq    %r12, %r13
    leaq    (%r14,%rsi), %r15
    movq    %r9, %rax
    testq   %rax, %rax
    jz      .Lsmul
.Lsk:
    vmovsd  (%r13), %xmm2           # A[k][i]
    vmovsd  (%r15,%r10), %xmm5      # B[k][j]
    vmulsd  %xmm5, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3
    addq    %rbx, %r13
    addq    %rsi, %r15
    decq    %rax
    jnz     .Lsk
.Lsmul:
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r14,%r10)

    # --- outer-loop bookkeeping ---
.Louterupd:
    subq    %rbx, %r12              # A pointer moves one column left
    subq    $8, %r12                #   ... and one A row up (-(8*m+8))
    subq    %rsi, %r14              # B row moves one row up
    incq    %r9                     # one more k term next iteration
    decq    %rdi
    jnz     .Louter

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size trmm, .-trmm
