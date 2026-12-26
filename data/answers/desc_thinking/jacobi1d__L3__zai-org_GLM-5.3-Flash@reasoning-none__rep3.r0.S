/*
 * jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * x86-64 System V, GNU as (AT&T syntax). Uses AVX (SSE2 scalar for the tail).
 *
 * One time step:
 *     for i = 1 .. n-2:  B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
 *     for i = 1 .. n-2:  A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
 *
 * A[0], A[n-1], B[0], B[n-1] are never written (fixed boundaries).
 * Interior elements are processed 4 at a time with AVX; the remaining
 * (n-2) % 4 interior elements are done with scalar SSE2 code.
 * Only non-branching, call-free code; all sizes handled at run time.
 */

        .section .rodata
        .align 32
.LCvec3:                                /* { 3.0, 3.0, 3.0, 3.0 } */
        .double 3.0, 3.0, 3.0, 3.0

        .text
        .p2align 4

/*
 * HALFS dst, src : one half step.
 *     dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0    for 1 <= i <= n-2
 *
 * \dst / \src are 64-bit registers holding the destination/source base
 * pointers.  n is read from %rsi.  Clobbers rax, r10, r11, ymm0-2.
 * Requires %ymm15 == broadcast 3.0 (set up once by the caller, preserved).
 */
.macro HALFS dst, src
        mov     \src, %r11              /* source cursor -> element 0        */
        mov     \dst, %rax              /* dest   cursor -> element 0        */
        mov     %rsi, %r10
        sub     $2, %r10                /* m = n - 2 = interior element count */
        jle     9f                      /* paranoia: n <= 2 -> nothing to do  */
        shr     $2, %r10                /* number of full 4-lane blocks       */
        je      3f                      /* no full block -> tail only         */

        /* ---- vector main loop: 4 interior elements per iteration ---- */
1:      vmovupd (%r11), %ymm0           /* src[i-1 .. i+2]                    */
        vmovupd 8(%r11), %ymm1          /* src[i   .. i+3]                    */
        vmovupd 16(%r11), %ymm2         /* src[i+1 .. i+4]                    */
        vaddpd  %ymm1, %ymm0, %ymm0     /* src[i-1] + src[i]   per lane       */
        vaddpd  %ymm2, %ymm0, %ymm0     /* +       src[i+1]   per lane       */
        vdivpd  %ymm15, %ymm0, %ymm0    /* / 3.0  (the average)               */
        vmovupd %ymm0, 8(%rax)          /* dst[i .. i+3]                      */
        add     $32, %r11
        add     $32, %rax
        dec     %r10
        jne     1b

        /* ---- scalar tail: the remaining (n-2) & 3 interior elements ---- */
3:      mov     %rsi, %r10
        sub     $2, %r10
        and     $3, %r10
        je      9f                      /* nothing left                       */
2:      movsd   (%r11), %xmm0           /* src[j-1]                           */
        addsd   8(%r11), %xmm0          /* + src[j]                           */
        addsd   16(%r11), %xmm0         /* + src[j+1]                         */
        divsd   %xmm15, %xmm0           /* / 3.0 (low lane of ymm15)          */
        movsd   %xmm0, 8(%rax)          /* dst[j]                             */
        add     $8, %r11
        add     $8, %rax
        dec     %r10
        jne     2b
9:
.endm

        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:
        /*      %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B          */
        test    %rdi, %rdi
        jle     .Ldone                  /* tsteps <= 0: nothing to do         */
        vmovupd .LCvec3(%rip), %ymm15   /* ymm15 = {3.0, 3.0, 3.0, 3.0}       */
.Ltimestep:
        HALFS   %rcx, %rdx              /* B[j] = avg(A[j-1], A[j], A[j+1])   */
        HALFS   %rdx, %rcx              /* A[j] = avg(B[j-1], B[j], B[j+1])   */
        dec     %rdi
        jne     .Ltimestep
.Ldone:
        vzeroupper
        ret
        .size   jacobi1d, .-jacobi1d
