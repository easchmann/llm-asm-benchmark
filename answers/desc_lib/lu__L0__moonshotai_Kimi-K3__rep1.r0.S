/* long lu(long n, double *A, long *ipiv)
 *
 * n    : %rdi
 * A    : %rsi   (n x n, row-major)
 * ipiv : %rdx
 * return value (info) in %rax
 *
 * Register use:
 *   %r12 = n            %r13 = A             %r14 = ipiv
 *   %rbx = k            %rbp = 8*n (row stride in bytes)
 *   %r15 = info         %r9  = &A[k*n] (row k base)
 *   ymm7 = 0x7fff...ffff fabs mask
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

    mov     %rdi, %r12              /* n                            */
    mov     %rsi, %r13              /* A                            */
    mov     %rdx, %r14              /* ipiv                         */
    lea     0(, %r12, 8), %rbp      /* row stride in bytes = 8*n    */
    xor     %ebx, %ebx              /* k = 0                        */
    xor     %r15d, %r15d            /* info = 0                     */

    vpcmpeqd %ymm7, %ymm7, %ymm7
    vpsrlq  $1, %ymm7, %ymm7        /* 0x7fffffffffffffff per lane  */

.Lkloop:
    cmp     %r12, %rbx
    jge     .Ldone

    mov     %rbx, %r9
    imul    %rbp, %r9
    add     %r13, %r9               /* r9 = &A[k*n]                 */

    /* ---------- pivot search in column k ---------- */
    mov     %rbx, %rax              /* p = k                        */
    lea     (%r9, %rbx, 8), %rsi    /* &A[k*n + k]                  */
    vmovsd  (%rsi), %xmm0, %xmm0
    vandpd  %xmm7, %xmm0, %xmm0     /* best = fabs(A[k*n + k])      */
    mov     %rbx, %rcx              /* i = k                        */
.Lpiv:
    inc     %rcx
    cmp     %r12, %rcx
    jge     .Lpiv_done
    add     %rbp, %rsi              /* &A[i*n + k]                  */
    vmovsd  (%rsi), %xmm1, %xmm1
    vandpd  %xmm7, %xmm1, %xmm1     /* fabs(A[i*n + k])             */
    vucomisd %xmm0, %xmm1           /* fabs(A[i*n+k]) ? best        */
    jbe     .Lpiv                   /* not strictly greater: keep p */
    mov     %rcx, %rax              /* p = i                        */
    vmovsd  %xmm1, %xmm0, %xmm0     /* best = fabs(A[p*n + k])      */
    jmp     .Lpiv
.Lpiv_done:

    mov     %rax, (%r14, %rbx, 8)   /* ipiv[k] = p                  */

    mov     %rax, %rcx
    imul    %rbp, %rcx
    lea     (%r13, %rcx), %rsi      /* rsi = &A[p*n]                */

    /* A[p*n + k] != 0.0 ?  (bits<<1 == 0 iff value is +0.0 or -0.0) */
    mov     (%rsi, %rbx, 8), %rcx
    add     %rcx, %rcx
    jz      .Lzero_pivot

    /* ---------- swap rows k and p (only when p != k) ---------- */
    cmp     %rbx, %rax
    je      .Lnoswap
    xor     %ecx, %ecx              /* j = 0                        */
.Lswap4:
    lea     4(%rcx), %rdx
    cmp     %r12, %rdx
    jg      .Lswap1
    vmovupd (%r9, %rcx, 8), %ymm0
    vmovupd (%rsi, %rcx, 8), %ymm1
    vmovupd %ymm1, (%r9, %rcx, 8)
    vmovupd %ymm0, (%rsi, %rcx, 8)
    mov     %rdx, %rcx
    jmp     .Lswap4
.Lswap1:
    cmp     %r12, %rcx
    jge     .Lnoswap
    vmovsd  (%r9, %rcx, 8), %xmm0, %xmm0
    vmovsd  (%rsi, %rcx, 8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r9, %rcx, 8)
    vmovsd  %xmm0, (%rsi, %rcx, 8)
    inc     %rcx
    jmp     .Lswap1
.Lnoswap:

    /* ---------- scale column: A[i*n+k] /= A[k*n+k] ---------- */
    vmovsd  (%r9, %rbx, 8), %xmm2, %xmm2    /* pivot value          */
    lea     (%r9, %rbx, 8), %rdx
    add     %rbp, %rdx              /* &A[(k+1)*n + k]              */
    lea     1(%rbx), %rcx           /* i = k+1                      */
.Ldiv:
    cmp     %r12, %rcx
    jge     .Lupdate
    vmovsd  (%rdx), %xmm1, %xmm1
    vdivsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx)
    add     %rbp, %rdx
    inc     %rcx
    jmp     .Ldiv

.Lzero_pivot:
    test    %r15, %r15
    jnz     .Lupdate
    lea     1(%rbx), %r15           /* info = k + 1                 */

    /* ---------- rank-1 update of trailing submatrix ---------- */
.Lupdate:
    lea     1(%rbx), %rcx           /* i = k+1                      */
    cmp     %r12, %rcx
    jge     .Lnext
    lea     (%r9, %rbp), %r8        /* r8 = &A[(k+1)*n] (row i)     */
.Lupd_i:
    vbroadcastsd (%r8, %rbx, 8), %ymm1      /* A[i*n + k]           */
    lea     1(%rbx), %rdx           /* j = k+1                      */
    lea     (%r9, %rdx, 8), %rsi    /* &A[k*n + j]                  */
    lea     (%r8, %rdx, 8), %rdi    /* &A[i*n + j]                  */
.Lupd4:
    lea     4(%rdx), %r10
    cmp     %r12, %r10
    jg      .Lupd1
    vmovupd (%rsi), %ymm2           /* A[k*n + j .. j+3]            */
    vmulpd  %ymm1, %ymm2, %ymm2     /* A[i*n+k] * A[k*n+j]          */
    vmovupd (%rdi), %ymm3           /* A[i*n + j .. j+3]            */
    vsubpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rdi)
    add     $32, %rsi
    add     $32, %rdi
    mov     %r10, %rdx
    jmp     .Lupd4
.Lupd1:
    cmp     %r12, %rdx
    jge     .Lupd_i_next
    vmovsd  (%rsi), %xmm2, %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  (%rdi), %xmm3, %xmm3
    vsubsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rdi)
    add     $8, %rsi
    add     $8, %rdi
    inc     %rdx
    jmp     .Lupd1
.Lupd_i_next:
    add     %rbp, %r8               /* next row i                   */
    inc     %rcx
    cmp     %r12, %rcx
    jl      .Lupd_i

.Lnext:
    inc     %rbx
    jmp     .Lkloop

.Ldone:
    mov     %r15, %rax              /* return info                  */
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   lu, .-lu
    .section .note.GNU-stack,"",@progbits
