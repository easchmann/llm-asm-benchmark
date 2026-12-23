/*
 * void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 * x86-64, System V ABI, GNU as (AT&T syntax).
 *
 * Algorithm (per iteration t):
 *     for i = 1 .. n-2:  B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
 *     for i = 1 .. n-2:  A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
 * The boundary elements 0 and n-1 of both arrays are never written.
 *
 * Implementation notes:
 *   - 2*tsteps "half sweeps" are executed; between two half sweeps the roles
 *     of source and destination array are exchanged (registers %r9 / %r10).
 *   - One half sweep vectorises over the interior with 4 doubles per AVX
 *     register: the three consecutive values src[i-1], src[i], src[i+1] are
 *     obtained from three unaligned loads of 4 doubles each at byte offsets
 *     0, 8 and 16 of the current source position.
 *   - Every element is divided (not multiplied by 1/3) so the result is the
 *     IEEE "sum / 3.0" exactly as written in the specification.
 */

        .file   "jacobi1d.S"

        .text
        .p2align 5
        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:
        /* ---------- arguments ------------------------------------ */
        /* %rdi = tsteps   %rsi = n   %rdx = A   %rcx = B            */

        pushq   %rbx
        pushq   %r15

        cmpq    $3, %rsi                 /* defensive: need n >= 3   */
        jb      .Ldone

        leaq    (%rdi,%rdi), %r15        /* half sweeps = 2*tsteps   */
        testq   %r15, %r15
        jz      .Ldone

        movq    %rsi, %r8                /* n                        */
        movq    %rdx, %r9                /* source array             */
        movq    %rcx, %r10               /* destination array        */
        vbroadcastsd .Lthree(%rip), %ymm3   /* 3.0 in all 4 lanes    */

        /* ---------- one half sweep -------------------------------- */
        .p2align 4
.Lsweep:
        leaq    -2(%r8), %rdx            /* m = n-2 interior elems   */
        movq    %rdx, %rsi
        andq    $3, %rsi                 /* scalar tail: 0..3 elems  */
        shrq    $2, %rdx                 /* vector chunks            */

        movq    %r9, %rbx                /* walks src[i-1]           */
        leaq    8(%r10), %rax            /* walks dst[i]             */
        movq    %rdx, %rcx
        testq   %rcx, %rcx
        jz      .Lscalar

        .p2align 4
.Lvecloop:
        vmovupd  (%rbx),  %ymm0          /* src[i-1 .. i+2]          */
        vaddpd   8(%rbx),  %ymm0, %ymm0  /* + src[i .. i+3]          */
        vaddpd   16(%rbx), %ymm0, %ymm0  /* + src[i+1 .. i+4]        */
        vdivpd   %ymm3, %ymm0, %ymm0     /* / 3.0                    */
        vmovupd  %ymm0,  (%rax)          /* dst[i .. i+3]            */
        addq     $32, %rbx
        addq     $32, %rax
        decq     %rcx
        jnz      .Lvecloop

        /* ---------- scalar tail (1..3 elements) ------------------- */
.Lscalar:
        testq   %rsi, %rsi
        jz      .Lsweepend
.Lscloop:
        vmovsd   (%rbx),  %xmm0
        vaddsd   8(%rbx),  %xmm0, %xmm0
        vaddsd   16(%rbx), %xmm0, %xmm0
        vdivsd   %xmm3, %xmm0, %xmm0      /* / 3.0                    */
        vmovsd   %xmm0,  (%rax)
        addq     $8, %rbx
        addq     $8, %rax
        decq     %rsi
        jnz      .Lscloop

.Lsweepend:
        xchgq   %r9, %r10                /* swap source/destination  */
        decq    %r15
        jnz     .Lsweep

        /* ---------- epilogue ------------------------------------- */
.Ldone:
        vzeroupper
        popq    %r15
        popq    %rbx
        ret
        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .balign 8
.Lthree:
        .double 3.0

        .section .note.GNU-stack,"",@progbits
