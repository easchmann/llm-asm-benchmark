/*
 * void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 * for each timestep:
 *     B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0   for i = 1 .. n-2
 *     A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0   for i = 1 .. n-2
 *
 * Elements 0 and n-1 of both arrays are boundary values and are never written.
 * A and B do not overlap, n >= 3, tsteps >= 1.
 *
 * System V AMD64:  tsteps -> %rdi, n -> %rsi, A -> %rdx, B -> %rcx
 *
 * Implementation: one generic "averaging pass" (src -> dst) is run
 * 2*tsteps times, swapping the roles of src and dst after every pass.
 * The pass is vectorised with SSE2 (4 interior elements per iteration),
 * followed by a scalar tail of 0..3 elements.  Every element is computed
 * as ((s[j] + s[j+1]) + s[j+2]) / 3.0, exactly as the C reference would.
 * Only SSE2 is used (AVX not required).
 */

        .text
        .p2align 4
        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:
        pushq   %rbx
        pushq   %rbp

        testq   %rdi, %rdi              # tsteps <= 0 -> nothing to do
        jle     .Ldone

        leaq    -2(%rsi), %rbp          # m = n - 2  (interior elements, >= 1)
        testq   %rbp, %rbp
        jle     .Ldone

        movq    %rdi, %rbx
        addq    %rbx, %rbx              # number of passes = 2 * tsteps
        movq    %rdx, %rsi              # src = A
        movq    %rcx, %rdi              # dst = B
        movups  .LC3(%rip), %xmm7       # { 3.0, 3.0 }

        .p2align 4
.Lpass:
        movq    %rsi, %rax              # s = src base (s[j] = src[j])
        leaq    8(%rdi), %rdx           # d = &dst[1]  (d[j] = dst[j+1])
        movq    %rbp, %rcx              # remaining elements to produce
        xorq    %r8, %r8                # byte offset for the current j

        cmpq    $4, %rcx
        jb      .Ltail                  # fewer than 4 elements -> scalar only

        movq    %rcx, %r9
        andq    $-4, %r9                # elements handled by the SIMD loop
        subq    %r9, %rcx               # leftover (< 4)

        .p2align 4
.Lsimd:
        /* xmm0 = (s[j],   s[j+1])
         * xmm1 = (s[j+2], s[j+3])
         * xmm2 = (s[j+4], s[j+5]) */
        movupd  (%rax,%r8), %xmm0
        movupd  16(%rax,%r8), %xmm1
        movupd  32(%rax,%r8), %xmm2

        /* xmm3 = (s[j+1], s[j+2]) , xmm4 = (s[j+3], s[j+4]) */
        movapd  %xmm0, %xmm3
        shufpd  $1, %xmm1, %xmm3
        movapd  %xmm1, %xmm4
        shufpd  $1, %xmm2, %xmm4

        /* outputs j, j+1 */
        addpd   %xmm3, %xmm0            # (s[j]+s[j+1], s[j+1]+s[j+2])
        addpd   %xmm1, %xmm0            # ((s[j]+s[j+1])+s[j+2], ...)
        divpd   %xmm7, %xmm0
        movupd  %xmm0, (%rdx,%r8)

        /* outputs j+2, j+3 */
        addpd   %xmm4, %xmm1
        addpd   %xmm2, %xmm1
        divpd   %xmm7, %xmm1
        movupd  %xmm1, 16(%rdx,%r8)

        addq    $32, %r8                # next group of 4 elements
        subq    $4, %r9
        jnz     .Lsimd

.Ltail:
        testq   %rcx, %rcx
        jz      .Lswap
.Lscalar:
        movsd   (%rax,%r8), %xmm0       # s[j]
        addsd   8(%rax,%r8), %xmm0      # s[j] + s[j+1]
        addsd   16(%rax,%r8), %xmm0     # (s[j] + s[j+1]) + s[j+2]
        divsd   %xmm7, %xmm0            # / 3.0
        movsd   %xmm0, (%rdx,%r8)       # dst[j+1]
        addq    $8, %r8
        subq    $1, %rcx
        jnz     .Lscalar

.Lswap:
        xchgq   %rsi, %rdi              # swap source and destination roles
        subq    $1, %rbx
        jnz     .Lpass

.Ldone:
        popq    %rbp
        popq    %rbx
        ret
        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .p2align 4
.LC3:
        .quad   0x4008000000000000      /* 3.0 */
        .quad   0x4008000000000000      /* 3.0 */

        .section .note.GNU-stack,"",@progbits
