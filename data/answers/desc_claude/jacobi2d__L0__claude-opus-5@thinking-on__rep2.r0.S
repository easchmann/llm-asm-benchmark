/* jacobi2d: 2D Jacobi stencil, x86-64 System V, AVX/AVX2
 *
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 */

        .section .rodata
        .align 8
.Lc02:  .quad   0x3FC999999999999A      /* 0.2 */

        .text
        .globl  jacobi2d
        .type   jacobi2d, @function
        .align  16
jacobi2d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        testq   %rdi, %rdi              /* tsteps <= 0 -> nothing */
        jle     .Ldone

        movq    %rsi, %r10
        shlq    $3, %r10                /* r10 = stride in bytes = n*8 */

        leaq    -2(%rsi), %r15          /* r15 = n-2 = number of interior rows */
        testq   %r15, %r15
        jle     .Ldone                  /* n < 3 -> nothing to do */

        /* vlimit = 8 + 8*(m & ~3)   (byte offset where vector part ends) */
        movq    %r15, %rbx
        andq    $-4, %rbx
        shlq    $3, %rbx
        addq    $8, %rbx                /* rbx = vlimit */

        /* elimit = 8 + 8*m          (byte offset one past last interior elem) */
        movq    %r15, %r11
        shlq    $3, %r11
        addq    $8, %r11                /* r11 = elimit */

        vbroadcastsd .Lc02(%rip), %ymm15

        .align  16
.Ltloop:
        /* ---- phase 0: read A (rdx), write B (rcx) ---- */
        leaq    (%rdx,%r10), %r13       /* p = A + 1*stride */
        leaq    (%rcx,%r10), %r14       /* q = B + 1*stride */
        xorl    %ebp, %ebp
        jmp     .Lsweep

        .align  16
.Lphase1:
        /* ---- phase 1: read B (rcx), write A (rdx) ---- */
        leaq    (%rcx,%r10), %r13
        leaq    (%rdx,%r10), %r14
        movl    $1, %ebp

.Lsweep:
        movq    %r15, %r12              /* rows remaining */

        .align  16
.Lrow:
        leaq    (%r13,%r10), %r9        /* row i+1 */
        movq    %r13, %r8
        subq    %r10, %r8               /* row i-1 */

        movq    $8, %rax                /* byte offset of j = 1 */
        cmpq    %rbx, %rax
        jae     .Lrem

        .align  16
.Lvec:
        vmovupd (%r13,%rax), %ymm0              /* center            */
        vaddpd  -8(%r13,%rax), %ymm0, %ymm0     /* + left            */
        vaddpd  8(%r13,%rax), %ymm0, %ymm0      /* + right           */
        vaddpd  (%r9,%rax), %ymm0, %ymm0        /* + row i+1         */
        vaddpd  (%r8,%rax), %ymm0, %ymm0        /* + row i-1         */
        vmulpd  %ymm15, %ymm0, %ymm0            /* * 0.2             */
        vmovupd %ymm0, (%r14,%rax)
        addq    $32, %rax
        cmpq    %rbx, %rax
        jb      .Lvec

.Lrem:
        cmpq    %r11, %rax
        jae     .Lrowend

        .align  16
.Lrems:
        vmovsd  (%r13,%rax), %xmm0
        vaddsd  -8(%r13,%rax), %xmm0, %xmm0
        vaddsd  8(%r13,%rax), %xmm0, %xmm0
        vaddsd  (%r9,%rax), %xmm0, %xmm0
        vaddsd  (%r8,%rax), %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%r14,%rax)
        addq    $8, %rax
        cmpq    %r11, %rax
        jb      .Lrems

.Lrowend:
        addq    %r10, %r13
        addq    %r10, %r14
        decq    %r12
        jnz     .Lrow

        testl   %ebp, %ebp
        je      .Lphase1

        decq    %rdi
        jnz     .Ltloop

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   jacobi2d, .-jacobi2d
        .section .note.GNU-stack,"",@progbits
