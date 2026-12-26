/*
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp)
 *
 *   y = A^T * (A * x)
 *
 *   Phase 1: tmp[i] = sum_j A[i*n+j] * x[j]         (i = 0 .. m-1)
 *   Phase 2: y[0..n) = 0, then y[j] += tmp[i] * A[i*n+j] row by row
 *
 * A is m x n row-major (element (i,j) at A[i*n+j]); x and y have n
 * elements, tmp holds A*x (scratch, length m).
 *
 * BUG FIX vs previous attempt: the scalar tail of the phase-1 dot product
 * was accumulated with `vaddsd ..., %xmm0, %xmm0`, i.e. into the low half
 * of the very %ymm0 register that still held lanes 2/3 of the 4-wide
 * vector accumulator.  Any VEX-128 instruction with an xmm destination
 * zeroes bits 255:128 of the containing YMM register, so the following
 * `vextractf128 $1, %ymm0, ...` then returned {0,0} instead of lanes 2/3:
 * every tmp[i] lost its j%4==2 and j%4==3 terms, breaking all y[] (and
 * exactly the sizes with n%4==0 kept working, hence "1x1 pass").  The tail
 * is now accumulated in a separate register %xmm2, and %ymm0 is fully
 * reduced (extract -> add -> merge tail -> unpckhpd -> add) untouched.
 *
 * GNU assembler, AT&T syntax, System V AMD64 (Linux).  No calls;
 * pure AVX1 instructions (AVX2 not required anymore: the register-source
 * vbroadcastsd form is AVX1).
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

        mov     %rdi, %r12             /* m                                  */
        mov     %rsi, %r13             /* n (element count)                  */
        mov     %rsi, %r14
        shl     $3,   %r14             /* row stride in bytes = 8*n          */
        mov     %rdx, %rbp             /* A base                             */
        mov     %rbp, %rbx             /* walking row base of A              */
        mov     %r8,  %r15             /* y                                  */
        /* %r9 = tmp (starts at tmp[0]) ; %rcx = x                            */
        mov     %r12, %rdi             /* row counter = m                    */

/* ---------------- phase 1: tmp[i] = sum_j A[i][j] * x[j] ----------------- */
.Lp1_row:
        vxorpd  %ymm0, %ymm0, %ymm0   /* 4-wide accumulator                 */
        vxorpd  %xmm2, %xmm2, %xmm2   /* scalar tail accumulator (FIX)      */
        mov     %rbx, %r10            /* &A[i][0]                           */
        mov     %rcx, %r11            /* &x[0]                              */
        mov     %r13, %rax
        and     $-4,  %rax
        mov     %rax, %rdx            /* vector/scalar boundary (elem idx)  */
        xor     %eax, %eax            /* j = 0                              */
.Lp1_v:
        cmp     %rdx, %rax
        jae     .Lp1_t
        vmovupd (%r10,%rax,8), %ymm1
        vmulpd  (%r11,%rax,8), %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        add     $4,   %rax
        jmp     .Lp1_v
.Lp1_t:                               /* scalar tail: n % 4 elements        */
        cmp     %r13, %rax
        jae     .Lp1_red
        vmovsd  (%r10,%rax,8), %xmm1
        vmulsd  (%r11,%rax,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm2, %xmm2   /* into %xmm2, NOT %xmm0 (FIX)        */
        inc     %rax
        jmp     .Lp1_t
.Lp1_red:                             /* horizontal sum: %ymm0 -> tmp[i]    */
        vextractf128 $1, %ymm0, %xmm1 /* {s2, s3} (upper half intact now)   */
        vaddpd  %xmm1, %xmm0, %xmm0   /* {s0+s2, s1+s3}                     */
        vaddsd  %xmm2, %xmm0, %xmm0   /* merge scalar tail into low lane    */
        vunpckhpd %xmm0, %xmm0, %xmm1 /* {s1+s3, s1+s3}                     */
        vaddsd  %xmm1, %xmm0, %xmm0   /* total in low lane                  */
        vmovsd  %xmm0, (%r9)
        add     $8,   %r9             /* next tmp slot                      */
        add     %r14, %rbx            /* advance one row: 8*n bytes         */
        dec     %rdi
        jnz     .Lp1_row

/* ---------------- phase 2: y[j] = sum_i tmp[i] * A[i][j] ------------------ */
        mov     %r12, %rax
        shl     $3,   %rax
        sub     %rax, %r9             /* r9 back to tmp[0] (subtract 8*m)   */
        mov     %rbp, %rbx            /* rbx back to &A[0][0]               */
        mov     %r12, %rdi            /* row counter = m                    */

        /* y's initial contents are undefined: zero y[0..n) first            */
        vxorpd  %ymm0, %ymm0, %ymm0
        mov     %r15, %r10            /* &y[0]                              */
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
        vxorpd  %xmm1, %xmm1, %xmm1
.Lz_s:
        vmovsd  %xmm1, (%r10,%rax,8)
        inc     %rax
        cmp     %r13, %rax
        jb      .Lz_s
.Lz_done:

        mov     %r15, %r11            /* &y[0] (constant across rows)       */
.Lp2_row:
        mov     %rbx, %r10            /* &A[i][0]                           */
        vmovsd  (%r9), %xmm4          /* tmp[i]                             */
        vbroadcastsd %xmm4, %ymm4     /* all lanes = tmp[i] (AVX1 form)     */
        mov     %r13, %rax
        and     $-4,  %rax
        mov     %rax, %rdx
        xor     %eax, %eax
.Lp2_v:
        cmp     %rdx, %rax
        jae     .Lp2_t
        vmovupd (%r10,%rax,8), %ymm1  /* A[i][j..j+3]                       */
        vmulpd  %ymm4, %ymm1, %ymm1   /* * tmp[i]                           */
        vaddpd  (%r11,%rax,8), %ymm1, %ymm2
        vmovupd %ymm2, (%r11,%rax,8)  /* y[j..j+3] += product               */
        add     $4,   %rax
        jmp     .Lp2_v
.Lp2_t:
        cmp     %r13, %rax
        jae     .Lp2_next
        vmovsd  (%r10,%rax,8), %xmm1
        vmulsd  %xmm4, %xmm1, %xmm1   /* low lane of %xmm4 = tmp[i]         */
        vaddsd  (%r11,%rax,8), %xmm1, %xmm2
        vmovsd  %xmm2, (%r11,%rax,8)
        inc     %rax
        jmp     .Lp2_t
.Lp2_next:
        add     $8,   %r9             /* next tmp element                   */
        add     %r14, %rbx            /* advance one row: 8*n bytes         */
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
