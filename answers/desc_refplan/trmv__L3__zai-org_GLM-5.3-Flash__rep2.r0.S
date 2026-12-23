# void trmv(long n, const double *L, const double *x, double *y)
# y = L * x, where L is row-major n x n, only lower triangle (j <= i) is valid.
# GNU assembler, AT&T syntax, System V AMD64.

    .text
    .globl trmv
    .type  trmv, @function
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    # r8  = row index i
    # r9  = column index j (scratch)
    # r10 = i + 1 (number of valid entries in the row)
    # r11 = (i + 1) & ~3 (vector part length, multiple of 4)
    # ymm0 = vector accumulator, ymm1/ymm2 = temps, xmm3 = scalar accumulator
    xor     r8d, r8d                 # i = 0

.Lrow_loop:
    vxorps  ymm0, ymm0, ymm0         # clear vector accumulator
    xorps   xmm3, xmm3               # scalar accumulator (row total) = 0

    lea     r10, [r8 + 1]            # r10 = i + 1
    mov     r11, r10
    and     r11, -4                  # r11 = (i + 1) & ~3

    xor     r9d, r9d                 # j = 0

.Lvec_loop:
    cmp     r9, r11
    jae     .Lreduce
    vmovupd ymm1, [rsi + r9*8]       # L[i][j..j+3]
    vmovupd ymm2, [rdx + r9*8]       # x[j..j+3]
    vmulpd  ymm1, ymm1, ymm2
    vaddpd  ymm0, ymm0, ymm1
    add     r9, 4
    jmp     .Lvec_loop

.Lreduce:
    # reduce the four lanes of ymm0 into the low lane of xmm0
    vextractf128 xmm1, ymm0, 1
    vaddpd  xmm0, xmm0, xmm1
    vhaddpd xmm0, xmm0, xmm0
    vhaddpd xmm0, xmm0, xmm0
    vaddsd  xmm3, xmm3, xmm0         # fold into row total

    # scalar tail: j from r11 while j <= i (i.e. j < i + 1)
    mov     r9, r11
.Lscalar_loop:
    cmp     r9, r10
    jae     .Lstore
    movsd   xmm0, [rsi + r9*8]       # L[i][j]
    mulsd   xmm0, [rdx + r9*8]       # * x[j]
    addsd   xmm3, xmm3, xmm0
    inc     r9
    jmp     .Lscalar_loop

.Lstore:
    vmovsd  [rcx + r8*8], xmm3       # y[i] = row total
    lea     rsi, [rsi + rdi*8]       # advance row pointer by 8*n bytes
    inc     r8
    cmp     r8, rdi
    jb      .Lrow_loop

    vzeroupper
    ret
    .size  trmv, . - trmv
