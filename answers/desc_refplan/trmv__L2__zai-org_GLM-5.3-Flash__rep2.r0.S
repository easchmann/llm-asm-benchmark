# void trmv(long n, const double *L, const double *x, double *y)
#
# Computes y = L*x where L is an n x n lower triangular matrix stored
# row-major: element (i,j) is at byte offset 8*(i*n + j).
# Only columns j <= i of each row are read; entries above the diagonal
# hold arbitrary values and are never touched.
#
# GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
# AVX (256-bit) used for the row dot products; no AVX-512, no calls.
#
# Inputs: rdi = n (>= 1), rsi = L, rdx = x, rcx = y.
#
# Internal registers:
#   r8  = row index i
#   r9  = column index j
#   r10 = i + 1 (number of valid entries in row i: columns 0..i)
#   r11 = (i+1) & ~3 : largest multiple of 4 <= i+1, the vectorized count
#   rsi = pointer to start of row i of L; advanced by 8*n bytes per row
#   ymm0 = four-lane accumulator; ymm1 = vector temp
#   xmm1 = scalar accumulator after horizontal reduction; xmm2 = scalar temp

    .text
    .globl  trmv
    .type   trmv, @function
trmv:
    xor     r8d, r8d                    # i = 0

.row_loop:
    cmp     r8, rdi                     # i < n ?
    jae     .done

    lea     r10, [r8 + 1]               # r10 = i + 1 valid entries in this row
    mov     r11, r10
    and     r11, -4                     # r11 = (i+1) & ~3 : vector part j = 0..r11-1

    vxorps  ymm0, ymm0, ymm0            # zero accumulator (also needed when r11 == 0)
    xor     r9d, r9d                    # j = 0

.vec_loop:
    cmp     r9, r11
    jae     .reduce
    vmovupd ymm1, [rsi + 8*r9]          # ymm1 = L[i][j..j+3]   (destination-only load)
    vmulpd  ymm1, ymm1, [rdx + 8*r9]    # ymm1 = L * x[j..j+3]
    vaddpd  ymm0, ymm0, ymm1            # accumulate 4-lane partial sums
    add     r9, 4
    jmp     .vec_loop

.reduce:
    # Horizontal reduction of the four partial sums in ymm0.
    vextractf128 xmm1, ymm0, 1          # xmm1 = high two partial sums
    vaddpd  xmm1, xmm0, xmm1            # xmm1 = {lo0+hi0, lo1+hi1}
    vhaddpd xmm1, xmm1, xmm1            # lane 0 = total of the vector part

    # Scalar remainder: j from r11 to i inclusive.
    mov     r9, r11
.scal_loop:
    cmp     r9, r8
    ja      .scal_end                   # while j <= i
    vmovsd  xmm2, [rsi + 8*r9]          # xmm2 = L[i][j]
    vmulsd  xmm2, xmm2, [rdx + 8*r9]    # xmm2 = L[i][j] * x[j]
    vaddsd  xmm1, xmm1, xmm2            # accumulate
    inc     r9
    jmp     .scal_loop

.scal_end:
    vmovsd  [rcx + 8*r8], xmm1          # y[i] = sum
    lea     rsi, [rsi + rdi*8]          # advance row pointer by 8*n bytes
    inc     r8
    jmp     .row_loop

.done:
    vzeroupper
    ret
    .size   trmv, .-trmv
