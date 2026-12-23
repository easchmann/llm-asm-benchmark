# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#
# Computes:
#   for i: for j: x1[i] += A[i*n + j] * y_1[j];
#   for i: for j: x2[i] += A[j*n + i] * y_2[j];
#
# Loop 1 is a vectorized (4-wide) dot product per row of A; the 4 partial
# sums are reduced to one scalar before the (up to 3 element) scalar tail
# is added, so the summation is reassociated (accepted per plan).
#
# Loop 2 is restructured by exchanging the loop nests:
#   for j: for i: x2[i] += A[j*n + i] * y_2[j];
# Per element x2[i] the terms are still added in j = 0..n-1 order, so the
# rounding sequence is unchanged, while both A (row j) and x2 become
# consecutive streams (32 bytes per vector step, 4 doubles).
#
# GNU assembler (AT&T syntax), System V AMD64, Linux.
# Only SSE2/AVX/AVX2 instructions are used (no FMA, no AVX-512).

    .text
    .globl  mvt
    .type   mvt, @function
mvt:
    # %rdi = n, %rsi = x1, %rdx = x2, %rcx = y_1, %r8 = y_2, %r9 = A
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r15          # %r15 = n
    mov     %rsi, %rbp          # %rbp = x1 (write pointer, bumped per i)
    mov     %rdx, %rbx          # %rbx = x2
    mov     %rcx, %r12          # %r12 = y_1
    mov     %r8,  %r13          # %r13 = y_2
    mov     %r9,  %r14          # %r14 = A

    # ------------------------------------------------------------------
    # Loop 1: x1[i] += sum_j A[i*n+j] * y_1[j]   (vectorized dot product)
    # ------------------------------------------------------------------
    xor     %edi, %edi          # %rdi = i = 0
.Lrow:
    # %rax = byte offset of row i of A = i * n * 8
    mov     %rdi, %rax
    imul    %r15, %rax
    shl     $3, %rax
    lea     (%r14,%rax), %r11   # %r11 = A + i*n (row pointer)
    mov     %r12, %r8           # %r8  = y_1 pointer (reset each row)

    vxorpd  %ymm0, %ymm0, %ymm0     # acc = 0 (4 double partial sums)

    mov     %r15, %rcx
    shr     $2, %rcx            # number of 4-element groups
    jz      .L1red              # n < 4: no vector part (zero-trip guard)
.L1vec:
    vmovupd (%r11), %ymm1        # A[i*n + 4k .. 4k+3]
    vmovupd (%r8),  %ymm2        # y_1[4k .. 4k+3]
    vmulpd  %ymm2, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    add     $32, %r11
    add     $32, %r8
    dec     %rcx
    jnz     .L1vec

.L1red:
    # reduce %ymm0 (4 doubles) to a scalar partial sum in %xmm1
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm1  # [s0+s2, s1+s3]
    vpermilpd $1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1  # s = (s0+s2)+(s1+s3)

    # scalar tail: last (n mod 4) elements of the row
    mov     %r15, %rcx
    and     $3, %rcx
    jz      .L1notail
.L1tail:
    vmovsd  (%r11), %xmm2        # A[i*n + k]
    vmovsd  (%r8),  %xmm3        # y_1[k]
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    add     $8, %r11
    add     $8, %r8
    dec     %rcx
    jnz     .L1tail
.L1notail:
    # x1[i] += s
    vaddsd  (%rbp), %xmm1, %xmm1
    vmovsd  %xmm1, (%rbp)
    add     $8, %rbp
    inc     %rdi
    cmp     %r15, %rdi
    jb      .Lrow

    # ------------------------------------------------------------------
    # Loop 2, restructured: for j: for i: x2[i] += A[j*n+i] * y_2[j]
    # ------------------------------------------------------------------
    xor     %edi, %edi          # %rdi = j = 0
.Lcol:
    # b = y_2[j], broadcast to all lanes
    mov     %rdi, %rax
    shl     $3, %rax            # byte offset j*8
    vmovsd  (%r13,%rax), %xmm0  # scalar load (alignment not guaranteed)
    vbroadcastsd %xmm0, %ymm0    # ymm0 = [b, b, b, b] (lower xmm = [b, b])

    # %rax = byte offset of row j of A = j * n * 8
    mov     %rdi, %rax
    imul    %r15, %rax
    shl     $3, %rax
    lea     (%r14,%rax), %r11   # %r11 = A + j*n (row j pointer)
    mov     %rbx, %rsi          # %rsi = x2 pointer (reset each j)

    mov     %r15, %rcx
    shr     $2, %rcx            # number of 4-element groups
    jz      .L2tail
.L2vec:
    vmovupd (%r11), %ymm1        # A[j*n + 4k .. 4k+3]
    vmovupd (%rsi),  %ymm2       # x2[4k .. 4k+3]
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi)
    add     $32, %r11
    add     $32, %rsi
    dec     %rcx
    jnz     .L2vec

.L2tail:
    # 2-element tail chunk when (n mod 4) >= 2
    mov     %r15, %rcx
    and     $2, %rcx
    jz      .L2skip2
    vmovupd (%r11), %xmm1
    vmovupd (%rsi),  %xmm2
    vmulpd  %xmm0, %xmm1, %xmm1  # lower 128 bits of xmm0 = [b, b]
    vaddpd  %xmm1, %xmm2, %xmm2
    vmovupd %xmm2, (%rsi)
    add     $16, %r11
    add     $16, %rsi
.L2skip2:
    # 1 scalar element when n is odd
    mov     %r15, %rcx
    and     $1, %rcx
    jz      .L2skip1
    vmovsd  (%r11), %xmm1        # A[j*n + i_last]
    vmulsd  %xmm0, %xmm1, %xmm1  # * b (low lane of xmm0)
    vaddsd  (%rsi), %xmm1, %xmm1 # + x2[i_last]
    vmovsd  %xmm1, (%rsi)
.L2skip1:
    inc     %rdi
    cmp     %r15, %rdi
    jb      .Lcol

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   mvt, . - mvt
