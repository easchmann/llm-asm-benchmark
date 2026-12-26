/*
 * void trmv(long n, const double *L, const double *x, double *y)
 *
 * y = L * x where L is an n x n lower triangular matrix stored row-major
 * (element (i,j) at index i*n + j).  The entries above the diagonal hold
 * arbitrary values (possibly NaN/Inf) and are never read.
 *
 * Per row i:   y[i] = sum_{j=0..i} L[i*n+j] * x[j]
 *
 * Each row is computed as a dot product:
 *   - the first (i+1) & ~7 doubles with unaligned 8-wide AVX multiply/add,
 *   - the remaining (i+1) & 7 doubles on the diagonal with VMASKMOVPD,
 *     which touches only the masked-in (valid) elements, so the garbage
 *     above the diagonal can never enter the computation.
 *
 * System V AMD64 ABI:  n in %rdi, L in %rsi, x in %rdx, y in %rcx.
 * Uses only SSE2/AVX/AVX2 instructions; no FMA, no AVX-512, no calls.
 *
 * Register usage:
 *   %rdi = rows remaining          %rsi = L + i*8n (current row base)
 *   %rdx = x (base, constant)      %rcx = y write pointer
 *   %r9  = 8*n (row stride bytes)  %r10 = m = i+1 (valid length of row)
 *   %rax/%r8/%r11 = pointers       %ymm0/%ymm4 = accumulators
 *   %ymm7 = lane indices 0..7      %ymm5 = diagonal mask
 */
        .text
        .globl  trmv
        .type   trmv, @function
        .p2align 4
trmv:
        testq   %rdi, %rdi
        jle     .Ldone                  # n <= 0: nothing to do (n >= 1 per contract)

        movq    %rdi, %r9
        shlq    $3, %r9                 # %r9 = 8*n: row stride in bytes
        movl    $1, %r10d               # %r10 = m = i+1, valid length of current row
        vmovdqa .Lidx8(%rip), %ymm7     # %ymm7 = [0,1,2,3,4,5,6,7]

        .p2align 4
.Louter:                                # %rsi = L + i*8n, base of current row
        movq    %r10, %rax
        andq    $-8, %rax               # length of full-vector part, in doubles
        shlq    $3, %rax                # ... in bytes
        leaq    (%rsi,%rax), %r11       # %r11 = end of the full-vector part
        movq    %rdx, %r8               # %r8  = current x pointer
        movq    %rsi, %rax              # %rax = current L pointer

        vxorpd  %ymm0, %ymm0, %ymm0     # accumulator A
        vxorpd  %ymm4, %ymm4, %ymm4     # accumulator B

        cmpq    %r11, %rax
        je      .Laccmerge              # rows shorter than 8 have no full vectors
.Lvloop:
        vmovupd (%rax), %ymm1
        vmulpd  (%r8), %ymm1, %ymm1     # L[j..j+7] * x[j..j+7]
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    $64, %rax
        addq    $64, %r8
        cmpq    %r11, %rax
        je      .Laccmerge

        vmovupd (%rax), %ymm1
        vmulpd  (%r8), %ymm1, %ymm1
        vaddpd  %ymm1, %ymm4, %ymm4
        addq    $64, %rax
        addq    $64, %r8
        cmpq    %r11, %rax
        jb      .Lvloop

.Laccmerge:
        vaddpd  %ymm4, %ymm0, %ymm0     # merge the two accumulators

        /* Diagonal remainder: r = m & 7 doubles, handled branch-free */
        movq    %r10, %r11
        andq    $7, %r11                # r = tail length (0..7)
        vmovd   %r11d, %xmm6
        vbroadcastsd %xmm6, %ymm6       # broadcast r into every lane
        vpcmpgtq %ymm7, %ymm6, %ymm5    # mask: all ones where lane index < r

        vmaskmovpd (%rax), %ymm5, %ymm2 # L[i, m-r .. m-1]   (masked load)
        vmaskmovpd (%r8), %ymm5, %ymm3  # x[m-r .. m-1]      (masked load)
        vmulpd  %ymm3, %ymm2, %ymm2
        vandpd  %ymm5, %ymm2, %ymm2     # force inactive lanes to exact 0.0
        vaddpd  %ymm2, %ymm0, %ymm0

        /* Horizontal reduction and store of y[i] */
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0     # total in the low 64 bits
        vmovsd  %xmm0, (%rcx)           # y[i] = dot(L[i,:], x)

        addq    %r9, %rsi               # advance to next row of L
        addq    $8, %rcx                # next element of y
        incq    %r10                    # m++
        decq    %rdi
        jnz     .Louter

.Ldone:
        vzeroupper
        ret

        .size   trmv, .-trmv

        .section .rodata
        .balign 32
.Lidx8:
        .quad   0, 1, 2, 3, 4, 5, 6, 7

        .section .note.GNU-stack,"",@progbits
