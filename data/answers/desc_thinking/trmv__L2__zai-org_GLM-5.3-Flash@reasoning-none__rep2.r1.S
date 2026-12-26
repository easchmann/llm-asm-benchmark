/*
 * void trmv(long n, const double *L, const double *x, double *y)
 *
 * y = L * x with L an n x n lower triangular matrix, row-major:
 * element (i,j) at L[i*n + j]; entries with j > i are garbage and
 * are never read.
 *
 * y[i] = sum_{j=0..i} L[i][j] * x[j]
 *      = dot product of the first (i+1) entries of row i with x[0..i].
 *
 * Implementation: iterate over the rows; for each row compute the dot
 * product of the used part of the row with x.  The whole 8-double
 * chunks are done with AVX (4 chunks per iteration if 5 or more
 * remain, otherwise 1 chunk per iteration), and the last
 * (i+1) % 8 elements are finished with a scalar loop.
 *
 * Reduction of the 8-lane accumulator: fold the four per-chunk
 * accumulators, vextractf128 the upper lane, one vaddpd to pair the
 * lanes ([s0+s2, s1+s3]), then exactly ONE vhaddpd, which yields
 * s0+s1+s2+s3 in both lanes.  (Two vhaddpd would compute twice the
 * sum - that was the bug in the previous version.)
 *
 * Nothing is ever read past element i of the row or element n-1 of
 * x, so the code is memory-safe for every n >= 1.
 *
 * System V AMD64 ABI: n -> rdi, L -> rsi, x -> rdx, y -> rcx.
 * GNU assembler, AT&T syntax, leaf function (no calls), uses only
 * SSE2/AVX instructions (no AVX-512, no FMA).
 */

    .text
    .globl  trmv
    .type   trmv, @function
    .p2align 4
trmv:
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    movq    %rsi, %r12              # r12 = base of current row of L
    movq    %rcx, %r13              # r13 = current output element of y
    movq    %rdi, %rsi              # rsi = row stride of L in bytes (8*n)
    shlq    $3, %rsi
    xorl    %r8d, %r8d              # r8 = i (row index), starts at 0

.Lrow_loop:                         # ---------------- row i --------------
    leaq    1(%r8), %r9             # r9 = m = i + 1 (length of row i used)
    movq    %r9, %r10
    shrq    $3, %r10                # r10 = k = m >> 3 (full 8-lane chunks)

    vxorpd  %ymm1, %ymm1, %ymm1     # four independent vector accumulators
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %xmm7, %xmm7, %xmm7     # scalar accumulator for the tail

    shlq    $6, %r10                # r10 = 64*k (byte length of vector part)
    leaq    (%rdx,%r10), %rbx       # rbx = x + 64*k : end of vector part
    leaq    -256(%rbx), %rcx        # rcx = limit for the 4-chunk loop

    movq    %rdx, %rax              # rax = running pointer into x
    movq    %r12, %r11              # r11 = running pointer into row of L

    .p2align 4
.Lquad:                             # -------- 4 chunks (32 doubles) ------
    cmpq    %rcx, %rax
    jae     .Lsingle
    vmovupd   (%rax), %ymm0
    vmulpd    (%r11), %ymm0, %ymm0
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd  64(%rax), %ymm0
    vmulpd   64(%r11), %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2
    vmovupd 128(%rax), %ymm0
    vmulpd  128(%r11), %ymm0, %ymm0
    vaddpd  %ymm0, %ymm3, %ymm3
    vmovupd 192(%rax), %ymm0
    vmulpd  192(%r11), %ymm0, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm4
    addq    $256, %rax
    addq    $256, %r11
    jmp     .Lquad

    .p2align 4
.Lsingle:                           # -------- 1 chunk (8 doubles) --------
    cmpq    %rbx, %rax
    jae     .Lreduce
    vmovupd   (%rax), %ymm0
    vmulpd    (%r11), %ymm0, %ymm0
    vaddpd  %ymm0, %ymm1, %ymm1
    addq    $64, %rax
    addq    $64, %r11
    jmp     .Lsingle

    .p2align 4
.Lreduce:                           # -------- fold the accumulators ------
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm1, %ymm1
    vextractf128 $1, %ymm1, %xmm0   # xmm0 = [s2, s3]
    vaddpd  %xmm0, %xmm1, %xmm1     # xmm1 = [s0+s2, s1+s3]
    vhaddpd %xmm1, %xmm1, %xmm1     # both lanes = s0+s1+s2+s3 (only once!)
                                    #      ^ the previous code did this
                                    #        twice, doubling the vector sum
    shlq    $3, %r9                 # r9 = 8*m : bytes of x used by row i
    leaq    (%rdx,%r9), %rbx        # rbx = x + 8*m : end of row's x range

    .p2align 4
.Ltail:                             # -------- scalar tail (m % 8) --------
    cmpq    %rbx, %rax
    jae     .Lstore
    vmovsd  (%rax), %xmm6
    vmulsd  (%r11), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm7, %xmm7
    addq    $8, %rax
    addq    $8, %r11
    jmp     .Ltail

.Lstore:
    vaddsd  %xmm7, %xmm1, %xmm1     # add tail products to the vector sum
    vmovsd  %xmm1, (%r13)           # y[i] = total
    addq    $8, %r13                # advance y
    addq    %rsi, %r12              # advance to the next row of L
    incq    %r8                     # i++
    cmpq    %rdi, %r8
    jb      .Lrow_loop

    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.Lend:
    .size   trmv, .Lend - trmv
