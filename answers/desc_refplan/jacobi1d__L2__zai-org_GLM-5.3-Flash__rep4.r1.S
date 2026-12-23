# jacobi1d - 3-point Jacobi stencil on two arrays, both updated in place.
# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# System V AMD64 calling convention:
#   %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
#
# Each of the 2*tsteps half-steps reads src (%rdx) and writes dst (%rcx) for
# the interior points 1..n-2, then the two pointers are swapped:
#   half-step 1: A -> B, half-step 2: B -> A, etc.
# Since the number of half-steps is even, A and B end where they started.

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function

jacobi1d:
    add     %rdi, %rdi                    # /* rdi = 2 * tsteps half-steps   */

    /* %ymm2 = {3.0, 3.0, 3.0, 3.0} */
    vbroadcastsd .LC3(%rip), %ymm2

    /* %r9 = n - 1 : exclusive end bound for the scalar loop            */
    lea     -1(%rsi), %r9

    /* %r8 = 1 + ((n - 2) & -4) : end index of the 4-wide vector part.
       The vector loop covers dst indices 1 .. r8-1; the scalar loop
       covers the remaining dst indices r8 .. n-2. Both are within
       the interior 1 .. n-2, and the highest index read is n-1.        */
    mov     %rsi, %r8
    sub     $2, %r8
    and     $-4, %r8
    lea     1(%r8), %r8

.Lhalf:
    /* ---------------- vector part: dst[i..i+3] for i = 1,5,9,... ---- */
    mov     $1, %rax
.Lvec:
    cmp     %r8, %rax
    jae     .Lscal

    /* src[i-1..i+2] + src[i..i+3]                                     */
    vmovupd -8(%rdx,%rax,8), %ymm0
    vmovupd (%rdx,%rax,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    /* + src[i+1..i+4]                                                 */
    vmovupd 8(%rdx,%rax,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    /* / 3.0                                                           */
    vdivpd  %ymm2, %ymm0, %ymm0

    vmovupd %ymm0, (%rcx,%rax,8)

    add     $4, %rax
    jmp     .Lvec

    /* ---------------- scalar part: dst[i] for i = r8 .. n-2 --------- */
.Lscal:
    mov     %r8, %rax
.Lscl:
    cmp     %r9, %rax
    jae     .Lhalfdone

    vmovsd  -8(%rdx,%rax,8), %xmm0
    vaddsd  (%rdx,%rax,8), %xmm0, %xmm0
    vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0
    vdivsd  .LC3(%rip), %xmm0, %xmm0

    vmovsd  %xmm0, (%rcx,%rax,8)

    inc     %rax
    jmp     .Lscl

.Lhalfdone:
    /* swap source and destination pointers, next half-step            */
    xchg    %rdx, %rcx

    dec     %rdi
    jne     .Lhalf

    vzeroupper
    ret
    .size   jacobi1d, .-jacobi1d

    .section .rodata
    .align  8
.LC3:
    .double 3.0
