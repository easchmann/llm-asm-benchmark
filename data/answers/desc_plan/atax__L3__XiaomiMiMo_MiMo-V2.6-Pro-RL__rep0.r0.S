/*
 * atax  --  y = A^T * (A * x)
 *
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp);
 *
 * A : m x n matrix, row major, element (i,j) at A[i*n + j]
 * x : n elements   y : n elements (output only, stored once)
 * tmp: m elements (scratch, fully overwritten before being read)
 *
 * SysV amd64: rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
 *
 * Step sizes used inside the code (S = 8*n = row stride in bytes):
 *   n/4  = S >> 5        number of 4-wide (32 byte) groups
 *   n&3  = (S & 24) >> 3 number of leftover doubles (0..3)
 * bit 4 of S set  <=>  at least 2 leftovers, bit 3 set <=> odd leftover.
 *
 * Every vector instruction is VEX encoded (no AVX<->SSE mixing penalties),
 * all loads/stores are unaligned (only 8-byte alignment may be assumed).
 * No AVX-512, no calls.
 */

        .text
        .globl  atax
        .type   atax, @function
        .p2align 4
atax:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12          /* m                     */
        movq    %rdx, %r13          /* A base                */
        movq    %rcx, %r15          /* x base                */
        movq    %r9,  %r14          /* tmp base              */
        movq    %rsi, %rbx
        shlq    $3,   %rbx          /* S = 8*n (row stride)  */

/* ------------------------------------------------------------------
   pass 1 : tmp[i] = sum_j A[i,j] * x[j] ,  i = 0 .. m-1
   ------------------------------------------------------------------ */
        movq    %r13, %rdx          /* cursor over the current row  */
        movq    %r14, %r9           /* tmp write cursor             */
        movq    %r12, %rdi          /* rows left                    */
        .p2align 4
.Lrow1:
        vxorpd  %ymm0, %ymm0, %ymm0 /* 4-lane accumulator           */
        vxorpd  %xmm2, %xmm2, %xmm2 /* 2-lane tail accumulator      */
        vxorpd  %xmm3, %xmm3, %xmm3 /* 1-lane tail accumulator      */
        movq    %r15, %r11          /* x cursor                     */
        movq    %rbx, %rax
        shrq    $5,   %rax          /* v = n/4 groups               */
        testq   %rax, %rax
        je      .Ltail2
        .p2align 4
.Lvec1:
        vmovupd (%rdx), %ymm1       /* A[i, 4g..4g+3]               */
        vmovupd (%r11), %ymm4       /* x[4g..4g+3]                  */
        vmulpd  %ymm4, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    $32, %rdx
        addq    $32, %r11
        decq    %rax
        jnz     .Lvec1

.Ltail2:
        testq   $16, %rbx           /* (n & 3) >= 2 ?               */
        je      .Ltail1
        vmovupd (%rdx), %xmm1
        vmovupd (%r11), %xmm4
        vmulpd  %xmm4, %xmm1, %xmm1
        vaddpd  %xmm1, %xmm2, %xmm2
        addq    $16, %rdx
        addq    $16, %r11

.Ltail1:
        testq   $8,  %rbx           /* (n & 1) ?                    */
        je      .Lreduce1
        vmovsd  (%rdx), %xmm1
        vmovsd  (%r11), %xmm4
        vmulsd  %xmm4, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm3, %xmm3
        addq    $8, %rdx            /* -> exactly the next row      */
        addq    $8, %r11

.Lreduce1:
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0 /* 2-lane sum                   */
        vaddpd  %xmm2, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0 /* lane 0 = total sum           */
        vaddsd  %xmm3, %xmm0, %xmm0
        vmovsd  %xmm0, (%r9)
        addq    $8, %r9
        decq    %rdi
        jnz     .Lrow1

/* ------------------------------------------------------------------
   pass 2 : y[j] = sum_i A[i,j] * tmp[i] ,  j = 0 .. n-1
   Column blocks are handled outer, rows inner, so every y[j] is
   written exactly once (y is never read) and A is read exactly once.
   ------------------------------------------------------------------ */
        movq    %rbx, %r10
        shrq    $5,   %r10          /* number of 4-column blocks    */
        xorl    %r11d, %r11d        /* column byte offset, = 32*b   */
        testq   %r10, %r10
        je      .Lcoltail2
        .p2align 4
.Lblk:
        vxorpd  %ymm0, %ymm0, %ymm0 /* y[4b..4b+3] accumulator      */
        movq    %r14, %rsi          /* tmp cursor                   */
        movq    %r12, %rdi          /* rows left                    */
        movq    %r13, %rdx
        addq    %r11, %rdx          /* A + 32*b                     */
        .p2align 4
.Lrow2:
        vbroadcastsd (%rsi), %ymm1  /* broadcast tmp[i]             */
        vmovupd (%rdx), %ymm2       /* A[i, 4b..4b+3]               */
        vmulpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    %rbx, %rdx          /* next row, stride S           */
        addq    $8,   %rsi
        decq    %rdi
        jnz     .Lrow2
        vmovupd %ymm0, (%r8,%r11)   /* store once                   */
        addq    $32, %r11
        decq    %r10
        jnz     .Lblk

.Lcoltail2:
        testq   $16, %rbx           /* 2 leftover columns ?         */
        je      .Lcoltail1
        vxorpd  %xmm0, %xmm0, %xmm0
        movq    %r14, %rsi
        movq    %r12, %rdi
        movq    %r13, %rdx
        addq    %r11, %rdx          /* A + V                        */
        .p2align 4
.Lrow2b:
        vmovddup (%rsi), %xmm1      /* tmp[i] in both lanes         */
        vmovupd (%rdx), %xmm2
        vmulpd  %xmm2, %xmm1, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        addq    %rbx, %rdx
        addq    $8,  %rsi
        decq    %rdi
        jnz     .Lrow2b
        vmovupd %xmm0, (%r8,%r11)
        addq    $16, %r11

.Lcoltail1:
        testq   $8, %rbx            /* 1 leftover column ?          */
        je      .Ldone
        vxorpd  %xmm3, %xmm3, %xmm3
        movq    %r14, %rsi
        movq    %r12, %rdi
        movq    %r13, %rdx
        addq    %r11, %rdx          /* A + V (+16)                  */
        .p2align 4
.Lrow2c:
        vmovsd  (%rsi), %xmm1
        vmovsd  (%rdx), %xmm2
        vmulsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm3, %xmm3
        addq    %rbx, %rdx
        addq    $8,  %rsi
        decq    %rdi
        jnz     .Lrow2c
        vmovsd  %xmm3, (%r8,%r11)

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   atax, .-atax

        .section .note.GNU-stack,"",@progbits
