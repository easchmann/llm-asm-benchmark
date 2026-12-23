/*
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp)
 *
 *   tmp[i] = sum_j A[i*n + j] * x[j]       (0 <= i < m)
 *   y[j]   = sum_i A[i*n + j] * tmp[i]     (0 <= j < n)
 *
 * GNU assembler, AT&T syntax, x86-64 Linux, System V AMD64 ABI.
 *
 * Vectorised with AVX2 (4 doubles per YMM register).  Main loops work on
 * groups of 4 and 8 columns; a VMASKMOVPD pair handles the remaining
 * 1..3 columns so that no scalar code is needed and no out-of-range lane
 * is ever read or written.
 */

        .text
        .globl  atax
        .type   atax, @function
        .p2align 4
atax:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /*
         * register map
         *   rbp = m                      r15 = n
         *   r10 = n4 = n & ~3            r11 = k = n & 3  (tail length)
         *   r9  = A  (base)              r12 = A  (row pointer)
         *   r13 = x  (base)              r8  = y  (base)
         *   rsi = tmp (pointer)          r14 = tmp (element pointer, phase 1)
         *   ymm15 = tail load/store mask
         */
        movq    %rdi, %rbp              /* m  */
        movq    %rsi, %r15              /* n  */
        movq    %r9,  %rsi              /* tmp (base) */
        movq    %rdx, %r9               /* A  (base)  */
        movq    %rcx, %r13              /* x  (base)  */
        movq    %r9,  %r12              /* A  row pointer          */
        movq    %rsi, %r14              /* tmp element pointer     */

        movq    %r15, %r10
        andq    $-4, %r10               /* n4 = n & ~3             */
        movq    %r15, %rax
        andl    $3, %eax                /* k  = n & 3              */
        movl    %eax, %r11d
        shll    $5, %eax                /* byte offset into table  */
        leaq    .Lmasks(%rip), %rdi
        vmovdqu (%rdi,%rax), %ymm15     /* tail mask               */

        /*--------------------------------------------------------------
         * phase 1:  tmp[i] = dot(row i of A, x)
         *------------------------------------------------------------*/
        movq    %rbp, %rbx              /* rows remaining          */
.Lrow:
        vxorpd  %ymm0, %ymm0, %ymm0     /* accumulator 0 */
        vxorpd  %ymm1, %ymm1, %ymm1     /* accumulator 1 */
        movq    %r12, %rdx              /* ptr into row of A */
        movq    %r13, %rcx              /* ptr into x       */
        movq    %r10, %rax              /* n4 left          */
        cmpq    $8, %rax
        jb      .Lrow4

        .p2align 4
.Lrow8:                                 /* 8 columns / iteration */
        vmovupd (%rdx), %ymm2
        vmovupd 32(%rdx), %ymm3
        vmulpd  (%rcx), %ymm2, %ymm2
        vmulpd  32(%rcx), %ymm3, %ymm3
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $64, %rdx
        addq    $64, %rcx
        subq    $8, %rax
        cmpq    $8, %rax
        jae     .Lrow8

.Lrow4:                                 /* one optional group of 4 */
        testq   %rax, %rax
        jz      .Lrowtail
        vmovupd (%rdx), %ymm2
        vmulpd  (%rcx), %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $32, %rdx
        addq    $32, %rcx

.Lrowtail:                              /* 1..3 remaining columns */
        testl   %r11d, %r11d
        jz      .Lrowsum
        vmaskmovpd (%rdx), %ymm15, %ymm2
        vmaskmovpd (%rcx), %ymm15, %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

.Lrowsum:                               /* horizontal reduction */
        vaddpd  %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm2
        vaddpd  %xmm2, %xmm0, %xmm0
        vpermilpd $1, %xmm0, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        vmovsd  %xmm0, (%r14)

        leaq    (%r12,%r15,8), %r12     /* next row of A   */
        addq    $8, %r14                /* next element of tmp */
        subq    $1, %rbx
        jnz     .Lrow

        /*--------------------------------------------------------------
         * phase 2:  y = A^T * tmp   (y is zeroed first)
         *------------------------------------------------------------*/
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %r8, %rdx
        movq    %r10, %rax
        cmpq    $8, %rax
        jb      .Lzero4
.Lzero8:
        vmovupd %ymm0, (%rdx)
        vmovupd %ymm0, 32(%rdx)
        addq    $64, %rdx
        subq    $8, %rax
        cmpq    $8, %rax
        jae     .Lzero8
.Lzero4:
        testq   %rax, %rax
        jz      .Lzerotail
        vmovupd %ymm0, (%rdx)
        addq    $32, %rdx
.Lzerotail:
        testl   %r11d, %r11d
        jz      .Lzerodone
        vmaskmovpd %ymm0, %ymm15, (%rdx)        /* zero the tail lanes */
.Lzerodone:

        movq    %r9, %r12               /* A row pointer           */
        movq    %rbp, %rbx              /* rows remaining          */
.Lcol:
        vbroadcastsd (%rsi), %ymm9      /* broadcast tmp[i]        */
        movq    %r8, %rdx               /* ptr into y              */
        movq    %r12, %rdi              /* ptr into row of A       */
        movq    %r10, %rax
        cmpq    $8, %rax
        jb      .Lcol4

        .p2align 4
.Lcol8:                                 /* 8 columns / iteration */
        vmovupd (%rdx), %ymm0
        vmovupd (%rdi), %ymm1
        vmulpd  %ymm9, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%rdx)
        vmovupd 32(%rdx), %ymm2
        vmovupd 32(%rdi), %ymm3
        vmulpd  %ymm9, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2
        vmovupd %ymm2, 32(%rdx)
        addq    $64, %rdx
        addq    $64, %rdi
        subq    $8, %rax
        cmpq    $8, %rax
        jae     .Lcol8

.Lcol4:                                 /* one optional group of 4 */
        testq   %rax, %rax
        jz      .Lcoltail
        vmovupd (%rdx), %ymm0
        vmovupd (%rdi), %ymm1
        vmulpd  %ymm9, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%rdx)
        addq    $32, %rdx
        addq    $32, %rdi

.Lcoltail:                              /* 1..3 remaining columns */
        testl   %r11d, %r11d
        jz      .Lcolnext
        vmaskmovpd (%rdi), %ymm15, %ymm1
        vmulpd  %ymm9, %ymm1, %ymm1
        vmaskmovpd (%rdx), %ymm15, %ymm0
        vaddpd  %ymm1, %ymm0, %ymm0
        vmaskmovpd %ymm0, %ymm15, (%rdx)

.Lcolnext:
        leaq    (%r12,%r15,8), %r12     /* next row of A   */
        addq    $8, %rsi                /* next element of tmp */
        subq    $1, %rbx
        jnz     .Lcol

        vzeroupper

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   atax, .-atax

        /* tail masks, indexed by n & 3 (each entry is one YMM register) */
        .section .rodata
        .align 32
.Lmasks:
        .quad   0,  0,  0,  0           /* n % 4 == 0 */
        .quad   -1, 0,  0,  0           /* n % 4 == 1 */
        .quad   -1, -1, 0,  0           /* n % 4 == 2 */
        .quad   -1, -1, -1, 0           /* n % 4 == 3 */
