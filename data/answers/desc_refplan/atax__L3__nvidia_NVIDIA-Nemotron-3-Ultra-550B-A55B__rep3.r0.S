/* atax.S - x86-64 AVX2 implementation of atax */
#include <asm/asm.h>

.section .text
.balign 32
.globl atax
.type atax, @function

atax:
    /* Arguments (System V AMD64 ABI):
     *   rdi = m (rows)
     *   rsi = n (cols)
     *   rdx = A (matrix, row-major, m x n)
     *   rcx = x (vector, n)
     *   r8  = y (output vector, n)
     *   r9  = tmp (scratch vector, m)
     */

    /* r11 = n rounded down to multiple of 4 */
    movq    %rsi, %r11
    andq    $-4, %r11

    /* Clear y[0..n-1] = 0 */
    vxorpd  %ymm0, %ymm0, %ymm0        # ymm0 = 0
    xorq    %r10, %r10                 # j = 0

.Lclear_vec:
    cmpq    %r11, %r10
    jge     .Lclear_scl
    vmovupd %ymm0, (%r8, %r10, 8)      # store 4 zeros
    addq    $4, %r10
    jmp     .Lclear_vec

.Lclear_scl:
    cmpq    %rsi, %r10
    jge     .Lrow_loop
    vmovsd  %xmm0, (%r8, %r10, 8)      # store 1 zero
    incq    %r10
    jmp     .Lclear_scl

/* =========================== Row loop =========================== */
.Lrow_loop:
    /* ---- Dot product: s = A[i] · x ---- */
    vxorpd  %ymm0, %ymm0, %ymm0        # accumulator = 0
    xorq    %r10, %r10                 # j = 0

.Ldot_vec:
    cmpq    %r11, %r10
    jge     .Ldot_hsum
    vmovupd (%rdx, %r10, 8), %ymm1     # load A[i][j..j+3]
    vmovupd (%rcx, %r10, 8), %ymm2     # load x[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1        # ymm1 = A * x
    vaddpd  %ymm1, %ymm0, %ymm0        # acc += ymm1
    addq    $4, %r10
    jmp     .Ldot_vec

.Ldot_hsum:
    /* Horizontal sum of 4 lanes in ymm0 -> xmm0[0] */
    vextractf128 $1, %ymm0, %xmm1      # high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0        # add high to low
    vhaddpd %xmm0, %xmm0, %xmm0        # pairwise add -> sum in low 64 bits

    /* Scalar remainder */
    cmpq    %rsi, %r10
    jge     .Ldot_store
.Ldot_scl:
    vmovsd  (%rdx, %r10, 8), %xmm1     # A[i][j]
    vmovsd  (%rcx, %r10, 8), %xmm2     # x[j]
    vmulsd  %xmm2, %xmm1, %xmm1        # A * x
    vaddsd  %xmm1, %xmm0, %xmm0        # acc += scalar
    incq    %r10
    cmpq    %rsi, %r10
    jl      .Ldot_scl

.Ldot_store:
    vmovsd  %xmm0, (%r9)               # tmp[i] = s

    /* ---- Update y: y += s * A[i]^T ---- */
    vbroadcastsd (%r9), %ymm0          # broadcast s to 4 lanes
    xorq    %r10, %r10                 # j = 0

.Lupd_vec:
    cmpq    %r11, %r10
    jge     .Lupd_scl
    vmovupd (%rdx, %r10, 8), %ymm1     # load A[i][j..j+3]
    vmulpd  %ymm0, %ymm1, %ymm1        # ymm1 = A * s
    vmovupd (%r8, %r10, 8), %ymm2      # load y[j..j+3]
    vaddpd  %ymm2, %ymm1, %ymm1        # ymm1 += y
    vmovupd %ymm1, (%r8, %r10, 8)      # store y[j..j+3]
    addq    $4, %r10
    jmp     .Lupd_vec

.Lupd_scl:
    cmpq    %rsi, %r10
    jge     .Lnext_row
.Lupd_scl_loop:
    vmovsd  (%rdx, %r10, 8), %xmm1     # A[i][j]
    vmulsd  %xmm0, %xmm1, %xmm1        # xmm1 = A * s (low lane)
    vaddsd  (%r8, %r10, 8), %xmm1, %xmm1 # xmm1 += y[j]
    vmovsd  %xmm1, (%r8, %r10, 8)      # store y[j]
    incq    %r10
    cmpq    %rsi, %r10
    jl      .Lupd_scl_loop

.Lnext_row:
    leaq    (%rdx, %rsi, 8), %rdx      # A += n * 8 (next row)
    addq    $8, %r9                    # tmp += 8
    decq    %rdi                       # m--
    jnz     .Lrow_loop

    /* Clean up upper YMM state for ABI */
    vzeroupper
    ret

.size atax, .-atax
