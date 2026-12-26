# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# q[i] = sum_j A[i][j] * p[j]     (i = 0..n-1)
# s[j] = sum_i A[i][j] * r[i]     (j = 0..m-1)
#
# A is an n x m matrix, row-major: element (i,j) is A[i*m + j].
#
# GNU assembler, AT&T syntax, System V AMD64 ABI, AVX1 + SSE2 only.

    .text
    .globl  bicg
    .type   bicg, @function

# System V register arguments:
#   rdi = m   rsi = n   rdx = A   rcx = s   r8 = q   r9 = p   r at 8(%rsp)
#
# Internal usage:
#   rbx = A row cursor (advances one row per iteration)
#   rbp = s base
#   r12 = r cursor (advances one element per row)
#   r13 = p cursor   r14 = s cursor   rax/rcx = loop counters
#   ymm4 = vector accumulator for q_i, xmm7 = scalar tail accumulator
#   ymm5/xmm6 = broadcast / scalar copy of r_i
bicg:
    # Save callee-saved registers FIRST.  After the five pushes plus the
    # return address, the caller's first stack argument (r) lives at 48(%rsp).
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14

    movq    48(%rsp), %r12          # r cursor (7th argument)

    movq    %rcx, %rbp              # s base
    movq    %rdx, %rbx              # A cursor (start of row 0)

    # ---------------------- zero s[0 .. m-1] ----------------------
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rbp, %r14
    movq    %rdi, %rax
    shrq    $2, %rax
    testq   %rax, %rax
    jz      .Lzero_tail
.Lzero_vec:
    vmovupd %ymm0, (%r14)
    addq    $32, %r14
    decq    %rax
    jnz     .Lzero_vec
.Lzero_tail:
    movq    %rdi, %rax
    andq    $3, %rax
    testq   %rax, %rax
    jz      .Lzero_done
.Lzero_tail_loop:
    vmovsd  %xmm0, (%r14)           # store one 8-byte zero
    addq    $8, %r14
    decq    %rax
    jnz     .Lzero_tail_loop
.Lzero_done:

    # ------------------------- row loop --------------------------
.Lrow_loop:
    vmovsd  (%r12), %xmm6           # r_i
    vbroadcastsd (%r12), %ymm5      # r_i in all four lanes
    vxorpd  %ymm4, %ymm4, %ymm4     # vector accumulator for q_i
    vpxor   %xmm7, %xmm7, %xmm7     # scalar accumulator for tail part

    # cursors are set BEFORE the branch so the tail loop also
    # works when m < 4
    movq    %r9, %r13               # p cursor
    movq    %rbp, %r14              # s cursor
    movq    %rdi, %rax
    shrq    $2, %rax
    jz      .Lj_tail

    # ------- vector part: process 4 columns at a time -------
.Lj_vec:
    vmovupd (%rbx), %ymm0           # A[i][j..j+3]
    vmovupd (%r13), %ymm1           # p[j..j+3]
    vmulpd  %ymm0, %ymm1, %ymm2     # A[i][j..j+3] * p[j..j+3]
    vaddpd  %ymm2, %ymm4, %ymm4     # q_i accumulator
    vmulpd  %ymm5, %ymm0, %ymm2     # A[i][j..j+3] * r_i
    vmovupd (%r14), %ymm1           # s[j..j+3]
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r14)
    addq    $32, %rbx
    addq    $32, %r13
    addq    $32, %r14
    decq    %rax
    jnz     .Lj_vec

    # ------- scalar tail: last m % 4 columns -------
.Lj_tail:
    movq    %rdi, %rcx
    andq    $3, %rcx
    jz      .Lrow_end
.Lj_tail_loop:
    vmovsd  (%rbx), %xmm0           # A[i][j]
    vmovsd  (%r13), %xmm1           # p[j]
    vmulsd  %xmm0, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm7, %xmm7     # q_i tail accumulator
    vmulsd  %xmm6, %xmm0, %xmm2     # A[i][j] * r_i
    vmovsd  (%r14), %xmm1           # s[j]
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%r14)
    addq    $8, %rbx
    addq    $8, %r13
    addq    $8, %r14
    decq    %rcx
    jnz     .Lj_tail_loop

.Lrow_end:
    # q_i = horizontal sum of ymm4 plus the scalar tail
    vextractf128 $1, %ymm4, %xmm1   # (p2, p3)
    vaddpd  %xmm1, %xmm4, %xmm1     # lane0 = p0+p2, lane1 = p1+p3
    vunpckhpd %xmm1, %xmm1, %xmm2   # xmm2 = p1+p3
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm7, %xmm1, %xmm1
    vmovsd  %xmm1, (%r8)
    addq    $8, %r8

    addq    $8, %r12                # next element of r
    decq    %rsi
    jnz     .Lrow_loop

    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   bicg, .-bicg
