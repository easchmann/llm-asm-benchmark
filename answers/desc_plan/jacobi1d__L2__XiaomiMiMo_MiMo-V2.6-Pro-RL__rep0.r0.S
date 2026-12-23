        .text
        .globl  jacobi1d
        .type   jacobi1d, @function
#
# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# System V AMD64: rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# One timestep = two sequential sweeps over the interior indices 1..n-2:
#   sweep 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3
#   sweep 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3
# The two sweeps must not be fused (sweep 2 reads values written by sweep 1).
#
# Registers held across the whole body (all caller-saved, no stack frame):
#   rdi  = tsteps countdown          rdx = A (base)
#   rcx  = B (base)                  r10 = vt = (n-2)>>2   vector iterations
#   r11  = rt = (n-2)&3              ymm5 = broadcast 3.0 (xmm5 = 3.0)
# Per-sweep scratch: r8 = src pointer, r9 = dst pointer, rax = loop counter.
#
jacobi1d:
        subq    $2, %rsi                /* rsi = m = number of interior pts (>=1) */
        movq    %rsi, %r10
        shrq    $2, %r10                /* r10 = vt  = m >> 2                     */
        andq    $3, %rsi
        movq    %rsi, %r11              /* r11 = rt  = m & 3                      */

        movabs  $0x4008000000000000, %rax   /* 3.0 in IEEE-754 double bits        */
        vmovq   %rax, %xmm5
        vbroadcastsd %xmm5, %ymm5       /* ymm5 = [3.0 3.0 3.0 3.0]               */

        testq   %rdi, %rdi              /* top-tested time loop (tsteps >= 1)     */
        jle     .Ldone

.Ltloop:
        /* ---------------- sweep 1 : A -> B ---------------- */
        leaq    8(%rdx), %r8            /* r8 = &A[1] (source)                    */
        leaq    8(%rcx), %r9            /* r9 = &B[1] (destination)               */

        movq    %r10, %rax              /* vector part: vt iterations, 4 lanes    */
        testq   %rax, %rax
        jle     .Ltail1
.Lvec1:
        vmovupd -8(%r8), %ymm0          /* A[i-1 .. i+2]                          */
        vmovupd  0(%r8), %ymm1          /* A[i   .. i+3]                          */
        vmovupd  8(%r8), %ymm2          /* A[i+1 .. i+4]                          */
        vaddpd  %ymm1, %ymm0, %ymm0     /* (A[i-1] + A[i]) + A[i+1]  (same order) */
        vaddpd  %ymm2, %ymm0, %ymm0
        vdivpd  %ymm5, %ymm0, %ymm0     /* exact IEEE divide by 3.0               */
        vmovupd %ymm0, (%r9)            /* B[i .. i+3]                            */
        addq    $32, %r8
        addq    $32, %r9
        decq    %rax
        jnz     .Lvec1

.Ltail1:                                /* scalar tail: rt elements               */
        movq    %r11, %rax
        testq   %rax, %rax
        jle     .Lsweep2
.Lscal1:
        vmovsd  -8(%r8), %xmm0
        vaddsd   0(%r8), %xmm0, %xmm0
        vaddsd   8(%r8), %xmm0, %xmm0
        vdivsd  %xmm5, %xmm0, %xmm0
        vmovsd  %xmm0, (%r9)
        addq    $8, %r8
        addq    $8, %r9
        decq    %rax
        jnz     .Lscal1

.Lsweep2:
        /* ---------------- sweep 2 : B -> A ---------------- */
        leaq    8(%rcx), %r8            /* r8 = &B[1] (source)                    */
        leaq    8(%rdx), %r9            /* r9 = &A[1] (destination)               */

        movq    %r10, %rax
        testq   %rax, %rax
        jle     .Ltail2
.Lvec2:
        vmovupd -8(%r8), %ymm0
        vmovupd  0(%r8), %ymm1
        vmovupd  8(%r8), %ymm2
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vdivpd  %ymm5, %ymm0, %ymm0
        vmovupd %ymm0, (%r9)
        addq    $32, %r8
        addq    $32, %r9
        decq    %rax
        jnz     .Lvec2

.Ltail2:
        movq    %r11, %rax
        testq   %rax, %rax
        jle     .Ltnext
.Lscal2:
        vmovsd  -8(%r8), %xmm0
        vaddsd   0(%r8), %xmm0, %xmm0
        vaddsd   8(%r8), %xmm0, %xmm0
        vdivsd  %xmm5, %xmm0, %xmm0
        vmovsd  %xmm0, (%r9)
        addq    $8, %r8
        addq    $8, %r9
        decq    %rax
        jnz     .Lscal2

.Ltnext:
        decq    %rdi                    /* next timestep                          */
        jnz     .Ltloop

.Ldone:
        ret
        .size   jacobi1d, .-jacobi1d

        .section .note.GNU-stack,"",@progbits
