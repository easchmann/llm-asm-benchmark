/*
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Strategy: run 2*tsteps half-steps.  In each half-step the interior
 * elements 1..n-2 of the destination array are computed from the source
 * array; afterwards the source/destination pointers are swapped.  The
 * first half-step therefore goes A -> B and the second B -> A, exactly
 * like the two inner loops of the C code.  After an even number of
 * half-steps the pointers are back to (A, B) when the function returns.
 *
 * Register use (all caller-saved, nothing is pushed):
 *   rdi  remaining half-steps
 *   rdx  source pointer
 *   rcx  destination pointer
 *   rax  index i
 *   r8   end of vector part: 1 + ((n-2) & -4)
 *   r9   end of interior:    n - 1
 *   ymm2 four copies of 3.0 (xmm2 is the scalar 3.0)
 */

    .text
    .p2align 4
    .globl  jacobi1d
    .type   jacobi1d, @function
jacobi1d:
    addq    %rdi, %rdi              # half-steps = 2 * tsteps

    leaq    -2(%rsi), %r8           # r8 = n - 2 (number of interior elements)
    andq    $-4, %r8
    addq    $1, %r8                 # r8 = 1 + ((n-2) & -4): vector loop bound
    leaq    -1(%rsi), %r9           # r9 = n - 1: interior end (exclusive)

    vbroadcastsd .LC3(%rip), %ymm2  # 3.0 in all four lanes

    .p2align 4
.Lhalfstep:
    movq    $1, %rax                # i = 1

    /* Vector part: four elements per iteration.
       Reads src[i-1..i+2], src[i..i+3] and src[i+1..i+4]; the highest
       index touched is r8-4+2 = r8-2 <= n-1, so it never reads past
       the boundary.  Elements 0 and n-1 are never written. */
    .p2align 4
.Lvec:
    cmpq    %r8, %rax
    jge     .Lscalar
    vmovupd -8(%rdx,%rax,8), %ymm0  # src[i-1 .. i+2]
    vaddpd  (%rdx,%rax,8), %ymm0, %ymm0     # + src[i .. i+3]
    vaddpd  8(%rdx,%rax,8), %ymm0, %ymm0    # + src[i+1 .. i+4]
    vdivpd  %ymm2, %ymm0, %ymm0             # / 3.0
    vmovupd %ymm0, (%rcx,%rax,8)    # dst[i .. i+3]
    addq    $4, %rax
    jmp     .Lvec

    /* Scalar remainder, identical arithmetic to the vector part. */
    .p2align 4
.Lscalar:
    cmpq    %r9, %rax
    jge     .Lswap
    vmovsd  -8(%rdx,%rax,8), %xmm0  # src[i-1]
    vaddsd  (%rdx,%rax,8), %xmm0, %xmm0     # + src[i]
    vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0    # + src[i+1]
    vdivsd  %xmm2, %xmm0, %xmm0             # / 3.0
    vmovsd  %xmm0, (%rcx,%rax,8)    # dst[i]
    addq    $1, %rax
    jmp     .Lscalar

.Lswap:
    xchgq   %rdx, %rcx              # destination becomes next source
    subq    $1, %rdi
    jne     .Lhalfstep

    vzeroupper
    ret
    .size   jacobi1d, .-jacobi1d

    .section .rodata.cst8,"aM",@progbits,8
    .align 8
.LC3:
    .double 3.0

    .section .note.GNU-stack,"",@progbits
