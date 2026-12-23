# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
#
# x1[i] += sum_j A[i*n+j]   * y_1[j]
# x2[i] += sum_j A[j*n+i]   * y_2[j]
#
# GNU assembler, AT&T syntax, x86-64 System V. AVX (256-bit) + SSE2 scalar.

    .text
    .globl  mvt
    .p2align 4
mvt:
    # Callee-saved registers used: rbx, rbp, r13, r15
    pushq   %rbx
    pushq   %rbp
    pushq   %r13
    pushq   %r15

    # Arguments: rdi=n, rsi=x1, rdx=x2, rcx=y_1, r8=y_2, r9=A
    movq    %rdi, %rbx          # rbx = n (needed throughout)
    movq    %r9,  %rbp          # rbp = A base
    movq    %rdx, %r13          # r13 = x2 base (part 2)
    movq    %r8,  %r15          # r15 = y_2 base (part 2)

# ============================================================
# Part 1: x1[i] += sum_j A[i*n+j] * y_1[j]
# Row-wise dot products; A rows are contiguous.
# ============================================================
    movq    %rbx, %r11
    shlq    $3, %r11            # r11 = n*8 = row stride in bytes
    movq    %rbx, %r10          # r10 = outer row counter (n rows)
    movq    %rbx, %r9
    shrq    $2, %r9             # r9 = cv = n >> 2  (vector chunks per row)
    movq    %rbx, %r8
    andq    $3, %r8             # r8 = t  = n & 3   (scalar tail per row)
    movq    %rbp, %rax          # rax = current A row chunk pointer
    movq    %rcx, %rdi          # rdi = running y_1 pointer
                                # rsi = x1 (advances 8 bytes per row)
                                # rcx = y_1 base (kept for row resets)

.Lp1_row:
    vxorpd  %ymm2, %ymm2, %ymm2 # ymm2 = vector accumulator (4 partial sums)
    vxorpd  %xmm3, %xmm3, %xmm3 # xmm3 = scalar tail sum
    movq    %rcx, %rdi          # reset y_1 pointer to y_1 base
    movq    %r9,  %rdx          # inner vector loop counter = cv
    testq   %rdx, %rdx
    je      .Lp1_tail

.Lp1_vec:
    vmovupd (%rax), %ymm0       # A[i][j..j+3]
    vmovupd (%rdi), %ymm1       # y_1[j..j+3]
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2
    addq    $32, %rax
    addq    $32, %rdi
    dec     %rdx
    jne     .Lp1_vec

.Lp1_tail:
    testq   %r8, %r8
    je      .Lp1_fin
    movq    %r8, %rdx
.Lp1_st:
    movsd   (%rax), %xmm0       # A[i][j]
    mulsd   (%rdi), %xmm0       # * y_1[j]
    addsd   %xmm0, %xmm3
    addq    $8, %rax
    addq    $8, %rdi
    dec     %rdx
    jne     .Lp1_st

.Lp1_fin:
    # Horizontal sum of the four lanes of ymm2
    vextractf128 $1, %ymm2, %xmm0
    vaddpd  %xmm0, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2 # lane 0 = total of the vector part
    addsd   %xmm3, %xmm2        # add scalar tail products
    movsd   (%rsi), %xmm4       # x1[i] initial value
    vaddsd  %xmm2, %xmm4, %xmm4
    movsd   %xmm4, (%rsi)       # store x1[i]
    addq    $8, %rsi
    # rax has advanced by exactly r11 bytes this row -> next row base
    dec     %r10
    jne     .Lp1_row

# ============================================================
# Part 2: x2[i] += sum_j A[j*n+i] * y_2[j]
# Loop-interchanged and blocked by 4 columns: for each block of
# columns i..i+3, run j = 0..n-1. A[j][i..i+3] is 32 contiguous
# bytes with stride n*8 between rows; y_2[j] is broadcast.
# Each accumulator lane j-order matches the scalar reference.
# ============================================================
    leaq    (%r15,%r11), %rcx   # rcx = y_2 end pointer (y_2 + n*8)
    movq    %rbx, %r9
    shrq    $2, %r9             # r9 = cv2 = n >> 2 (column blocks)
    xorl    %eax, %eax          # rax = column byte offset (0,32,64,...)
    movq    %r13, %rsi          # rsi = running x2 pointer
    testq   %r9, %r9
    je      .Lp2_tail

.Lp2_blk:
    vmovupd (%rsi), %ymm2       # accumulator = x2[i..i+3] initial values
    leaq    (%rbp,%rax), %r10   # r10 = &A[0][i]
    movq    %r15, %rdx          # rdx = y_2 running pointer

.Lp2_j:
    vbroadcastsd (%rdx), %ymm1  # y_2[j] -> all four lanes (AVX1)
    vmovupd (%r10), %ymm0       # A[j][i..i+3] (32 contiguous bytes)
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2
    addq    $8, %rdx            # next y_2 element
    addq    %r11, %r10          # next A row (column stride n*8)
    cmpq    %rcx, %rdx
    jne     .Lp2_j

    vmovupd %ymm2, (%rsi)       # store x2[i..i+3]
    addq    $32, %rsi
    addq    $32, %rax
    dec     %r9
    jne     .Lp2_blk

.Lp2_tail:
    # Remaining tail columns (n & 3), scalar.
    movq    %rbx, %r9
    andq    $3, %r9
    testq   %r9, %r9
    je      .Lp2_done

.Lp2_col:
    movsd   (%rsi), %xmm2       # accumulator = x2[i]
    leaq    (%rbp,%rax), %r10   # r10 = &A[0][i]
    movq    %r15, %rdx
.Lp2_st:
    movsd   (%r10), %xmm0       # A[j][i]
    mulsd   (%rdx), %xmm0       # * y_2[j]
    addsd   %xmm0, %xmm2        # same order as scalar reference
    addq    $8, %rdx
    addq    %r11, %r10
    cmpq    %rcx, %rdx
    jne     .Lp2_st
    movsd   %xmm2, (%rsi)
    addq    $8, %rsi
    addq    $8, %rax
    dec     %r9
    jne     .Lp2_col

.Lp2_done:
    vzeroupper
    popq    %r15
    popq    %r13
    popq    %rbp
    popq    %rbx
    ret
