/*
 * void trmv(long n, const double *L, const double *x, double *y)
 *
 * y = L * x, where L is a lower triangular n x n matrix stored row-major
 * (element (i,j) at index i*n + j).  Only entries with j <= i are used;
 * values above the diagonal are arbitrary and are never read.
 *
 * Row i:   y[i] = sum_{j=0..i} L[i*n+j] * x[j]      (m = i+1 elements)
 *
 * Per row (m = i+1 valid elements):
 *   - the full part, m & ~3 doubles, with 4-wide AVX mul/add (one ymm
 *     holds exactly 4 doubles, pointers advance 32 bytes per vector);
 *   - the tail, m & 3 doubles (0..3), with a masked VMASKMOVPD load:
 *     only the masked-in (valid) elements are accessed, so nothing
 *     beyond the diagonal ever enters the computation and no illegal
 *     access occurs at the end of the matrix.
 *
 * System V AMD64 ABI:  n in %rdi, L in %rsi, x in %rdx, y in %rcx.
 * Uses only SSE2/AVX/AVX2 instructions; no AVX-512, no calls.
 *
 * Register usage:
 *   %rdi = rows remaining          %rsi = current row base of L
 *   %rdx = x base (constant)       %rcx = y write pointer
 *   %r9  = 8*n (row stride bytes)  %r10 = m = i+1 (valid length of row)
 *   %rax = scratch (vector counter / tail length)
 *   %r8  = current L pointer       %r11 = current x pointer
 *   %ymm0 = accumulator   %ymm1..3 = temps   %ymm5 = tail mask
 *   %ymm6 = broadcast tail length   %ymm7 = lane indices 0..3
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
        movl    $1, %r10d               # %r10 = m = i+1 for row 0
        vmovdqa .Llanes(%rip), %ymm7    # %ymm7 = lane indices 0..3

        .p2align 4
.Louter:                                # %rsi = base of current row
        movq    %r10, %rax
        andq    $-4, %rax               # full = m & ~3 (multiple of 4, in doubles)
        movq    %rsi, %r8               # %r8  = current L pointer
        movq    %rdx, %r11              # %r11 = current x pointer
        vxorpd  %ymm0, %ymm0, %ymm0     # accumulator

        testq   %rax, %rax
        jz      .Ltail                  # short rows (m <= 3) have no full vectors
        .p2align 4
.Lvloop:
        vmovupd (%r8), %ymm1
        vmovupd (%r11), %ymm2
        vmulpd  %ymm2, %ymm1, %ymm1     # L[j..j+3] * x[j..j+3]  (4 doubles!)
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    $32, %r8                # advance 32 bytes = 4 doubles
        addq    $32, %r11
        subq    $4, %rax
        jnz     .Lvloop

.Ltail:                                 # %r8/%r11 now point at element 'full'
        movq    %r10, %rax
        andq    $3, %rax                # r = m & 3 in 0..3
        vmovd   %eax, %xmm6
        vbroadcastsd %xmm6, %ymm6       # every 64-bit lane = r
        vpcmpgtq %ymm7, %ymm6, %ymm5    # mask: all ones where lane index < r

        vmaskmovpd (%r8), %ymm5, %ymm2  # L[i, full..m-1], inactive lanes -> 0
        vmaskmovpd (%r11), %ymm5, %ymm3 # x[full..m-1],    inactive lanes -> 0
        vmulpd  %ymm3, %ymm2, %ymm2
        vandpd  %ymm5, %ymm2, %ymm2     # force inactive lanes to exact 0.0
        vaddpd  %ymm2, %ymm0, %ymm0

        /* Horizontal reduction and store of y[i] */
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0     # [s0+s2, s1+s3]
        vhaddpd %xmm0, %xmm0, %xmm0     # total in the low 64 bits
        vmovsd  %xmm0, (%rcx)           # y[i] = sum_{j=0..i} L[i,j]*x[j]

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
.Llanes:
        .quad   0, 1, 2, 3              # ymm = [0,1,2,3] (one int64 per lane)

        .section .note.GNU-stack,"",@progbits
