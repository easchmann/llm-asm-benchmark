# trmm: B = alpha * A * B, where A is m x m unit lower triangular (row-major)
#       and B is m x n (row-major), updated in place.
#
#   B[i][j] <- alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] )
#
# System V ABI arguments:
#   %rdi = m, %rsi = n, %xmm0 = alpha, %rdx = A, %rcx = B
#
# Uses AVX2 (4 doubles per vector). No AVX-512, no FMA.

    .text
    .globl  trmm
    .type   trmm, @function
trmm:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12              # r12 = m
    movq    %rsi, %r13              # r13 = n

    movq    %r12, %r14
    shlq    $3, %r14                # r14 = 8*m  (A row stride, bytes)

    movq    %r13, %r15
    shlq    $3, %r15                # r15 = 8*n  (B row stride, bytes)

    movq    %r13, %rbp
    andq    $-4, %rbp
    shlq    $3, %rbp                # rbp = 32*floor(n/4) (end of vector blocks)

    movq    %rdx, %rdi              # rdi = &A[i][i] diagonal cursor (i=0)
    movq    %rcx, %rsi              # rsi = &B[i][0] row cursor     (i=0)

    vbroadcastsd %xmm0, %ymm15      # ymm15 = alpha in all 4 lanes

    xorq    %rbx, %rbx              # rbx = i = 0

.Louter_loop:
    cmpq    %r12, %rbx              # while (i < m)
    jge     .Ldone

    xorq    %r8, %r8                # r8 = column byte offset j*8

# ---- process full 4-column blocks of row i with AVX2 --------------------
.Lvec_loop:
    cmpq    %rbp, %r8               # while (offset < 32*floor(n/4))
    jge     .Lscalar_loop

    leaq    (%rsi,%r8), %r9         # r9 = &B[i][j]
    vmovupd (%r9), %ymm8            # acc = B[i][j..j+3]

    leaq    (%rdi,%r14), %r10       # r10 = &A[i+1][i]
    leaq    (%r9,%r15), %r11        # r11 = &B[i+1][j]
    movq    %r12, %rax
    subq    %rbx, %rax
    decq    %rax                    # rax = m - i - 1  (number of k terms)
    testq   %rax, %rax
    jz      .Lvec_scale

.Lk_loop_vec:                       # for k = i+1 .. m-1
    vbroadcastsd (%r10), %ymm9      # broadcast A[k][i]
    vmovupd (%r11), %ymm10          # load B[k][j..j+3]
    vmulpd  %ymm10, %ymm9, %ymm10
    vaddpd  %ymm10, %ymm8, %ymm8    # acc += A[k][i] * B[k][j..j+3]
    addq    %r14, %r10              # -> A[k+1][i]
    addq    %r15, %r11              # -> B[k+1][j]
    decq    %rax
    jnz     .Lk_loop_vec

.Lvec_scale:
    vmulpd  %ymm15, %ymm8, %ymm8    # acc *= alpha
    vmovupd %ymm8, (%r9)            # store B[i][j..j+3]
    addq    $32, %r8
    jmp     .Lvec_loop

# ---- remaining 0..3 columns of row i, scalar ----------------------------
.Lscalar_loop:
    cmpq    %r15, %r8               # while (offset < 8*n)
    jge     .Lnext_row

    leaq    (%rsi,%r8), %r9         # r9 = &B[i][j]
    vmovsd  (%r9), %xmm8            # acc = B[i][j]

    leaq    (%rdi,%r14), %r10       # r10 = &A[i+1][i]
    leaq    (%r9,%r15), %r11        # r11 = &B[i+1][j]
    movq    %r12, %rax
    subq    %rbx, %rax
    decq    %rax                    # rax = m - i - 1
    testq   %rax, %rax
    jz      .Lscal_scale

.Lk_loop_scal:                      # for k = i+1 .. m-1
    vmovsd  (%r10), %xmm9           # A[k][i]
    vmovsd  (%r11), %xmm10          # B[k][j]
    vmulsd  %xmm10, %xmm9, %xmm10
    vaddsd  %xmm10, %xmm8, %xmm8    # acc += A[k][i] * B[k][j]
    addq    %r14, %r10
    addq    %r15, %r11
    decq    %rax
    jnz     .Lk_loop_scal

.Lscal_scale:
    vmulsd  %xmm15, %xmm8, %xmm8    # acc *= alpha (low lane of ymm15)
    vmovsd  %xmm8, (%r9)            # store B[i][j]
    addq    $8, %r8
    jmp     .Lscalar_loop

# ---- advance to next row -------------------------------------------------
.Lnext_row:
    incq    %rbx                    # i++
    leaq    8(%rdi,%r14), %rdi      # diag cursor += 8*m + 8  -> A[i+1][i+1]
    addq    %r15, %rsi              # B row cursor += 8*n     -> B[i+1][0]
    jmp     .Louter_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   trmm, .-trmm

    .section .note.GNU-stack,"",@progbits
