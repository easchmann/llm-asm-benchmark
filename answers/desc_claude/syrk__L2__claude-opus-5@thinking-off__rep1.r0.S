    .text
    .globl syrk
    .type syrk, @function

/*
 * void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
 *   rdi = n
 *   rsi = m
 *   xmm0 = alpha
 *   xmm1 = beta
 *   rdx = C
 *   rcx = A
 *
 * C = alpha*A*A^T + beta*C, lower triangle only (j <= i).
 * A is n x m row-major, C is n x n row-major.
 */

syrk:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* Broadcast alpha and beta */
    vbroadcastsd %xmm0, %ymm14        /* alpha */
    vbroadcastsd %xmm1, %ymm15        /* beta  */

    test    %rdi, %rdi
    jle     .Ldone
    test    %rsi, %rsi
    jle     .Ldone

    /* r8 = i (row index) */
    xor     %r8, %r8

.Lrow_loop:
    /* A row i pointer: rcx + i*m*8  -> r9 */
    mov     %r8, %r9
    imul    %rsi, %r9
    shl     $3, %r9
    add     %rcx, %r9                 /* r9 = &A[i*m] */

    /* C row i pointer: rdx + i*n*8  -> r10 */
    mov     %r8, %r10
    imul    %rdi, %r10
    shl     $3, %r10
    add     %rdx, %r10                /* r10 = &C[i*n] */

    /* number of columns to process: i+1 */
    lea     1(%r8), %r11              /* r11 = i+1 */

    /* j loop: process 4 columns at a time */
    xor     %rbx, %rbx                /* rbx = j */

    mov     %r11, %r12
    and     $-4, %r12                 /* r12 = (i+1) & ~3 : limit for 4-wide */

.Lj4_loop:
    cmp     %r12, %rbx
    jge     .Lj1_pre

    /* Accumulators for dot products of row i with rows j, j+1, j+2, j+3 */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    /* A row pointers for j..j+3 */
    mov     %rbx, %r13
    imul    %rsi, %r13
    shl     $3, %r13
    add     %rcx, %r13                /* &A[j*m] */

    mov     %rsi, %r14
    shl     $3, %r14                  /* r14 = m*8 (row stride in bytes) */

    /* k loop over m, 4 doubles at a time */
    xor     %r15, %r15                /* k */
    mov     %rsi, %rax
    and     $-4, %rax                 /* kmax4 */

.Lk4_loop:
    cmp     %rax, %r15
    jge     .Lk1_pre

    vmovupd (%r9,%r15,8), %ymm4       /* A[i][k..k+3] */

    lea     (%r13,%r15,8), %rbp
    vmovupd (%rbp), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm0
    add     %r14, %rbp
    vmovupd (%rbp), %ymm6
    vfmadd231pd %ymm4, %ymm6, %ymm1
    add     %r14, %rbp
    vmovupd (%rbp), %ymm7
    vfmadd231pd %ymm4, %ymm7, %ymm2
    add     %r14, %rbp
    vmovupd (%rbp), %ymm8
    vfmadd231pd %ymm4, %ymm8, %ymm3

    add     $4, %r15
    jmp     .Lk4_loop

.Lk1_pre:
    /* horizontal sums into xmm0..xmm3 */
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0       /* xmm0[0] = sum0 */

    vextractf128 $1, %ymm1, %xmm4
    vaddpd  %xmm4, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1

    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2

    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3

    /* tail of k loop, scalar */
.Lk_tail4:
    cmp     %rsi, %r15
    jge     .Lk_tail4_done

    vmovsd  (%r9,%r15,8), %xmm4
    lea     (%r13,%r15,8), %rbp
    vmovsd  (%rbp), %xmm5
    vfmadd231sd %xmm4, %xmm5, %xmm0
    add     %r14, %rbp
    vmovsd  (%rbp), %xmm6
    vfmadd231sd %xmm4, %xmm6, %xmm1
    add     %r14, %rbp
    vmovsd  (%rbp), %xmm7
    vfmadd231sd %xmm4, %xmm7, %xmm2
    add     %r14, %rbp
    vmovsd  (%rbp), %xmm8
    vfmadd231sd %xmm4, %xmm8, %xmm3

    inc     %r15
    jmp     .Lk_tail4

.Lk_tail4_done:
    /* Combine the 4 scalar results into one ymm: [s0,s1,s2,s3] */
    vunpcklpd %xmm1, %xmm0, %xmm0     /* [s0, s1] */
    vunpcklpd %xmm3, %xmm2, %xmm2     /* [s2, s3] */
    vinsertf128 $1, %xmm2, %ymm0, %ymm0  /* [s0,s1,s2,s3] */

    /* C[i][j..j+3] = alpha*dot + beta*C[i][j..j+3] */
    vmovupd (%r10,%rbx,8), %ymm5
    vmulpd  %ymm15, %ymm5, %ymm5
    vfmadd231pd %ymm14, %ymm0, %ymm5
    vmovupd %ymm5, (%r10,%rbx,8)

    add     $4, %rbx
    jmp     .Lj4_loop

.Lj1_pre:
    /* remaining columns one at a time */
.Lj1_loop:
    cmp     %r11, %rbx
    jge     .Lrow_next

    vxorpd  %ymm0, %ymm0, %ymm0

    mov     %rbx, %r13
    imul    %rsi, %r13
    shl     $3, %r13
    add     %rcx, %r13                /* &A[j*m] */

    xor     %r15, %r15
    mov     %rsi, %rax
    and     $-4, %rax

.Lk4s_loop:
    cmp     %rax, %r15
    jge     .Lk1s_pre
    vmovupd (%r9,%r15,8), %ymm4
    vmovupd (%r13,%r15,8), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm0
    add     $4, %r15
    jmp     .Lk4s_loop

.Lk1s_pre:
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.Lk1s_tail:
    cmp     %rsi, %r15
    jge     .Lk1s_done
    vmovsd  (%r9,%r15,8), %xmm4
    vmovsd  (%r13,%r15,8), %xmm5
    vfmadd231sd %xmm4, %xmm5, %xmm0
    inc     %r15
    jmp     .Lk1s_tail

.Lk1s_done:
    vmovsd  (%r10,%rbx,8), %xmm5
    vmulsd  %xmm15, %xmm5, %xmm5
    vfmadd231sd %xmm14, %xmm0, %xmm5
    vmovsd  %xmm5, (%r10,%rbx,8)

    inc     %rbx
    jmp     .Lj1_loop

.Lrow_next:
    inc     %r8
    cmp     %rdi, %r8
    jl      .Lrow_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
