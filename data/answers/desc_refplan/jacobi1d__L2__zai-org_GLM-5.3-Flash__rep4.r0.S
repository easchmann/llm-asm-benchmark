# jacobi1d - 3-point Jacobi stencil on two arrays, both updated in place.
# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# System V AMD64 calling convention:
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Each of the 2*tsteps half-steps reads src (rdx) and writes dst (rcx) for
# the interior points 1..n-2, then the two pointers are swapped:
#   half-step 1: A -> B, half-step 2: B -> A, etc.
# Since the half-step count is even, A and B end where they started.

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function

jacobi1d:
    add     rdi, rdi                /* rdi = 2 * tsteps half-steps        */

    /* ymm2 = {3.0, 3.0, 3.0, 3.0} */
    vbroadcastsd ymm2, [rip + .LC3]

    /* r9 = n - 1 : exclusive end bound for the scalar loop            */
    lea     r9, [rsi - 1]

    /* r8 = 1 + ((n - 2) & -4) : end index of the 4-wide vector part.
       The vector loop covers dst indices 1 .. r8-1; the scalar loop
       covers the remaining dst indices r8 .. n-2.                      */
    mov     r8, rsi
    sub     r8, 2
    and     r8, -4
    lea     r8, [r8 + 1]

.Lhalf:
    /* ---------------- vector part: dst[i..i+3] for i = 1,5,9,... ---- */
    mov     rax, 1
.Lvec:
    cmp     rax, r8
    jae     .Lscal

    /* src[i-1..i+2] + src[i..i+3]                                     */
    vmovupd ymm0, [rdx + 8*rax - 8]
    vmovupd ymm1, [rdx + 8*rax]
    vaddpd  ymm0, ymm0, ymm1
    /* + src[i+1..i+4]                                                 */
    vmovupd ymm1, [rdx + 8*rax + 8]
    vaddpd  ymm0, ymm0, ymm1
    /* / 3.0                                                           */
    vdivpd  ymm0, ymm0, ymm2

    vmovupd [rcx + 8*rax], ymm0

    add     rax, 4
    jmp     .Lvec

    /* ---------------- scalar part: dst[i] for i = r8 .. n-2 --------- */
.Lscal:
    mov     rax, r8
.Lscl:
    cmp     rax, r9
    jae     .Lhalfdone

    vmovsd  xmm0, [rdx + 8*rax - 8]
    vaddsd  xmm0, xmm0, [rdx + 8*rax]
    vaddsd  xmm0, xmm0, [rdx + 8*rax + 8]
    vdivsd  xmm0, xmm0, [rip + .LC3]

    vmovsd  [rcx + 8*rax], xmm0

    inc     rax
    jmp     .Lscl

.Lhalfdone:
    /* swap source and destination pointers, next half-step            */
    xchg    rdx, rcx

    dec     rdi
    jne     .Lhalf

    vzeroupper
    ret
    .size   jacobi1d, .-jacobi1d

    .section .rodata
    .align  8
.LC3:
    .double 3.0
