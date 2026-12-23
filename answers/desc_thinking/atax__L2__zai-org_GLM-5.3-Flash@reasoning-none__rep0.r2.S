/*
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp)
 *
 *   y = A^T * (A * x)
 *
 *   Phase 1: tmp[i] = sum_j A[i*n+j] * x[j]            (i = 0 .. m-1)
 *   Phase 2: y[0..n) = 0, then y[j] = sum_i tmp[i] * A[i*n+j]
 *            (accumulated row by row; y's initial contents are undefined)
 *
 * A is m x n row-major (element (i,j) at A[i*n+j]); x and y have n
 * elements, tmp has m elements (scratch for A*x).
 *
 * FIX vs previous attempt: the per-row advance of the walking A pointer
 * added n (the element count) instead of 8*n bytes, so every row after
 * the first was read at wrong (element-misaligned) offsets, forming
 * garbage doubles/NaNs.  The row stride in bytes (8*n) is now kept in
 * %r14 and used for both advances; the walking pointers are rewound
 * before phase 2.
 *
 * The per-row scalar tmp[i] is broadcast with vbroadcastsd (AVX memory
 * form, reads only 8 bytes) into all four lanes of %ymm4.
 *
 * GNU assembler, AT&T syntax, System V AMD64 (Linux).  No calls, AVX only.
 */

        .text
        .globl  atax
        .type   atax, @function
        .p2align 4
atax:
        /* %rdi=m  %rsi=n  %rdx=A  %rcx=x  %r8=y  %r9=tmp */
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %r12             /* m                                     */
        mov     %rsi, %r13             /* n (element count)                     */
        mov     %rsi, %r14
        shl     $3,   %r14             /* row stride in bytes = 8*n             */
        mov     %rdx, %rbp             /* A base                                */
        mov     %rbp, %rbx             /* walking row base of A                 */
        mov     %r8,  %r15             /* y                                     */
        /* %r9 = tmp pointer (starts at tmp[0]) ; %rcx = x                    */
        mov     %r12, %rdi             /* row counter = m                       */

/* ---------------- phase 1: tmp[i] = sum_j A[i][j] * x[j] ----------------- */
.Lp1_row:
        vxorpd  %ymm0, %ymm0, %ymm0   /* 4-wide accumulator                    */
        mov     %rbx, %r10            /* &A[i][0]                              */
        mov     %rcx, %r11            /* &x[0]                                 */
        mov     %r13, %rax
        and     $-4,  %rax            /* floor(n,4) vector elements            */
        mov     %rax, %rdx            /* vector/scalar boundary (element idx)  */
        xor     %eax, %eax            /* j = 0                                 */
.Lp1_v:
        cmp     %rdx, %rax
        jae     .Lp1_t
        vmovupd (%r10,%rax,8), %ymm1
        vmulpd  (%r11,%rax,8), %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        add     $4,   %rax
        jmp     .Lp1_v
.Lp1_t:                               /* scalar tail: n % 4 elements           */
        cmp     %r13, %rax
        jae     .Lp1_hs
        vmovsd  (%r10,%rax,8), %xmm1
        vmulsd  (%r11,%rax,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        inc     %rax
        jmp     .Lp1_t
.Lp1_hs:                              /* horizontal sum %ymm0 -> tmp[i]        */
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0   /* {a0+a2, a1+a3}                        */
        vunpckhpd %xmm0, %xmm0, %xmm1 /* {a1+a3, a1+a3}                        */
        vaddsd  %xmm1, %xmm0, %xmm0   /* total in low lane                     */
        vmovsd  %xmm0, (%r9)
        add     $8,   %r9             /* next tmp slot                         */
        add     %r14, %rbx            /* advance one row: 8*n BYTES (fixed)    */
        dec     %rdi
        jnz     .Lp1_row

/* ---------------- phase 2: y[j] = sum_i tmp[i] * A[i][j] ------------------ */
        mov     %r12, %rax
        shl     $3,   %rax
        sub     %rax, %r9             /* r9 back to tmp[0] (subtract 8*m)      */
        mov     %rbp, %rbx            /* rbx back to &A[0][0]                  */
        mov     %r12, %rdi            /* row counter = m                       */

        /* zero y[0..n) first (its initial contents are undefined)           */
        vxorpd  %ymm0, %ymm0, %ymm0
        mov     %r15, %r10            /* &y[0]                                 */
        mov     %r13, %rax
        and     $-4,  %rax
        mov     %rax, %rdx
        xor     %eax, %eax
.Lz_v:
        cmp     %rdx, %rax
        jae     .Lz_t
        vmovupd %ymm0, (%r10,%rax,8)
        add     $4,   %rax
        jmp     .Lz_v
.Lz_t:
        cmp     %r13, %rax
        jae     .Lz_done
        vxorps  %xmm1, %xmm1, %xmm1
.Lz_s:
        vmovsd  %xmm1, (%r10,%rax,8)
        inc     %rax
        cmp     %r13, %rax
        jb      .Lz_s
.Lz_done:

        mov     %r15, %r11            /* &y[0] (constant across rows)          */
.Lp2_row:
        mov     %rbx, %r10            /* &A[i][0]                              */
        vbroadcastsd (%r9), %ymm4     /* all four lanes = tmp[i]               */
        mov     %r13, %rax
        and     $-4,  %rax
        mov     %rax, %rdx
        xor     %eax, %eax
.Lp2_v:
        cmp     %rdx, %rax
        jae     .Lp2_t
        vmovupd (%r10,%rax,8), %ymm1  /* A[i][j..j+3]                          */
        vmulpd  %ymm4, %ymm1, %ymm1   /* * tmp[i]                              */
        vaddpd  (%r11,%rax,8), %ymm1, %ymm2
        vmovupd %ymm2, (%r11,%rax,8)  /* y[j..j+3] += product                  */
        add     $4,   %rax
        jmp     .Lp2_v
.Lp2_t:
        cmp     %r13, %rax
        jae     .Lp2_next
        vmovsd  (%r10,%rax,8), %xmm1
        vmulsd  %xmm4, %xmm1, %xmm1   /* low lane of %ymm4 = tmp[i]            */
        vaddsd  (%r11,%rax,8), %xmm1, %xmm2
        vmovsd  %xmm2, (%r11,%rax,8)
        inc     %rax
        jmp     .Lp2_t
.Lp2_next:
        add     $8,   %r9             /* next tmp element                      */
        add     %r14, %rbx            /* advance one row: 8*n BYTES (fixed)    */
        dec     %rdi
        jnz     .Lp2_row

        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   atax, .-atax
        .section .note.GNU-stack,"",@progbits
