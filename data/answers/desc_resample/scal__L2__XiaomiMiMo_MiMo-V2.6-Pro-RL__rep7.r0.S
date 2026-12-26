/*
 *  void scal(long n, double a, double *x);
 *
 *  x[i] = a * x[i]   for i = 0 .. n-1
 *
 *  System V AMD64:  n -> %rdi,  a -> %xmm0,  x -> %rdx
 *  GNU assembler, AT&T syntax.
 */

        .text
        .globl  scal
        .type   scal, @function
        .p2align 4
scal:
        /* ---- broadcast a into all 4 lanes of %ymm0 --------------------- */
        subq    $8, %rsp
        vmovsd  %xmm0, (%rsp)          /* spill scalar a                   */
        vbroadcastsd (%rsp), %ymm0     /* %ymm0 = a a a a                 */
        addq    $8, %rsp

        testq   %rdi, %rdi
        jle     .Lfinish                /* n <= 0: nothing to do           */

        movq    %rdx, %rcx              /* cursor over x                   */
        movq    %rdi, %r8
        shrq    $3, %r8                 /* number of 8-element blocks      */
        movq    %rdi, %r9
        andq    $7, %r9                 /* remaining elements (0..7)       */

        testq   %r8, %r8
        je      .Lcheck4

        .p2align 4
.Lv8:                                   /* process 8 doubles per step      */
        vmovupd (%rcx), %ymm1
        vmovupd 32(%rcx), %ymm2
        vmulpd  %ymm0, %ymm1, %ymm1
        vmulpd  %ymm0, %ymm2, %ymm2
        vmovupd %ymm1, (%rcx)
        vmovupd %ymm2, 32(%rcx)
        addq    $64, %rcx
        decq    %r8
        jne     .Lv8

.Lcheck4:
        cmpq    $4, %r9
        jb      .Lscalar                /* fewer than 4 elements left      */
        vmovupd (%rcx), %ymm1           /* one 4-element block             */
        vmulpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%rcx)
        addq    $32, %rcx
        subq    $4, %r9

        .p2align 4
.Lscalar:                               /* leftover 0..3 elements          */
        testq   %r9, %r9
        je      .Lfinish
.Lsloop:
        vmulsd  (%rcx), %xmm0, %xmm1    /* low lane of %xmm0 still holds a */
        vmovsd  %xmm1, (%rcx)
        addq    $8, %rcx
        decq    %r9
        jne     .Lsloop

.Lfinish:
        vzeroupper
        ret

        .size   scal, .-scal

        .section .note.GNU-stack,"",@progbits
