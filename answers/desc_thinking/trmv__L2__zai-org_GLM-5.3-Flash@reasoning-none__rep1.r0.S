###############################################################################
#  void trmv(long n, const double *L, const double *x, double *y)
#
#      y = L x
#
#  L : n x n lower triangular matrix, row-major, element (i,j) at L[i*n + j].
#      Only entries with j <= i are used; entries above the diagonal are
#      ignored (never read).
#  x, y : vectors of n doubles.  y is output only (never read).
#  No input/output array overlaps, n >= 1.
#
#  GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention.
#  Uses plain AVX (256-bit) SIMD plus 64-bit scalar SSE2-class math.
#  No FMA3, no AVX2-only instructions, no AVX-512, no function calls.
#
#  Method: for each row i compute the *contiguous* dot product
#      y[i] = sum_{j=0..i} L[i*n + j] * x[j]
#  four doubles per SIMD step with two independent 4-wide accumulators
#  (two blocks per iteration), remainder handled in scalar code.
###############################################################################

        .text
        .p2align 4
        .globl  trmv
        .type   trmv, @function

# ---- register map -----------------------------------------------------------
#   callee-saved:
#     rbx : row stride of L in bytes (8*n)
#     r12 : pointer to start of the current row of L
#     r13 : x
#     r14 : current write slot in y
#     r15 : n
#   scratch:
#     r8  : m = length of current row (== i+1)
#     r9  : tail count (m & 3)
#     rsi : rows remaining
#     r10 : scan pointer in the current L row
#     r11 : scan pointer in x
#     rcx : 4-element block counter
#   vector:
#     ymm0, ymm3 : 4-lane dot-product accumulators
#     ymm1, ymm2 : temporaries
#     xmm4       : scalar tail accumulator (xmm1 / xmm2 temporaries)
# -----------------------------------------------------------------------------
trmv:
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        # System V arguments: rdi = n, rsi = L, rdx = x, rcx = y
        mov     %rdi, %r15              # r15 = n
        mov     %rsi, %r12              # r12 = L (row 0)
        mov     %rdx, %r13              # r13 = x
        mov     %rcx, %r14              # r14 = y

        lea     (,%r15,8), %rbx         # rbx = 8*n : row stride of L in bytes
        mov     %r15, %rsi              # rsi = rows remaining
        mov     $1, %r8                 # row 0 has exactly 1 usable entry

        test    %r15, %r15
        jle     .Ldone                  # defensive: n <= 0 -> nothing to do

# ------------------------------- row loop ------------------------------------
.Lrow:
        mov     %r12, %r10              # r10 = &L[i*n]
        mov     %r13, %r11              # r11 = x (restart at column 0)
        vxorpd  %ymm0, %ymm0, %ymm0     # accumulator A
        vxorpd  %ymm3, %ymm3, %ymm3     # accumulator B

        mov     %r8, %rcx
        shr     $2, %rcx                # rcx = number of 4-element blocks

        .p2align 4
.Lvec:
        cmp     $2, %rcx                # at least two full blocks left?
        jae     .Ltwoblk
        jrcxz   .Lvecdone               # rcx == 0 -> SIMD part finished
.Loneblk:                               # exactly one 4-lane block left
        vmovupd (%r10), %ymm1
        vmovupd (%r11), %ymm2
        vmulpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        add     $32, %r10
        add     $32, %r11
        jmp     .Lvecdone

.Ltwoblk:                               # process two 4-lane blocks
        vmovupd   (%r10), %ymm1
        vmovupd   (%r11), %ymm2
        vmulpd    %ymm2, %ymm1, %ymm1
        vaddpd    %ymm1, %ymm0, %ymm0
        vmovupd 32(%r10), %ymm1
        vmovupd 32(%r11), %ymm2
        vmulpd    %ymm2, %ymm1, %ymm1
        vaddpd    %ymm1, %ymm3, %ymm3
        add     $64, %r10
        add     $64, %r11
        sub     $2, %rcx
        jnz     .Lvec

.Lvecdone:
# ------------------- scalar tail: last (m & 3) elements ----------------------
        vxorpd  %xmm4, %xmm4, %xmm4     # scalar tail accumulator
        mov     %r8, %r9
        and     $3, %r9                 # r9 = m & 3
        test    $2, %r9
        jz      .Llast1
        # two remaining elements
        vmovupd (%r10), %xmm1
        vmovupd (%r11), %xmm2
        vmulpd  %xmm2, %xmm1, %xmm1
        vaddpd  %xmm1, %xmm4, %xmm4
        add     $16, %r10
        add     $16, %r11
.Llast1:
        test    $1, %r9
        jz      .Lhadd
        # one remaining element
        vmovsd  (%r10), %xmm1
        vmulsd  (%r11), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm4, %xmm4
.Lhadd:
# ------------------- horizontal reduction ------------------------------------
        vaddpd    %ymm3, %ymm0, %ymm0   # merge the two 4-way accumulators
        vextractf128 $1, %ymm0, %xmm1
        vaddpd    %xmm1, %xmm0, %xmm0   # lane-wise pair sums
        vunpckhpd %xmm0, %xmm0, %xmm1   # xmm1.low = high lane
        vaddsd    %xmm1, %xmm0, %xmm0   # sum of all four SIMD lanes
        vunpckhpd %xmm4, %xmm4, %xmm2   # high lane of the tail accumulator
        vaddsd    %xmm2, %xmm4, %xmm4   # sum of the scalar tail products
        vaddsd    %xmm4, %xmm0, %xmm0   # complete row sum

        vmovsd  %xmm0, (%r14)           # y[i] = dot( L row i, x )
        add     $8, %r14
        add     %rbx, %r12              # advance to the next row of L
        inc     %r8                     # next row is one element longer
        dec     %rsi
        jnz     .Lrow

.Ldone:
        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret

        .size   trmv, .-trmv

        .section .note.GNU-stack,"",@progbits
