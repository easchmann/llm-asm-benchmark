/* LU decomposition with partial pivoting (LAPACK dgetrf-like, unblocked)
 *
 *   long lu(long n, double *A, long *ipiv)
 *
 *   rdi = n, rsi = A, rdx = ipiv, return value in rax (info)
 *
 * x86-64 System V, GNU as / AT&T syntax, SSE2 + AVX (no FMA, no AVX-512).
 */

    .text
    .globl  lu
    .type   lu, @function
lu:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r13              /* r13 = n                         */
    mov     %rsi, %r14              /* r14 = A                         */
    mov     %rdx, %r15              /* r15 = ipiv                      */
    lea     0(,%r13,8), %r9         /* r9  = row stride in bytes       */
    xor     %r8d, %r8d              /* r8  = info = 0                  */
    xor     %ecx, %ecx              /* rcx = k = 0                     */
    mov     %r14, %rbx              /* rbx = &A[k][0]                  */

    vmovsd  .Labsmask(%rip), %xmm15 /* |x| mask                        */

/* ------------------------------------------------------------------ */
.Lkloop:
    cmp     %r13, %rcx
    jge     .Ldone

/* ---------------- pivot search: p = argmax_{i>=k} |A[i][k]| -------- */
    lea     (%rbx,%rcx,8), %r10     /* &A[k][k]                        */
    mov     %rcx, %r11              /* p = k                           */
    vmovsd  (%r10), %xmm0
    vandpd  %xmm15, %xmm0, %xmm0    /* best = |A[k][k]|                */
    mov     %rcx, %rax              /* i = k                           */
    mov     %r10, %rdi              /* running &A[i][k]                */
.Lpivloop:
    inc     %rax
    cmp     %r13, %rax
    jge     .Lpivdone
    add     %r9, %rdi
    vmovsd  (%rdi), %xmm1
    vandpd  %xmm15, %xmm1, %xmm1
    vcomisd %xmm0, %xmm1            /* flags from (|A[i][k]| ? best)   */
    jbe     .Lpivloop               /* keep smallest index on ties     */
    vmovapd %xmm1, %xmm0
    mov     %rax, %r11
    jmp     .Lpivloop
.Lpivdone:
    mov     %r11, (%r15,%rcx,8)     /* ipiv[k] = p                     */

/* ---------------- test pivot for zero ----------------------------- */
    mov     %r11, %rax
    imul    %r9, %rax
    add     %r14, %rax              /* rax = &A[p][0]                  */
    vmovsd  (%rax,%rcx,8), %xmm2    /* A[p][k]                         */
    vxorpd  %xmm3, %xmm3, %xmm3
    vucomisd %xmm3, %xmm2
    jp      .Lnonzero               /* NaN -> treat as non-zero        */
    je      .Lzeropiv

.Lnonzero:
/* ---------------- swap rows k and p (all n columns) --------------- */
    cmp     %rcx, %r11
    je      .Lnoswap
    xor     %r12d, %r12d
.Lswaploop:
    vmovsd  (%rbx,%r12,8), %xmm4
    vmovsd  (%rax,%r12,8), %xmm5
    vmovsd  %xmm5, (%rbx,%r12,8)
    vmovsd  %xmm4, (%rax,%r12,8)
    inc     %r12
    cmp     %r13, %r12
    jl      .Lswaploop
.Lnoswap:

/* ---------------- scale column below diagonal -------------------- */
    lea     (%rbx,%rcx,8), %r10     /* &A[k][k]                        */
    vmovsd  (%r10), %xmm0           /* d = A[k][k]                     */
    mov     %rcx, %rax              /* i = k                           */
    mov     %r10, %r12
.Lscaleloop:
    inc     %rax
    cmp     %r13, %rax
    jge     .Lupdate
    add     %r9, %r12
    vmovsd  (%r12), %xmm1
    vdivsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r12)
    jmp     .Lscaleloop

.Lzeropiv:
    test    %r8, %r8
    jnz     .Lupdate
    lea     1(%rcx), %r8            /* info = k + 1                    */

/* ---------------- trailing submatrix update ----------------------- */
.Lupdate:
    mov     %r13, %rbp
    sub     %rcx, %rbp
    dec     %rbp                    /* cnt = n - 1 - k                 */
    jle     .Lnextk

    lea     8(%rbx,%rcx,8), %r10    /* r10 = &A[k][k+1]                */
    lea     (%rbx,%r9), %rax        /* rax = &A[k+1][0]                */
    mov     %rbp, %r11              /* remaining rows                  */

.Lrowloop:
    vbroadcastsd (%rax,%rcx,8), %ymm2   /* A[i][k] broadcast           */
    lea     8(%rax,%rcx,8), %r12        /* &A[i][k+1]                  */
    mov     %r10, %rdi                  /* &A[k][k+1]                  */
    mov     %rbp, %rsi                  /* j count                     */

.Lv8:
    cmp     $8, %rsi
    jl      .Lv4
    vmovupd (%rdi), %ymm0
    vmovupd 32(%rdi), %ymm3
    vmulpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm2, %ymm3, %ymm3
    vmovupd (%r12), %ymm1
    vmovupd 32(%r12), %ymm4
    vsubpd  %ymm0, %ymm1, %ymm1
    vsubpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm1, (%r12)
    vmovupd %ymm4, 32(%r12)
    add     $64, %rdi
    add     $64, %r12
    sub     $8, %rsi
    jmp     .Lv8

.Lv4:
    cmp     $4, %rsi
    jl      .Lv1
    vmovupd (%rdi), %ymm0
    vmulpd  %ymm2, %ymm0, %ymm0
    vmovupd (%r12), %ymm1
    vsubpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r12)
    add     $32, %rdi
    add     $32, %r12
    sub     $4, %rsi

.Lv1:
    test    %rsi, %rsi
    jle     .Lrowend
.Ls1:
    vmovsd  (%rdi), %xmm0
    vmulsd  %xmm2, %xmm0, %xmm0
    vmovsd  (%r12), %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r12)
    add     $8, %rdi
    add     $8, %r12
    dec     %rsi
    jnz     .Ls1

.Lrowend:
    add     %r9, %rax
    dec     %r11
    jnz     .Lrowloop

.Lnextk:
    add     %r9, %rbx               /* advance to next pivot row       */
    inc     %rcx
    jmp     .Lkloop

/* ------------------------------------------------------------------ */
.Ldone:
    vzeroupper
    mov     %r8, %rax
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   lu, .-lu

    .section .rodata
    .align  16
.Labsmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff

    .section .note.GNU-stack,"",@progbits
