# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# Computes  q = A * p   and   s = A^T * r,
# where A is an n x m row-major matrix, p/r are the input vectors and
# s/q are the (undefined on entry) output vectors.
#
# Strategy: one pass over the rows of A.
#   For each row i:
#     q[i]  = sum_j A[i][j] * p[j]          (dot product)
#     s[j] += A[i][j] * r[i]   for all j   (axpy scaled by r[i])
#
# Vectorized with AVX2 (4 doubles per 256-bit register), with a scalar
# tail for m % 4 leftover columns. All loops are pre-tested (while
# loops) so no element outside [0, m) is ever read or written, even
# when m is a multiple of 4 or m < 4.

    .text
    .globl bicg
    .type bicg, @function
bicg:
    # Save callee-saved registers BEFORE reading the 7th (stack) argument,
    # so rbx still holds its incoming value when it is pushed.
    pushq   %rbx
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # 7th argument (r) now lives at 40(%rsp): 8 (return address) + 32 (pushes).
    movq    40(%rsp), %rbx     # rbx = r

    movq    %rsi, %r13         # r13 = n (row loop counter)
    movq    %rdi, %r14
    shlq    $3, %r14           # r14 = m * 8 (row stride of A in bytes)
    movq    %r9, %r15          # r15 = p
    # rdx = A (advanced by one row per iteration)
    # rcx = s (fixed base, offset addressing)
    # r8  = q (advanced by one element per row)

    vxorpd  %ymm0, %ymm0, %ymm0

    # ---------------- zero s (m doubles) ----------------
    movq    %r14, %rax
    andq    $-32, %rax         # bytes covered by full 32-byte blocks
    xorl    %r10d, %r10d
.zvec:
    cmpq    %rax, %r10
    jae     .ztail
    vmovupd %ymm0, (%rcx,%r10)
    addq    $32, %r10
    jmp     .zvec
.ztail:
    cmpq    %r14, %r10
    jae     .zeroed
    vmovsd  %xmm0, (%rcx,%r10) # low lane of ymm0 is 0.0 (stores 8 bytes)
    addq    $8, %r10
    jmp     .ztail
.zeroed:

    # ---------------- main loop over rows ----------------
.row:
    vmovsd  (%rbx), %xmm7      # xmm7 = r[i]
    vbroadcastsd %xmm7, %ymm1  # ymm1 = r[i] in all lanes (low lane = r[i])

    vxorpd  %ymm2, %ymm2, %ymm2 # vector accumulator for q[i]
    vxorpd  %xmm6, %xmm6, %xmm6 # scalar accumulator for q[i] (tail)

    xorl    %r10d, %r10d       # r10 = byte offset j*8 within the row
    movq    %r14, %rax
    andq    $-32, %rax         # end of the full-block region

.vloop:
    cmpq    %rax, %r10
    jae     .tail
    vmovupd (%rdx,%r10), %ymm0 # A[i][j .. j+3]
    vmovupd (%r15,%r10), %ymm4 # p[j .. j+3]
    vmulpd  %ymm4, %ymm0, %ymm3 # A * p
    vaddpd  %ymm3, %ymm2, %ymm2 # accumulate dot product
    vmulpd  %ymm1, %ymm0, %ymm3 # A * r[i]
    vmovupd (%rcx,%r10), %ymm5 # s[j .. j+3]
    vaddpd  %ymm3, %ymm5, %ymm5 # s += A * r[i]
    vmovupd %ymm5, (%rcx,%r10)
    addq    $32, %r10
    jmp     .vloop

.tail:                          # scalar tail (0..3 elements)
    cmpq    %r14, %r10
    jae     .hsum
    vmovsd  (%rdx,%r10), %xmm0 # xmm0 = A[i][j]
    vmulsd  %xmm0, %xmm1, %xmm3 # xmm3 = A * r[i]
    vmovsd  (%rcx,%r10), %xmm5 # s[j]
    vaddsd  %xmm3, %xmm5, %xmm5
    vmovsd  %xmm5, (%rcx,%r10)
    vmovsd  (%r15,%r10), %xmm4 # xmm4 = p[j]
    vmulsd  %xmm4, %xmm0, %xmm0 # xmm0 = A * p[j]
    vaddsd  %xmm0, %xmm6, %xmm6 # accumulate dot product
    addq    $8, %r10
    jmp     .tail

    # horizontal sum of ymm2 + scalar tail -> q[i]
.hsum:
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2 # [x0+x2, x1+x3]
    vhaddpd %xmm2, %xmm2, %xmm2 # both lanes = sum of all 4 lanes
    vaddsd  %xmm6, %xmm2, %xmm2
    vmovsd  %xmm2, (%r8)       # q[i] = dot(A[i][:], p)

    addq    $8, %r8            # next q element
    addq    $8, %rbx           # next r element
    addq    %r14, %rdx         # next row of A
    decq    %r13
    jnz     .row

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %rbx
    ret
    .size bicg, .-bicg
