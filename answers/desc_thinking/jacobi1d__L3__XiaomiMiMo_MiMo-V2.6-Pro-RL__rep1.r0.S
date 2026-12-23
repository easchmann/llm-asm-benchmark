/*
 * void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 * For t = 0 .. tsteps-1:
 *      for i = 1 .. n-2:  B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
 *      for i = 1 .. n-2:  A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
 * Elements 0 and n-1 of both arrays are never touched (boundary values).
 * A and B do not overlap.
 *
 * System V AMD64:  %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
 *
 * No function is called, therefore only caller-saved registers are used and
 * no stack frame is needed.  The interior updates are vectorised with 256-bit
 * packed doubles (AVX); the remaining 0..3 elements are handled by a scalar
 * SSE2-alternative (AVX-encoded scalar ops).  The additions are performed in
 * the same left-to-right order as the C expression
 * (src[i-1] + src[i]) + src[i+1], so the results match the C code exactly.
 */

        .section .rodata
        .align 32
.LC3:   .double 3.0, 3.0, 3.0, 3.0

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:
        cmpq    $3, %rsi                # no interior element -> nothing to do
        jb      .Ldone
        leaq    (%rdi,%rdi), %r11       # total sweep count = 2 * tsteps
        testq   %r11, %r11
        jz      .Ldone

        vmovupd .LC3(%rip), %ymm4       # 3.0 | 3.0 | 3.0 | 3.0
        movq    %rdx, %r8               # %r8 = source array
        movq    %rcx, %r9               # %r9 = destination array

        # Every sweep is identical: dst[i] = (src[i-1]+src[i]+src[i+1])/3 for
        # i = 1 .. n-2.  The two sweeps of a time step are obtained from each
        # other by swapping source and destination.

.Lloop:
        # m = n-2 interior elements, nv = m/4 vector blocks, nt = m%4 leftovers
        movq    %rsi, %rax
        subq    $2, %rax                # m
        movq    %rax, %r10
        shrq    $2, %r10                # nv  (= number of YMM blocks)
        andq    $3, %rax                # nt  (scalar leftovers)

        testq   %r10, %r10
        jz      .Ltail

        # pointers for i = 1:
        #   %rdx = &src[0] = &src[i-1], %rcx = &src[1] = &src[i],
        #   %rdi = &src[2] = &src[i+1], %rax = &dst[1] = &dst[i]
        movq    %r8, %rdx
        leaq    8(%r8), %rcx
        leaq    16(%r8), %rdi
        leaq    8(%r9), %rax

.Lvec:
        vmovupd (%rdx), %ymm0           # src[i-1 .. i+2]
        vaddpd  (%rcx), %ymm0, %ymm0    # + src[i .. i+3]
        vaddpd  (%rdi), %ymm0, %ymm1    # + src[i+1 .. i+4]
        vdivpd  %ymm4, %ymm1, %ymm1     # / 3.0
        vmovupd %ymm1, (%rax)           # dst[i .. i+3]
        addq    $32, %rdx
        addq    $32, %rcx
        addq    $32, %rdi
        addq    $32, %rax
        decq    %r10
        jnz     .Lvec

        # Last block reads up to src[nv*4+1] <= src[n-1], never out of bounds.

.Ltail:
        movq    %rsi, %r10
        subq    $2, %r10                # m
        movq    %r10, %rdx
        andq    $3, %rdx                # nt
        jz      .Lswap                  # no leftover elements
        subq    %rdx, %r10              # 4*nv
        leaq    (%r8,%r10,8), %rcx      # &src[i_start-1]
        leaq    8(%r9,%r10,8), %rdi     # &dst[i_start]

.Lscalar:
        vmovsd  (%rcx), %xmm0
        vaddsd  8(%rcx), %xmm0, %xmm0
        vaddsd  16(%rcx), %xmm0, %xmm0
        vdivsd  %xmm4, %xmm0, %xmm0     # / 3.0
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rcx
        addq    $8, %rdi
        decq    %rdx
        jnz     .Lscalar

.Lswap:
        xchgq   %r8, %r9                # swap source and destination
        decq    %r11
        jnz     .Lloop

.Ldone:
        vzeroupper
        ret

        .size   jacobi1d, .-jacobi1d

        .section .note.GNU-stack,"",@progbits
