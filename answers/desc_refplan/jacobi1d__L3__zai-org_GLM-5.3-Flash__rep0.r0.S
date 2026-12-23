/*
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64: tsteps -> %rdi, n -> %rsi, A -> %rdx, B -> %rcx.
 *
 * Each time step is split into two half-steps: the first computes
 * B[1..n-2] from A, the second computes A[1..n-2] from B.  The source
 * and destination pointers are swapped between half-steps, so after an
 * even number of half-steps the pointers are back to their original
 * roles.  Elements 0 and n-1 of both arrays are never written.
 */

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function
jacobi1d:
    /* # %rdi = tsteps, %rsi = n, %rdx = A (source), %rcx = B (dest) */
    add     %rdi, %rdi              # number of half-steps: 2 * tsteps
    lea     -2(%rsi), %r8
    and     $-4, %r8
    lea     1(%r8), %r8             # %r8 = 1 + ((n-2) & ~3): one past the
                                    #        last index handled by the
                                    #        vector loop
    lea     -1(%rsi), %r9           # %r9 = n - 1: one past the last
                                    #       interior index
    vmovups .Lthree(%rip), %ymm2    # broadcast 3.0 (also low lane for scalar)

.Lhalf_step:
    mov     $1, %eax                # interior indices start at 1

.Lvec:
    cmp     %r8, %rax
    jae     .Lscalar
    vmovups (%rdx,%rax,8), %ymm1    # src[i   .. i+3]
    vmovups -8(%rdx,%rax,8), %ymm0  # src[i-1 .. i+2]
    vaddpd  %ymm1, %ymm0, %ymm0     # (src[i-1..i+2] + src[i..i+3])
    vmovups 8(%rdx,%rax,8), %ymm1   # src[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm0     # + src[i+1..i+4]
    vdivpd  %ymm2, %ymm0, %ymm0     # / 3.0 (per lane, same order as scalar)
    vmovups %ymm0, (%rcx,%rax,8)    # dst[i   .. i+3]
    add     $4, %rax
    jmp     .Lvec

.Lscalar:
    cmp     %r9, %rax
    jae     .Lswap
    movsd   -8(%rdx,%rax,8), %xmm1  # src[i-1]
    movsd   (%rdx,%rax,8), %xmm0    # src[i]
    addsd   %xmm0, %xmm1
    movsd   8(%rdx,%rax,8), %xmm0   # src[i+1]
    addsd   %xmm0, %xmm1
    vdivsd  %xmm2, %xmm1, %xmm1     # / 3.0
    movsd   %xmm1, (%rcx,%rax,8)    # dst[i]
    inc     %rax
    jmp     .Lscalar

.Lswap:
    xchg    %rdx, %rcx              # swap source and destination
    dec     %rdi
    jnz     .Lhalf_step

    vzeroupper
    ret
    .size   jacobi1d, .-jacobi1d

    .section .rodata
    .align 32
.Lthree:
    .double 3.0, 3.0, 3.0, 3.0
