/*
 * bicg — BI-conjugate gradient helper kernels:
 *
 *     s = A^T r        s[j] = sum_i A[i][j] * r[i]     (j = 0 .. m-1)
 *     q = A p          q[i] = sum_j A[i][j] * p[j]     (i = 0 .. n-1)
 *
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 *
 * A is n x m, row-major: A[i][j] = A[i*m + j].
 *
 * Strategy: loop over the rows of A.  For row i the row is processed once:
 *   - it is scaled by r[i] (broadcast in ymm15) and added into s (vector axpy,
 *     accumulating in ascending i, so each s[j] gets its contributions in
 *     exactly the same order as the naive triple loop), and
 *   - the dot product of the row with p is accumulated for q[i] (two vector
 *     accumulators + scalar tail accumulator, reduced horizontally at the end).
 * Both operations share the same loads of the row -> one pass over A per row.
 * Only AVX (VEX, 256-bit) instructions are used: no FMA, no AVX-512.
 *
 * Register map (System V AMD64):
 *   rdi = m (constant)      rax = loop counters
 *   rsi = n (row counter)   ymm0/ymm1   = q dot accumulators
 *   rdx = current A row     ymm15       = broadcast r[i]
 *   rcx = current s elem    ymm4/ymm5/ymm7 = temps
 *   r8  = current q elem    xmm6        = q scalar tail accumulator
 *   r10 = current r elem    rbx = s base, rbp = p base (callee-saved)
 *   8(%rsp) at entry = r pointer (7th argument)
 */

        .text
        .globl  bicg
        .type   bicg, @function
        .p2align 4
bicg:
        movq    8(%rsp), %r10           # r[] (7th arg), advances 8 bytes/row
        pushq   %rbx
        pushq   %rbp
        movq    %rcx, %rbx              # s base
        movq    %r9,  %rbp              # p base

/* ---- zero s[0 .. m-1] (initial contents are undefined) ---- */
        movq    %rbx, %rcx
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %rdi, %rax
        shrq    $3, %rax
        jz      .Lz4
.Lz8:
        vmovupd %ymm0, (%rcx)
        vmovupd %ymm0, 32(%rcx)
        addq    $64, %rcx
        decq    %rax
        jne     .Lz8
.Lz4:
        movq    %rdi, %rax
        andq    $7, %rax
        shrq    $2, %rax
        jz      .LzT
.Lz4L:
        vmovupd %ymm0, (%rcx)
        addq    $32, %rcx
        decq    %rax
        jne     .Lz4L
.LzT:
        movq    %rdi, %rax
        andq    $3, %rax
        jz      .LzD
.LzTL:
        vmovsd  %xmm0, (%rcx)
        addq    $8, %rcx
        decq    %rax
        jne     .LzTL
.LzD:
        testq   %rsi, %rsi              # n == 0 -> s already zero, done
        jz      .Ldone

/* ---- main loop over rows i = 0 .. n-1 ----
   rdx always points at the start of the current row; every inner loop
   advances it by exactly 8*m bytes, so it lands on the next row. */
        .p2align 4
.Lrow:
        movq    %rbx, %rcx              # s pointer back to s[0]
        movq    %rbp, %r11              # p pointer back to p[0]
        vxorpd  %ymm0, %ymm0, %ymm0     # q dot accumulator (even chunks)
        vxorpd  %ymm1, %ymm1, %ymm1     # q dot accumulator (odd chunks)
        vxorpd  %xmm6, %xmm6, %xmm6     # q scalar tail accumulator
        vbroadcastsd (%r10), %ymm15     # all lanes = r[i]

/* chunks of 8 doubles: two 4-wide sub-chunks per iteration */
        movq    %rdi, %rax
        shrq    $3, %rax
        jz      .Lc4
        .p2align 4
.Lmain8:
        vmovupd  (%rdx),  %ymm4         # A[i][j .. j+3]
        vmovupd  (%rcx),  %ymm7         # s[j .. j+3]
        vmulpd   (%r11),  %ymm4, %ymm5  # row * p
        vaddpd   %ymm5,   %ymm0, %ymm0  # acc0 += row*p
        vmulpd   %ymm15,  %ymm4, %ymm4  # row * r[i]
        vaddpd   %ymm4,   %ymm7, %ymm7
        vmovupd  %ymm7,   (%rcx)        # s[j .. j+3] += row*r[i]
        vmovupd  32(%rdx), %ymm4        # A[i][j+4 .. j+7]
        vmovupd  32(%rcx), %ymm7
        vmulpd   32(%r11), %ymm4, %ymm5
        vaddpd   %ymm5,   %ymm1, %ymm1  # acc1 += row*p
        vmulpd   %ymm15,  %ymm4, %ymm4
        vaddpd   %ymm4,   %ymm7, %ymm7
        vmovupd  %ymm7,   32(%rcx)
        addq     $64, %rdx
        addq     $64, %rcx
        addq     $64, %r11
        decq     %rax
        jne      .Lmain8

/* chunks of 4 doubles */
.Lc4:
        movq    %rdi, %rax
        andq    $7, %rax
        shrq    $2, %rax
        jz      .Ltail
        .p2align 4
.Lmain4:
        vmovupd  (%rdx), %ymm4
        vmovupd  (%rcx), %ymm7
        vmulpd   (%r11), %ymm4, %ymm5
        vaddpd   %ymm5,   %ymm0, %ymm0
        vmulpd   %ymm15,  %ymm4, %ymm4
        vaddpd   %ymm4,   %ymm7, %ymm7
        vmovupd  %ymm7,   (%rcx)
        addq     $32, %rdx
        addq     $32, %rcx
        addq     $32, %r11
        decq     %rax
        jne      .Lmain4

/* last 0..3 doubles, scalar */
.Ltail:
        movq    %rdi, %rax
        andq    $3, %rax
        jz      .Lred
.LtailL:
        vmovsd   (%rdx), %xmm4           # a = A[i][j]
        vmulsd   (%r11), %xmm4, %xmm5    # a*p[j]
        vaddsd   %xmm5,  %xmm6, %xmm6    # q tail += a*p[j]
        vmulsd   %xmm15, %xmm4, %xmm5    # a*r[i]
        vaddsd   (%rcx), %xmm5, %xmm5    # s[j] + a*r[i]
        vmovsd   %xmm5,  (%rcx)          # s[j] += a*r[i]
        addq     $8, %rdx
        addq     $8, %rcx
        addq     $8, %r11
        decq     %rax
        jne      .LtailL

/* finish q[i]: horizontal reduction of the vector accumulators + tail */
.Lred:
        vaddpd           %ymm1, %ymm0, %ymm0
        vextractf128     $1, %ymm0, %xmm1
        vaddpd           %xmm1, %xmm0, %xmm0
        vhaddpd          %xmm0, %xmm0, %xmm0   # full sum in low lane
        vaddsd           %xmm6, %xmm0, %xmm0   # add scalar tail part
        vmovsd           %xmm0, (%r8)          # q[i] = ...
        addq     $8, %r8                        # next q element
        addq     $8, %r10                       # next r element
        decq     %rsi
        jne      .Lrow
.Ldone:
        popq    %rbp
        popq    %rbx
        ret
        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
