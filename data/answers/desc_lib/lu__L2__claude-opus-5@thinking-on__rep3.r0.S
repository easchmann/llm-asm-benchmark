/* call-id: 581033 */
/* LU factorisation with partial pivoting (row-major, in place)
 *
 *   long lu(long n, double *A, long *ipiv)
 *
 *   rdi = n, rsi = A, rdx = ipiv, return in rax
 *
 * Uses SSE2/AVX/AVX2 only (no AVX-512, no FMA).
 */

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

    .text
    .globl lu
    .type  lu, @function
lu:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    xorl    %r9d, %r9d              /* return value (0 = no zero pivot)   */
    testq   %rdi, %rdi
    jle     .Lret                    /* defensive: n <= 0                  */

    movq    %rdi, %r11
    shlq    $3, %r11                 /* r11 = row stride in bytes = 8*n    */
    movq    %rsi, %rbp               /* rbp = &A[k*n]  (row k)             */
    xorl    %ebx, %ebx               /* rbx = k                            */

/* ======================= main loop over k ========================== */
.Lkloop:
    /* ---- pivot search: p = argmax_{i>=k} |A[i*n+k]| (smallest index) -- */
    leaq    (%rbp,%rbx,8), %rax      /* &A[k*n+k]                          */
    movq    %rbx, %r10               /* p = k                              */
    vmovsd  (%rax), %xmm0
    vandpd  .Labsmask(%rip), %xmm0, %xmm0   /* maxv = |A[k*n+k]|           */
    movq    %rbx, %r12               /* i = k                              */
    movq    %rax, %rcx               /* running pointer &A[i*n+k]          */
.Lsearch:
    incq    %r12
    cmpq    %rdi, %r12
    jge     .Lsearchdone
    addq    %r11, %rcx
    vmovsd  (%rcx), %xmm1
    vandpd  .Labsmask(%rip), %xmm1, %xmm1
    vucomisd %xmm0, %xmm1            /* flags: |A[i*n+k]| ? maxv           */
    jbe     .Lsearch                 /* (unordered also falls here)        */
    vmovapd %xmm1, %xmm0
    movq    %r12, %r10
    jmp     .Lsearch
.Lsearchdone:
    movq    %r10, (%rdx,%rbx,8)      /* ipiv[k] = p                        */

    /* r13 = &A[p*n] */
    movq    %r10, %rax
    imulq   %r11, %rax
    addq    %rsi, %rax
    movq    %rax, %r13

    /* ---- zero pivot?  ------------------------------------------------- */
    vmovsd  (%r13,%rbx,8), %xmm2     /* A[p*n+k]                           */
    vxorpd  %xmm1, %xmm1, %xmm1
    vucomisd %xmm1, %xmm2
    jne     .Lnonzero
    jp      .Lnonzero                /* NaN: not equal to zero             */
    testq   %r9, %r9
    jnz     .Lnextk
    leaq    1(%rbx), %r9             /* first singular step: return k+1    */
    jmp     .Lnextk

.Lnonzero:
    /* ---- row interchange k <-> p (whole rows) ------------------------- */
    cmpq    %rbx, %r10
    je      .Lnoswap
    movq    %rdi, %r14
    movq    %rbp, %rax
    movq    %r13, %rcx
.Lswap:
    vmovsd  (%rax), %xmm1
    vmovsd  (%rcx), %xmm2
    vmovsd  %xmm2, (%rax)
    vmovsd  %xmm1, (%rcx)
    addq    $8, %rax
    addq    $8, %rcx
    decq    %r14
    jnz     .Lswap
.Lnoswap:

    vmovsd  (%rbp,%rbx,8), %xmm3     /* pivot value A[k*n+k]               */

    leaq    1(%rbx), %r12            /* i = k+1                            */
    cmpq    %rdi, %r12
    jge     .Lnextk

    movq    %rdi, %r15
    subq    %r12, %r15               /* m = n-k-1 columns to update        */
    movq    %rbp, %r13
    addq    %r11, %r13               /* r13 = &A[i*n], i = k+1             */

/* --------------- scale column k and rank-1 update ------------------- */
.Lirow:
    vmovsd  (%r13,%rbx,8), %xmm1
    vdivsd  %xmm3, %xmm1, %xmm1      /* l = A[i*n+k] / pivot               */
    vmovsd  %xmm1, (%r13,%rbx,8)
    vbroadcastsd %xmm1, %ymm1        /* broadcast l (low lane still = l)   */

    leaq    8(%rbp,%rbx,8), %rax     /* &A[k*n+k+1]                        */
    leaq    8(%r13,%rbx,8), %rcx     /* &A[i*n+k+1]                        */
    movq    %r15, %r14               /* remaining count                    */

    cmpq    $8, %r14
    jl      .Lj4
.Lj8:
    vmovupd (%rax), %ymm2
    vmovupd 32(%rax), %ymm4
    vmulpd  %ymm1, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm4, %ymm4
    vmovupd (%rcx), %ymm5
    vmovupd 32(%rcx), %ymm6
    vsubpd  %ymm2, %ymm5, %ymm5
    vsubpd  %ymm4, %ymm6, %ymm6
    vmovupd %ymm5, (%rcx)
    vmovupd %ymm6, 32(%rcx)
    addq    $64, %rax
    addq    $64, %rcx
    subq    $8, %r14
    cmpq    $8, %r14
    jge     .Lj8
.Lj4:
    cmpq    $4, %r14
    jl      .Ljtail
    vmovupd (%rax), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd (%rcx), %ymm5
    vsubpd  %ymm2, %ymm5, %ymm5
    vmovupd %ymm5, (%rcx)
    addq    $32, %rax
    addq    $32, %rcx
    subq    $4, %r14
.Ljtail:
    testq   %r14, %r14
    jz      .Lidone
.Lj1:
    vmovsd  (%rax), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  (%rcx), %xmm5
    vsubsd  %xmm2, %xmm5, %xmm5
    vmovsd  %xmm5, (%rcx)
    addq    $8, %rax
    addq    $8, %rcx
    decq    %r14
    jnz     .Lj1
.Lidone:
    addq    %r11, %r13               /* next row                           */
    incq    %r12
    cmpq    %rdi, %r12
    jl      .Lirow

.Lnextk:
    addq    %r11, %rbp               /* advance row k pointer              */
    incq    %rbx
    cmpq    %rdi, %rbx
    jl      .Lkloop

.Lret:
    movq    %r9, %rax
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   lu, .-lu
    .section .note.GNU-stack,"",@progbits
