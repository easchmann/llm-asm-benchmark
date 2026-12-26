/*
 *  long lu(long n, double *A, long *ipiv);
 *
 *  In-place P A = L U with partial pivoting (L unit lower triangular,
 *  U upper triangular), row-major storage:  A(i,j) == A[i*n + j].
 *
 *  System V AMD64:   n in %rdi,  A in %rsi,  ipiv in %rdx,  result in %rax.
 *  Calls no other function.  Uses SSE2 / AVX / AVX2 only.
 *
 *  Algorithm:  for k = 0 .. n-1
 *      p = smallest i >= k with |A(i,k)| = max_{i' >= k} |A(i',k)|
 *      ipiv[k] = p
 *      if that maximal value is 0:  remember k+1 (first occurrence only),
 *                                   leave the column alone, go on with k+1
 *      else swap rows k and p (all n columns), then
 *              m = A(i,k)/A(k,k);  A(i,k) = m;
 *              A(i,j) = A(i,j) - m*A(k,j)      for i,j > k
 *
 *  The result is k+1 of the first zero pivot, or 0 if there is none.
 *
 *  Registers:
 *      %r13 = n (fixed)         %rbx  = 8*n (row stride)
 *      %r14 = A (base, fixed)   %r8   = &A[k][0]
 *      %r15 = &ipiv[k]          %r12  = k
 *      %r11 = return value      %rsi  = &A[k][k]
 *      %ymm3 = |x| mask (0x7fff..ff in every 64-bit lane)
 *      %ymm2 = broadcast multiplier
 */

        .text
        .globl  lu
        .type   lu, @function
lu:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r13              /* n                                 */
        movq    %rsi, %r14              /* A                                 */
        movq    %rdx, %r15              /* &ipiv[0]                          */
        movq    %rdi, %rbx
        shlq    $3, %rbx                /* stride = 8*n                      */
        xorq    %r12, %r12              /* k = 0                             */
        xorq    %r11, %r11              /* result = 0                        */
        movq    %r14, %r8               /* &A[k][0] = &A[0][0]               */

        /* abs mask: 0x7fffffffffffffff in each 64-bit lane                  */
        vpcmpeqd %ymm3, %ymm3, %ymm3
        vpsrlq   $1, %ymm3, %ymm3

.Lk_loop:
        cmpq    %r13, %r12
        jge     .Ldone

        leaq    (%r8,%r12,8), %rsi      /* rsi = &A[k][k]                    */

        /* ------------------- partial pivot search ------------------------- */
        vmovsd  (%rsi), %xmm0
        vandpd  %xmm3, %xmm0, %xmm0     /* best = |A[k][k]|                  */
        movq    %r12, %rax              /* p   = k                           */
        movq    %r12, %rcx              /* i   = k                           */
        leaq    (%rsi,%rbx), %rdx       /* q   = &A[k+1][k]                  */
.Lsearch:
        incq    %rcx
        cmpq    %r13, %rcx
        jge     .Lsearch_done
        vmovsd  (%rdx), %xmm1
        addq    %rbx, %rdx
        vandpd  %xmm3, %xmm1, %xmm1
        vucomisd %xmm0, %xmm1           /* |A[i][k]| > best ?                */
        jbe     .Lsearch                /* no (ties keep the smaller index)  */
        vmovapd %xmm1, %xmm0
        movq    %rcx, %rax              /* p = i                             */
        jmp     .Lsearch

.Lsearch_done:
        movq    %rax, (%r15)            /* ipiv[k] = p                       */

        /* --------------------- zero pivot test --------------------------- */
        movq    %xmm0, %rcx             /* best has its sign bit cleared     */
        testq   %rcx, %rcx              /* best == 0 ?                       */
        jnz     .Lpivot_ok
        testq   %r11, %r11              /* keep only the first occurrence    */
        jnz     .Ladvance
        leaq    1(%r12), %r11           /* result = k+1                      */
        jmp     .Ladvance

.Lpivot_ok:
        /* ------------------------ row interchange ------------------------ */
        cmpq    %rax, %r12
        je      .Lno_swap
        movq    %rax, %rdx
        subq    %r12, %rdx
        imulq   %rbx, %rdx
        leaq    (%r8,%rdx), %rdi        /* rdi = &A[p][0]                    */
        movq    %r8, %rbp               /* rbp = &A[k][0]                    */
        movq    %r13, %rdx              /* swap n doubles                    */
