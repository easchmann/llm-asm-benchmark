# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# Computes y = A^T (A x), where A is m x n row-major, x has n elements,
# y has n elements and tmp (length m) holds the intermediate A x.
#
# GNU assembler, AT&T syntax, System V ABI.
# Uses AVX (256-bit, 4 doubles per vector). No AVX-512, no FMA.

    .text
    .globl atax
    .type atax, @function

# Register usage:
#   rdi = remaining row counter (starts at m)
#   rsi = n
#   rdx = pointer to current row of A (advances by 8*n per row)
#   rcx = x (unchanged)
#   r8  = y (unchanged)
#   r9  = pointer to tmp[i] (advances by 8 per row)
#   r10 = column index j
#   r11 = n & -4  (n rounded down to multiple of 4)
#   rbx = 8*n (row stride of A; rbx is pushed/popped)
#   ymm0 = scalar dot-product accumulator / ymm1-y.mm4 temporaries

atax:
    push %rbx

    mov %rsi, %r11
    and $-4, %r11              # r11 = n & -4
    mov %rsi, %rbx
    shl $3, %rbx               # rbx = 8*n (byte stride of a row of A)

# --- 1. Clear y (its initial contents are undefined) -------------------------
    xor %r10, %r10
    vxorpd %xmm0, %xmm0, %xmm0
.Lclear_vec:
    cmp %r11, %r10
    jae .Lclear_tail
    vmovupd %ymm0, (%r8,%r10,8)   # zero 4 doubles
    add $4, %r10
    jmp .Lclear_vec
.Lclear_tail:
    cmp %rsi, %r10
    jae .Lclear_done
    vmovsd %xmm0, (%r8,%r10,8)    # zero remaining 0..3 doubles
    inc %r10
    jmp .Lclear_tail
.Lclear_done:

# --- 2. Row loop: i = 0 .. m-1 ----------------------------------------------
.Lrow_loop:
    # (a) s = sum_j A[i][j] * x[j]  ->  ymm1 holds 4 partial sums
    vxorpd %ymm1, %ymm1, %ymm1
    xor %r10, %r10
.Ldot_vec:
    cmp %r11, %r10
    jae .Ldot_reduce
    vmovupd (%rdx,%r10,8), %ymm2   # A[i][j..j+3]
    vmovupd (%rcx,%r10,8), %ymm3   # x[j..j+3]
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    add $4, %r10
    jmp .Ldot_vec

.Ldot_reduce:
    vextractf128 $1, %ymm1, %xmm2  # high two lanes
    vaddpd %xmm2, %xmm1, %xmm1     # lane0 = l0+l2, lane1 = l1+l3
    vhaddpd %xmm1, %xmm1, %xmm0    # xmm0 lane0 = total; upper lanes unused

.Ldot_scal:
    cmp %rsi, %r10
    jae .Ldot_store
    vmovsd (%rdx,%r10,8), %xmm2    # A[i][j]
    vmulsd (%rcx,%r10,8), %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    inc %r10
    jmp .Ldot_scal

.Ldot_store:
    vmovsd %xmm0, (%r9)            # tmp[i] = s
    vbroadcastsd (%r9), %ymm4      # s in all four lanes

    # (c) y[j] += A[i][j] * s  for all j
    xor %r10, %r10
.Ly_vec:
    cmp %r11, %r10
    jae .Ly_scal
    vmovupd (%rdx,%r10,8), %ymm1   # A[i][j..j+3]
    vmulpd %ymm4, %ymm1, %ymm1
    vmovupd (%r8,%r10,8), %ymm2    # y[j..j+3]
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r8,%r10,8)
    add $4, %r10
    jmp .Ly_vec

.Ly_scal:
    cmp %rsi, %r10
    jae .Ly_end
    vmovsd (%rdx,%r10,8), %xmm1    # A[i][j]
    vmulsd %xmm4, %xmm1, %xmm1
    vaddsd (%r8,%r10,8), %xmm1, %xmm1
    vmovsd %xmm1, (%r8,%r10,8)
    inc %r10
    jmp .Ly_scal

.Ly_end:
    add %rbx, %rdx                 # advance to next row of A
    add $8, %r9                    # advance tmp pointer
    dec %rdi
    jnz .Lrow_loop

    vzeroupper
    pop %rbx
    ret

    .size atax, .-atax
