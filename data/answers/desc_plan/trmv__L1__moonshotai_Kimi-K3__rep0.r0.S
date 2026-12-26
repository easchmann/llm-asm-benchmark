# trmv -- lower-triangular matrix-vector multiply: y = Lx
#
#   void trmv(long n, const double *L, const double *x, double *y)
#
# System V AMD64 arguments:
#   rdi = n,  rsi = L,  rdx = x,  rcx = y
#
# L is n x n row-major; only elements with j <= i are used.
# For each row i:  y[i] = sum_{j=0..i} L[i][j] * x[j]
#
# Strategy: one row per outer iteration; inner dot product vectorized
# 4 doubles at a time with 256-bit AVX, plus a scalar tail (len % 4).
# All FP ops use VEX encodings (AVX); no FMA, no AVX-512.
# Leaf function: caller-saved registers only, no stack frame, no calls.
#
# Register allocation:
#   rdi   n (loop bound, unchanged)
#   rsi   running pointer to L[i][0]; += 8*n per row
#   rdx   x base (unchanged)
#   rcx   running pointer to y[i]; += 8 per row
#   r8    row stride in bytes = 8*n
#   rax   i (outer index, 0 .. n-1)
#   r9    j (inner element index)
#   r10   q = (i+1) >> 2, vector-iteration countdown
#   r11   r = (i+1) & 3, scalar-tail countdown
#   ymm0  4-lane accumulator (zeroed per row)
#   xmm0  reduced scalar running sum
#   xmm1/ymm1  scratch

    .text
    .globl  trmv
    .type   trmv, @function
trmv:
    lea     (,%rdi,8), %r8          # r8 = 8*n = row stride in bytes
    xorl    %eax, %eax              # i = 0

.Lrow:
    cmp     %rdi, %rax
    jge     .Ldone                  # while (i < n)

    # ---- per-row setup: len = i+1, split into vectors + tail ----
    lea     1(%rax), %r11           # len = i + 1
    mov     %r11, %r10
    shr     $2, %r10                # q = len / 4
    and     $3, %r11                # r = len % 4
    xorl    %r9d, %r9d              # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0     # accumulator = 0

    # ---- vector part: q iterations, 4 doubles each ----
    test    %r10, %r10
    jz      .Lreduce
.Lvec:
    vmovupd (%rsi,%r9,8), %ymm1             # L[i][j..j+3]
    vmulpd  (%rdx,%r9,8), %ymm1, %ymm1      # * x[j..j+3]
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %r9
    sub     $1, %r10
    jnz     .Lvec

    # ---- horizontal reduction: sum 4 lanes of ymm0 -> xmm0 ----
.Lreduce:
    vextractf128 $1, %ymm0, %xmm1   # high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0     # 2 partial sums
    vunpckhpd %xmm0, %xmm0, %xmm1   # broadcast high double to low lane
    vaddsd  %xmm1, %xmm0, %xmm0     # total in low lane of xmm0

    # ---- scalar tail: r iterations (r may be 0) ----
    test    %r11, %r11
    jz      .Lstore
.Ltail:
    vmovsd  (%rsi,%r9,8), %xmm1             # L[i][j]
    vmulsd  (%rdx,%r9,8), %xmm1, %xmm1      # * x[j]
    vaddsd  %xmm1, %xmm0, %xmm0
    add     $1, %r9
    sub     $1, %r11
    jnz     .Ltail

    # ---- store result, advance to next row ----
.Lstore:
    vmovsd  %xmm0, (%rcx)           # y[i] = row dot product
    add     %r8, %rsi               # pL += 8*n  (next row of L)
    add     $8, %rcx                # pY++
    add     $1, %rax                # i++
    jmp     .Lrow

.Ldone:
    vzeroupper                      # clear dirty ymm upper state
    ret
    .size   trmv, .-trmv

    .section .note.GNU-stack,"",@progbits
