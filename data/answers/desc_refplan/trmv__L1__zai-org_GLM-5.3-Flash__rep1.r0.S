# void trmv(long n, const double *L, const double *x, double *y)
#
# Computes y[i] = sum_{j=0..i} L[i][j] * x[j] for each i in [0, n).
# L is n x n row-major; only the lower triangle (j <= i) is read.
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.
# Uses AVX (256-bit) for the bulk dot product and scalar SSE2 for the tail.
# No AVX-512, no function calls, no stack usage.

    .text
    .globl  trmv
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y

    lea     rax, [rdi + rdi]        # rax = 2*n
    lea     rax, [rax + rax*4]      # rax = 8*n  (row stride of L in bytes)

    xor     r8d, r8d                # r8 = i = 0

.Lrow_loop:
    cmp     r8, rdi
    jae     .Ldone                  # while (i < n)

    lea     r10, [r8 + 1]           # r10 = i + 1  (number of entries used in row i)
    mov     r11, r10
    and     r11, -4                 # r11 = r10 & ~3  (vector loop bound)

    xor     r9d, r9d                # r9 = j = 0
    vxorps  ymm0, ymm0, ymm0        # ymm0 = accumulator (4 partial sums)

    # ---- vector part: j in [0, r11), step 4 ----
.Lvec_loop:
    cmp     r9, r11
    jae     .Lreduce

    vmovupd ymm1, [rsi + r9*8]      # L[i][j .. j+3]
    vmovupd ymm2, [rdx + r9*8]      # x[j .. j+3]
    vmulpd  ymm1, ymm1, ymm2
    vaddpd  ymm0, ymm0, ymm1

    add     r9, 4
    jmp     .Lvec_loop

    # ---- reduce the 4 lanes into (lane0 = even folds, lane1 = odd folds) ----
.Lreduce:
    vextractf128 xmm1, ymm0, 1      # xmm1 = lanes 2,3
    vaddpd  xmm0, xmm0, xmm1        # xmm0 = (a0+a2, a1+a3)

    # ---- scalar part: j in [r11, i], i.e. while j <= i ----
.Lscal_loop:
    cmp     r9, r10                 # j < i+1  <=>  j <= i
    jae     .Lstore

    movsd   xmm1, [rsi + r9*8]      # L[i][j]
    movsd   xmm2, [rdx + r9*8]      # x[j]
    mulsd   xmm1, xmm2
    addsd   xmm0, xmm1              # accumulate into lane 0

    inc     r9
    jmp     .Lscal_loop

    # ---- store y[i] ----
.Lstore:
    vhaddpd xmm0, xmm0, xmm0        # lane0 = lane0 + lane1 = total sum
    movsd   [rcx + r8*8], xmm0      # y[i] = sum

    add     rsi, rax                # advance to next row of L (8*n bytes)
    inc     r8
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret
    .type   trmv, @function
    .size   trmv, .-trmv
