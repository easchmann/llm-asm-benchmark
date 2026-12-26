/* =====================================================================
 * spmv():  y = A * x ,  A given in CSR format
 *
 *   void spmv(long nrows, long ncols,
 *             const long *rowptr, const long *col, const double *val,
 *             const double *x, double *y);
 *
 * System V AMD64:  rdi=nrows, rsi=ncols, rdx=rowptr, rcx=col,
 *                  r8=val, r9=x,  y = 8(%rsp)
 *
 * Strategy, per row i:
 *   - rows with >= 8 nonzeros:  the main part is processed 8 elements per
 *     iteration with AVX2 gathers (4-wide) into two ymm accumulators,
 *     the remaining < 8 elements are summed scalar afterwards;
 *   - shorter rows: pure scalar loop;
 *   - the row sum is finished by a horizontal reduction of the 4 lanes
 *     of each accumulator plus the scalar tail.
 *   - empty rows store exactly +0.0
 *
 * Register allocation (only caller-saved registers are used, no calls):
 *   rdi rows left | rdx rowptr cursor | rcx col base | r8 val base
 *   r9  x base    | r11 y cursor      | rax k (index) | r10 row end
 *   rsi scratch   | ymm0/ymm1 accumulators | xmm10 scalar tail
 * ===================================================================== */

        .text
        .p2align 4
        .globl  spmv
        .type   spmv, @function
spmv:
        movq    8(%rsp), %r11           /* r11 = y                    */

        testq   %rdi, %rdi
        jle     .Lreturn

        .p2align 4
.LrowLoop:
        movq    (%rdx), %rax            /* k    = rowptr[i]           */
        movq    8(%rdx), %r10           /* e    = rowptr[i+1]         */
        addq    $8, %rdx                /* rowptr++                   */
        cmpq    %r10, %rax
        jge     .LzeroRow               /* empty row -> y[i] = 0.0    */

        movq    %r10, %rsi
        subq    %rax, %rsi              /* n = e - k                  */
        cmpq    $8, %rsi
        jb      .LshortRow              /* n < 8 : scalar loop only   */

        /* ---------- vector phase: 8 nonzeros per iteration ---------- */
        vpxor   %ymm0, %ymm0, %ymm0
        vpxor   %ymm1, %ymm1, %ymm1
        leaq    -8(%r10), %rsi          /* largest k starting a block */
.LvecLoop:
        vmovdqu (%rcx,%rax,8),   %ymm2  /* col[k .. k+3]              */
        vmovdqu 32(%rcx,%rax,8), %ymm3  /* col[k+4 .. k+7]            */
        vmovdqu (%r8,%rax,8),    %ymm4  /* val[k .. k+3]              */
        vmovdqu 32(%r8,%rax,8),  %ymm5  /* val[k+4 .. k+7]            */
        addq    $8, %rax

        vpcmpeqd   %ymm6, %ymm6, %ymm6              /* all-ones mask  */
        vgatherqpd %ymm6, (%r9,%ymm2,8), %ymm7      /* x[col[.. ]]    */
        vmulpd     %ymm7, %ymm4, %ymm4
        vaddpd     %ymm4, %ymm0, %ymm0

        vpcmpeqd   %ymm6, %ymm6, %ymm6              /* mask is cleared */
        vgatherqpd %ymm6, (%r9,%ymm3,8), %ymm7
        vmulpd     %ymm7, %ymm5, %ymm5
        vaddpd     %ymm5, %ymm1, %ymm1

        cmpq    %rsi, %rax
        jle     .LvecLoop

        jmp     .Ltail

        .p2align 4
.LshortRow:
        vpxor   %ymm0, %ymm0, %ymm0
        vpxor   %ymm1, %ymm1, %ymm1

.Ltail:                                 /* ---------- scalar part ---------- */
        vpxor   %xmm10, %xmm10, %xmm10
.LtailLoop:
        vmovsd  (%r8,%rax,8), %xmm11            /* val[k]               */
        movq    (%rcx,%rax,8), %rsi             /* col[k]               */
        vmulsd  (%r9,%rsi,8), %xmm11, %xmm11    /* val[k] * x[col[k]]   */
        vaddsd  %xmm11, %xmm10, %xmm10
        addq    $1, %rax
        cmpq    %r10, %rax
        jl      .LtailLoop

        /* ---------- horizontal reduction ---------- */
        vaddpd      %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd      %xmm1, %xmm0, %xmm0
        vpermilpd   $1, %xmm0, %xmm1
        vaddsd      %xmm1, %xmm0, %xmm0
        vaddsd      %xmm10, %xmm0, %xmm0
        jmp     .Lstore

.LzeroRow:
        vpxor   %xmm0, %xmm0, %xmm0

.Lstore:
        vmovsd  %xmm0, (%r11)           /* y[i] = s                   */
        addq    $8, %r11                /* y++                        */
        subq    $1, %rdi                /* nrows--                    */
        jnz     .LrowLoop

.Lreturn:
        vzeroupper
        ret

        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