.Lswap8:
        cmpq    $8, %rdx
        jb      .Lswap4
        vmovupd (%rbp), %ymm0
        vmovupd 32(%rbp), %ymm1
        vmovupd (%rdi), %ymm4
        vmovupd 32(%rdi), %ymm5
        vmovupd %ymm4, (%rbp)
        vmovupd %ymm5, 32(%rbp)
        vmovupd %ymm0, (%rdi)
        vmovupd %ymm1, 32(%rdi)
        addq    $64, %rbp
        addq    $64, %rdi
        subq    $8, %rdx
        jmp     .Lswap8
.Lswap4:
        cmpq    $4, %rdx
        jb      .Lswap2
        vmovupd (%rbp), %ymm0
        vmovupd (%rdi), %ymm1
        vmovupd %ymm1, (%rbp)
        vmovupd %ymm0, (%rdi)
        addq    $32, %rbp
        addq    $32, %rdi
        subq    $4, %rdx
        jmp     .Lswap4
.Lswap2:
        cmpq    $2, %rdx
        jb      .Lswap1
        vmovupd (%rbp), %xmm0
        vmovupd (%rdi), %xmm1
        vmovupd %xmm1, (%rbp)
        vmovupd %xmm0, (%rdi)
        addq    $16, %rbp
        addq    $16, %rdi
        subq    $2, %rdx
.Lswap1:
        testq   %rdx, %rdx
        jz      .Lno_swap
        vmovsd  (%rbp), %xmm0
        vmovsd  (%rdi), %xmm1
        vmovsd  %xmm1, (%rbp)
        vmovsd  %xmm0, (%rdi)

.Lno_swap:
        /* -------------------------- elimination -------------------------- */
        vmovsd  (%rsi), %xmm7           /* pivot = A[k][k]                   */
        movq    %r12, %rax              /* i = k                             */
        leaq    (%rsi,%rbx), %rbp       /* &A[k+1][k]                        */
.Li_loop:
        incq    %rax
        cmpq    %r13, %rax
        jge     .Ladvance
        vmovsd  (%rbp), %xmm1           /* A[i][k]                           */
        vdivsd  %xmm7, %xmm1, %xmm0     /* mult = A[i][k] / pivot            */
        vmovsd  %xmm0, (%rbp)           /* A[i][k] = mult                    */
        vbroadcastsd %xmm0, %ymm2       /* mult repeated 4 times             */

        movq    %r13, %rdx
        subq    %r12, %rdx
        decq    %rdx                    /* m = n-k-1 elements of the update  */
        leaq    8(%rbp), %rdi           /* &A[i][k+1]                        */
        leaq    8(%rsi), %rcx           /* &A[k][k+1]                        */

.Linner8:
        cmpq    $8, %rdx
        jb      .Linner4
        vmovupd (%rdi), %ymm0
        vmovupd 32(%rdi), %ymm1
        vmovupd (%rcx), %ymm4
        vmovupd 32(%rcx), %ymm5
        vmulpd  %ymm2, %ymm4, %ymm4
        vmulpd  %ymm2, %ymm5, %ymm5
        vsubpd  %ymm4, %ymm0, %ymm0
        vsubpd  %ymm5, %ymm1, %ymm1
        vmovupd %ymm0, (%rdi)
        vmovupd %ymm1, 32(%rdi)
        addq    $64, %rdi
        addq    $64, %rcx
        subq    $8, %rdx
        jmp     .Linner8
.Linner4:
        cmpq    $4, %rdx
        jb      .Linner2
        vmovupd (%rdi), %ymm0
        vmovupd (%rcx), %ymm1
        vmulpd  %ymm2, %ymm1, %ymm1
        vsubpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%rdi)
        addq    $32, %rdi
        addq    $32, %rcx
        subq    $4, %rdx
        jmp     .Linner4
.Linner2:
        cmpq    $2, %rdx
        jb      .Linner1
        vmovupd (%rdi), %xmm0
        vmovupd (%rcx), %xmm1
        vmulpd  %xmm2, %xmm1, %xmm1
        vsubpd  %xmm1, %xmm0, %xmm0
        vmovupd %xmm0, (%rdi)
        addq    $16, %rdi
        addq    $16, %rcx
        subq    $2, %rdx
.Linner1:
        testq   %rdx, %rdx
        jz      .Li_next
        vmovsd  (%rdi), %xmm0
        vmovsd  (%rcx), %xmm1
        vmulsd  %xmm2, %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi)
.Li_next:
        addq    %rbx, %rbp              /* next row of column k              */
        jmp     .Li_loop

.Ladvance:
        addq    %rbx, %r8               /* &A[k+1][0]                        */
        addq    $8, %r15                /* &ipiv[k+1]                        */
        incq    %r12
        jmp     .Lk_loop

.Ldone:
        vzeroupper
        movq    %r11, %rax
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   lu, .-lu

        .section .note.GNU-stack,"",@progbits
