/*  trmv.S -- AVX implementation of lower-triangular matrix-vector multiply
 *
 *  void trmv(long n, const double *L, const double *x, double *y)
 *
 *  Computes y[i] = sum_{j=0}^{i} L[i*n+j] * x[j] for i = 0..n-1.
 *  L is row-major, only lower triangle (including diagonal) is used.
 *
 *  GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
 *  Uses AVX (256-bit) instructions; no AVX-512.
 */

.section .text
.globl trmv
.type trmv, @function
.align 16
trmv:
    /* ---- Argument registers (System V AMD64) ----
     *   rdi = n
     *   rsi = L
     *   rdx = x
     *   rcx = y
     * ------------------------------------------------ */

    mov    %rdi, %r8            # r8 = n (preserve n)
    xor    %r9, %r9             # r9 = i = 0
    mov    %rsi, %r10           # r10 = row_base = L
    lea    (,%r8,8), %r11       # r11 = row_stride = n * sizeof(double)
    /* rdx = x (unchanged) */
    /* rcx = y (unchanged) */

outer_loop:
    cmp    %r8, %r9
    jge    done                 # if i >= n, exit

    /* ---- Per-row initialization ---- */
    vxorpd %ymm0, %ymm0, %ymm0  # vector accumulator = 0
    vxorpd %xmm4, %xmm4, %xmm4  # scalar remainder accumulator = 0
    xor    %rdi, %rdi           # rdi = j = 0

    /* ---- Vector loop limit = i - 3 ---- */
    mov    %r9, %rax
    sub    $3, %rax             # rax = i - 3 (signed)

vector_loop:
    cmp    %rax, %rdi
    jg     vector_done          # if j > i-3, exit vector loop

    vmovupd (%r10,%rdi,8), %ymm1   # load 4 doubles from L row
    vmovupd (%rdx,%rdi,8), %ymm2   # load 4 doubles from x
    vmulpd  %ymm2, %ymm1, %ymm3    # ymm3 = L * x (element-wise)
    vaddpd  %ymm3, %ymm0, %ymm0    # accumulate
    add     $4, %rdi               # j += 4
    jmp     vector_loop

vector_done:
    /* ---- Scalar remainder loop (j = current .. i) ---- */
scalar_loop:
    cmp    %r9, %rdi
    jg     scalar_done          # if j > i, exit scalar loop

    vmovsd (%r10,%rdi,8), %xmm1     # load L[i,j]
    vmovsd (%rdx,%rdi,8), %xmm2     # load x[j]
    vmulsd %xmm2, %xmm1, %xmm3      # multiply
    vaddsd %xmm3, %xmm4, %xmm4      # accumulate scalar remainder
    add    $1, %rdi
    jmp    scalar_loop

scalar_done:
    /* ---- Horizontal reduction of vector accumulator ---- */
    vextractf128 $1, %ymm0, %xmm1   # high 128 bits -> xmm1
    vaddpd       %xmm1, %xmm0, %xmm0 # add high to low
    vhaddpd      %xmm0, %xmm0, %xmm0 # horizontal add -> sum in low 64 bits
    vaddsd       %xmm4, %xmm0, %xmm0 # add scalar remainder
    vmovsd       %xmm0, (%rcx,%r9,8) # store y[i]

    /* ---- Advance to next row ---- */
    add    $1, %r9                # i++
    add    %r11, %r10             # row_base += row_stride
    jmp    outer_loop

done:
    ret

.size trmv, .-trmv
