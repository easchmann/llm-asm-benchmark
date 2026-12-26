/* jacobi2d.s — Jacobi 2D stencil, GNU assembler, AT&T syntax, System V x86-64.
 *
 * void jacobi2d(long tsteps, long n, double *A, double *B);
 *
 * rdi = tsteps, rsi = n, rdx = A, rcx = B
 * Row-major n x n, element (i,j) at i*n + j.
 * Two sweeps per time step (B <- avg of A, then A <- avg of B).
 * Interior elements only (1 <= i,j <= n-2); borders untouched.
 * r12 holds the row stride in BYTES (n * sizeof(double)).
 * Inner (j) loops vectorized with AVX (4 doubles per ymm),
 * scalar cleanup handles up to 3 remaining elements.
 */

    .section .rodata
    .align 8
.LC0:
    .double 0.2

    .text
    .globl jacobi2d
    .type  jacobi2d, @function
jacobi2d:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %rbx              /* rbx = tsteps (loop counter)        */
    mov     %rsi, %r12              /* r12 = n                            */
    mov     %rdx, %r13              /* r13 = A                            */
    mov     %rcx, %r14              /* r14 = B                            */

    mov     %rsi, %r15
    sub     $2, %r15                /* r15 = m = n - 2 (interior size)    */

    shl     $3, %r12                /* r12 = row stride in bytes (n * 8)  */

    vbroadcastsd .LC0(%rip), %ymm7 /* ymm7 = 0.2 in all lanes            */

.Ltloop:                                /* ---- time step loop ------------ */
    mov     %r13, %r10              /* r10 = &A[i-1][0] (row base, A)     */
    mov     %r14, %r11              /* r11 = &B[i-1][0] (row base, B)     */

    /* ---------------- Sweep 1: B[i][j] = 0.2*(5-point stencil of A) --- */
    mov     %r15, %r9               /* r9 = number of interior rows       */
.Li1loop:
    lea     8(%r10,%r12,1), %rax    /* rax = &A[i][1]   (center row)      */
    lea     8(%r10), %rsi           /* rsi = &A[i-1][1] (row above)       */
    lea     8(%r10,%r12,2), %rdi    /* rdi = &A[i+1][1] (row below)       */
    lea     8(%r11,%r12,1), %rdx    /* rdx = &B[i][1]   (store row)       */

    mov     %r15, %rcx
    shr     $2, %rcx                /* rcx = number of full 4-wide iters  */
    je      .L1scalar

.L1vec:
    vmovupd (%rsi), %ymm1           /* A[i-1][j .. j+3]                   */
    vmovupd (%rdi), %ymm2           /* A[i+1][j .. j+3]                   */
    vmovupd -8(%rax), %ymm3         /* A[i][j-1 .. j+2]                   */
    vmovupd (%rax), %ymm0           /* A[i][j   .. j+3]                   */
    vmovupd 8(%rax), %ymm4          /* A[i][j+1 .. j+4]                   */
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx)
    add     $32, %rax
    add     $32, %rsi
    add     $32, %rdi
    add     $32, %rdx
    dec     %rcx
    jne     .L1vec

.L1scalar:
    mov     %r15, %rcx
    and     $3, %rcx                /* rcx = leftover elements            */
    je      .L1next

    .p2align 4
.L1snext:
    movsd   (%rsi), %xmm1           /* A[i-1][j]                          */
    movsd   (%rdi), %xmm2           /* A[i+1][j]                          */
    movsd   -8(%rax), %xmm0         /* A[i][j-1]                          */
    movsd   (%rax), %xmm3           /* A[i][j]                            */
    movsd   8(%rax), %xmm4          /* A[i][j+1]                          */
    addsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3
    addsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, (%rdx)
    add     $8, %rax
    add     $8, %rsi
    add     $8, %rdi
    add     $8, %rdx
    dec     %rcx
    jne     .L1snext

.L1next:
    add     %r12, %r10
    add     %r12, %r11
    dec     %r9
    jne     .Li1loop

    /* ---------------- Sweep 2: A[i][j] = 0.2*(5-point stencil of B) --- */
    mov     %r13, %r10              /* reset row bases for second sweep   */
    mov     %r14, %r11
    mov     %r15, %r9

.Li2loop:
    lea     8(%r11,%r12,1), %rax    /* rax = &B[i][1]   (center row)      */
    lea     8(%r11), %rsi           /* rsi = &B[i-1][1] (row above)       */
    lea     8(%r11,%r12,2), %rdi    /* rdi = &B[i+1][1] (row below)       */
    lea     8(%r10,%r12,1), %r8     /* r8  = &A[i][1]   (store row)       */

    mov     %r15, %rcx
    shr     $2, %rcx
    je      .L2scalar

.L2vec:
    vmovupd (%rsi), %ymm1           /* B[i-1][j .. j+3]                   */
    vmovupd (%rdi), %ymm2           /* B[i+1][j .. j+3]                   */
    vmovupd -8(%rax), %ymm3         /* B[i][j-1 .. j+2]                   */
    vmovupd (%rax), %ymm0           /* B[i][j   .. j+3]                   */
    vmovupd 8(%rax), %ymm4          /* B[i][j+1 .. j+4]                   */
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, (%r8)
    add     $32, %rax
    add     $32, %rsi
    add     $32, %rdi
    add     $32, %r8
    dec     %rcx
    jne     .L2vec

.L2scalar:
    mov     %r15, %rcx
    and     $3, %rcx
    je      .L2next

    .p2align 4
.L2snext:
    movsd   (%rsi), %xmm1           /* B[i-1][j]                          */
    movsd   (%rdi), %xmm2           /* B[i+1][j]                          */
    movsd   -8(%rax), %xmm0         /* B[i][j-1]                          */
    movsd   (%rax), %xmm3           /* B[i][j]                            */
    movsd   8(%rax), %xmm4          /* B[i][j+1]                          */
    addsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3
    addsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, (%r8)
    add     $8, %rax
    add     $8, %rsi
    add     $8, %rdi
    add     $8, %r8
    dec     %rcx
    jne     .L2snext

.L2next:
    add     %r12, %r10
    add     %r12, %r11
    dec     %r9
    jne     .Li2loop

    /* ---------------- next time step ---------------------------------- */
    dec     %rbx
    jne     .Ltloop

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size jacobi2d, .-jacobi2d

    .section .note.GNU-stack,"",@progbits
