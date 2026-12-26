/*
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * x86-64 GNU as, AT&T syntax, System V ABI (Linux).
 *
 *   %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
 *
 * Per timestep it performs two full stencil passes (A->B, then B->A),
 * exactly like the reference loops, so B is completely rebuilt before
 * A consumes it.  Only columns/rows 1..n-2 are written; borders stay
 * untouched.  The summation order
 *   ((center + left) + right) + down + up) * 0.2
 * matches the C expression, so results are bitwise identical to the
 * scalar C code.  Interior elements are done with AVX (4 doubles per
 * vector, two independent chains per iteration); what remains (m % 8
 * columns) is finished with a scalar SSE2 tail.  Runtime sizes only --
 * nothing is assumed about n or tsteps.
 */

        .text
        .globl  jacobi2d
        .p2align 4
        .type   jacobi2d, @function

/*
 * JPHASE: one full pass over all n-2 interior rows, src -> dst.
 * Inputs:  %rdx = src base, %rcx = dst base,
 *          %r8 = row stride in bytes (8*n), %r9 = n-2,
 *          %r10 = (n-2)/8, %r11 = (n-2)%8, %ymm6 = 0.2.
 * Clobbers: %rax %rdi %rsi %rbp %rbx %r12 %r14, ymm1-5,7-11.
 */
.macro JPHASE
        leaq    (%rdx,%r8), %rsi        /* %rsi = &src[1][0]           */
        leaq    (%rcx,%r8), %rbp        /* %rbp = &dst[1][0]           */
        movq    %r9, %rdi               /* number of interior rows     */
.Lrow\@:
        movq    %rsi, %r14              /* %r14 = &src[i-1][0] (up)    */
        subq    %r8, %r14
        leaq    (%rsi,%r8), %r12        /* %r12 = &src[i+1][0] (down)  */
        movl    $8, %ebx                /* %rbx = byte offset of col j=1 */

        movq    %r10, %rax              /* 8-column blocks             */
        testq   %rax, %rax
        je      .Ltail\@
        .p2align 4
.Lpair\@:
        /* vector over columns j..j+3 */
        vmovupd (%r14,%rbx), %ymm5      /* up                          */
        vmovupd (%r12,%rbx), %ymm4      /* down                        */
        vmovupd (%rsi,%rbx), %ymm1      /* center                      */
        vmovupd -8(%rsi,%rbx), %ymm2    /* left                        */
        vmovupd 8(%rsi,%rbx), %ymm3     /* right                       */
        /* vector over columns j+4..j+7 */
        vmovupd 32(%r14,%rbx), %ymm11
        vmovupd 32(%r12,%rbx), %ymm10
        vmovupd 32(%rsi,%rbx), %ymm7
        vmovupd 24(%rsi,%rbx), %ymm8
        vmovupd 40(%rsi,%rbx), %ymm9

        vaddpd  %ymm2, %ymm1, %ymm1     /* (c + l)                     */
        vaddpd  %ymm3, %ymm1, %ymm1     /* + r                         */
        vaddpd  %ymm4, %ymm1, %ymm1     /* + down                      */
        vaddpd  %ymm5, %ymm1, %ymm1     /* + up                        */
        vmulpd  %ymm6, %ymm1, %ymm1     /* * 0.2                       */
        vaddpd  %ymm8, %ymm7, %ymm7
        vaddpd  %ymm9, %ymm7, %ymm7
        vaddpd  %ymm10, %ymm7, %ymm7
        vaddpd  %ymm11, %ymm7, %ymm7
        vmulpd  %ymm6, %ymm7, %ymm7

        vmovupd %ymm1, (%rbp,%rbx)
        vmovupd %ymm7, 32(%rbp,%rbx)
        addq    $64, %rbx               /* advance 8 columns           */
        decq    %rax
        jne     .Lpair\@
.Ltail\@:
        movq    %r11, %rax              /* leftover columns (0..7)     */
        testq   %rax, %rax
        je      .Lrowend\@
        .p2align 4
.Lscl\@:
        movsd   (%rsi,%rbx), %xmm1
        addsd   -8(%rsi,%rbx), %xmm1
        addsd   8(%rsi,%rbx), %xmm1
        addsd   (%r12,%rbx), %xmm1
        addsd   (%r14,%rbx), %xmm1
        mulsd   %xmm6, %xmm1
        movsd   %xmm1, (%rbp,%rbx)
        addq    $8, %rbx
        decq    %rax
        jne     .Lscl\@
.Lrowend\@:
        addq    %r8, %rsi               /* next interior row           */
        addq    %r8, %rbp
        decq    %rdi
        jne     .Lrow\@
.endm

jacobi2d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r15              /* set-up / dealloc flag goes here */
        movq    %rsi, %r8
        shlq    $3, %r8                 /* %r8 = row stride in bytes = 8*n */
        leaq    -2(%rsi), %r9           /* %r9 = n-2 (interior size)       */
        movq    %r9, %r10
        shrq    $3, %r10                /* %r10 = number of 8-wide blocks  */
        movq    %r9, %r11
        andq    $7, %r11                /* %r11 = scalar tail length       */

        vbroadcastsd .LC0(%rip), %ymm6  /* ymm6 = 0.2 in every lane        */

        testq   %r15, %r15
        je      .Ldone                  /* tsteps <= 0                     */
        testq   %r9, %r9
        jle     .Ldone                  /* no interior elements            */
.Ltimestep:
        JPHASE                          /* pass 1:  A -> B                 */
        xchgq   %rdx, %rcx
        JPHASE                          /* pass 2:  B -> A                 */
        xchgq   %rdx, %rcx
        decq    %r15
        jne     .Ltimestep
.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   jacobi2d, .-jacobi2d

        .section .rodata
        .p2align 5
.LC0:
        .quad   0x3fc999999999999a      /* IEEE-754 double 0.2 */

        .section .note.GNU-stack,"",@progbits
