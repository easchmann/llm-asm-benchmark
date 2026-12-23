# void trmv(long n, const double *L, const double *x, double *y)
#
# Computes y[i] = sum_{j=0..i} L[i][j] * x[j] for each row i,
# where L is row-major n x n and only j <= i is used.
#
# System V AMD64, GNU assembler, AT&T syntax.
# Uses AVX (256-bit) plus a scalar tail. No AVX-512, no calls.

    .code64
    .text
    .globl  trmv
    .type   trmv, @function

# Register usage (System V):
#   rdi = n, rsi = L, rdx = x, rcx = y
#   rax = 8*n (row stride in bytes), kept for advancing to the next row
#   r8  = row index i
#   r9  = column index j
#   r10 = i + 1  (number of valid entries in the row)
#   r11 = (i + 1) & -4  (vector part length, multiple of 4, <= i+1)
#   ymm0 = accumulator (4 partial sums, one per lane)
#   ymm1/ymm2, xmm0/xmm1/xmm2 = temporaries
# All registers used are caller-saved; nothing is saved.

trmv:
    mov     rax, rdi            # rax = n
    shl     rax, 3              # rax = 8*n = bytes per row of L
    xor     r8d, r8d            # i = 0

.Lrow_loop:
    vxorpd  ymm0, ymm0, ymm0    # accumulator = 0

    lea     r10, [r8 + 1]       # r10 = i + 1 (valid entries in this row)
    mov     r11, r10
    and     r11, -4             # r11 = (i+1) & ~3 : vector-part bound

    xor     r9d, r9d            # j = 0

.Lvec_loop:
    cmp     r9, r11             # while (j < (i+1)&~3)
    jge     .Lvec_done
    vmovupd ymm2, [rdx + r9*8]          # x[j..j+3]
    vmulpd  ymm1, ymm2, [rsi + r9*8]    # L[i][j..j+3] * x[j..j+3]
    vaddpd  ymm0, ymm0, ymm1            # accumulate per lane
    add     r9, 4
    jmp     .Lvec_loop

.Lvec_done:
    # Reduce the four lane sums (P0..P3) in ymm0 to one scalar:
    # xmm1 = {P2, P3}; then xmm1 = {P0+P2, P1+P3};
    # vhaddpd lane 0 = (P0+P2) + (P1+P3) = total sum.
    vextractf128 xmm1, ymm0, 1
    vaddpd  xmm1, xmm1, xmm0
    vhaddpd xmm0, xmm1, xmm1

    # Scalar tail: j from r11 while j <= i (i.e. j < i+1)
.Ltail_loop:
    cmp     r9, r10
    jge     .Lstore
    vmovsd  xmm2, [rdx + r9*8]          # x[j]
    vmulsd  xmm1, xmm2, [rsi + r9*8]    # L[i][j] * x[j]
    vaddsd  xmm0, xmm0, xmm1            # accumulation order preserved
    inc     r9
    jmp     .Ltail_loop

.Lstore:
    vmovsd  [rcx + r8*8], xmm0          # y[i] = sum

    add     rsi, rax                    # advance L to the next row
    inc     r8                          # i++
    cmp     r8, rdi
    jl      .Lrow_loop

    vzeroupper
    ret

    .size   trmv, .-trmv
