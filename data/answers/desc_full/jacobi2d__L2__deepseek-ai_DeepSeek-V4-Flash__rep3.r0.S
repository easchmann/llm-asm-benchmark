    .text
    .globl jacobi2d
    .type jacobi2d, @function

/* 
   void jacobi2d(long tsteps, long n, double *A, double *B)
   - tsteps: rdi
   - n:      rsi
   - A:      rdx
   - B:      rcx
*/
jacobi2d:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp          /* align stack */

    /* Store original arguments */
    mov     %rdi, %r15        /* tsteps */
    mov     %rsi, %r14        /* n */
    mov     %rdx, %r13        /* A */
    mov     %rcx, %r12        /* B */

    /* Calculate n-2 and n-1 */
    mov     %r14, %r11
    sub     $2, %r11          /* r11 = n-2 */
    mov     %r14, %r10
    sub     $1, %r10          /* r10 = n-1 */

    /* Offset for interior start (i=1, j=1): (1*n + 1) = n+1 */
    mov     %r14, %rax
    add     $1, %rax          /* rax = n+1 */

    /* Test if n < 4 (too small for vectorization benefit) */
    cmp     $4, %r14
    jl      scalar_loop

    /* Vectorized version using AVX2 */
    lea     (%r14,%r14,4), %rbx   /* rbx = 5*n (row stride for stencil) */

outer_loop_avx:
    /* tsteps loop counter */
    mov     %r15, %rcx
    test    %rcx, %rcx
    jle     .done

.inner_tsteps_loop:
    /* Process rows i = 1 to n-2 */
    mov     %rax, %rsi          /* rsi = n+1 (offset for row 1) */

.row_loop_avx:
    /* Process columns j = 1 to n-2, vectorized */
    /* Column index in elements: rsi + j */
    /* We'll process 4 columns at a time */
    mov     %rsi, %rdi
    add     %rax, %rdi          /* rdi = rsi + n+1 (for A offset) */
    sub     $1, %rdi            /* rdi = rsi + n (for A[i-1][j]) */
    add     $1, %rdi            /* rdi = rsi + n+1 (A[i][j+1]) */

    /* Process columns 1 to n-2 with AVX2 for interior */
    mov     $1, %r8             /* j counter */
    mov     %r14, %r9
    sub     $2, %r9             /* n-2 */

.col_loop_avx:
    cmp     %r9, %r8
    jge     .row_loop_avx_done

    /* Load A[i][j] through A[i][j+3] */
    mov     %rsi, %rax
    add     %r8, %rax           /* A[i][j] offset */
    lea     (%r13,%rax,8), %r10 /* address of A[i][j] */
    vmovupd (%r10), %ymm0       /* A[i][j..j+3] */

    /* Load A[i][j-1] through A[i][j+2] */
    sub     $1, %rax
    lea     (%r13,%rax,8), %r10
    vmovupd (%r10), %ymm1       /* A[i][j-1..j+2] */

    /* Load A[i][j+1] through A[i][j+4] */
    add     $2, %rax
    lea     (%r13,%rax,8), %r10
    vmovupd (%r10), %ymm2       /* A[i][j+1..j+4] */

    /* Load A[i+1][j] through A[i+1][j+3] */
    mov     %rsi, %rax
    add     %r8, %rax
    add     %r14, %rax          /* + n for next row */
    lea     (%r13,%rax,8), %r10
    vmovupd (%r10), %ymm3       /* A[i+1][j..j+3] */

    /* Load A[i-1][j] through A[i-1][j+3] */
    mov     %rsi, %rax
    add     %r8, %rax
    sub     %r14, %rax          /* - n for previous row */
    lea     (%r13,%rax,8), %r10
    vmovupd (%r10), %ymm4       /* A[i-1][j..j+3] */

    /* Compute B[i][j] = 0.2*(A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j]) */
    vaddpd  %ymm1, %ymm0, %ymm5
    vaddpd  %ymm2, %ymm5, %ymm5
    vaddpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmulpd  .Ltwo_fifth(%rip), %ymm5, %ymm5   /* 0.2 = 1/5 */

    /* Store B[i][j] through B[i][j+3] */
    mov     %rsi, %rax
    add     %r8, %rax
    lea     (%r12,%rax,8), %r10
    vmovupd %ymm5, (%r10)

    /* Now compute A[i][j] from B */
    /* Load B[i][j] through B[i][j+3] */
    mov     %rsi, %rax
    add     %r8, %rax
    lea     (%r12,%rax,8), %r10
    vmovupd (%r10), %ymm0       /* B[i][j..j+3] */

    /* Load B[i][j-1] through B[i][j+2] */
    sub     $1, %rax
    lea     (%r12,%rax,8), %r10
    vmovupd (%r10), %ymm1

    /* Load B[i][j+1] through B[i][j+4] */
    add     $2, %rax
    lea     (%r12,%rax,8), %r10
    vmovupd (%r10), %ymm2

    /* Load B[i+1][j] through B[i+1][j+3] */
    mov     %rsi, %rax
    add     %r8, %rax
    add     %r14, %rax
    lea     (%r12,%rax,8), %r10
    vmovupd (%r10), %ymm3

    /* Load B[i-1][j] through B[i-1][j+3] */
    mov     %rsi, %rax
    add     %r8, %rax
    sub     %r14, %rax
    lea     (%r12,%rax,8), %r10
    vmovupd (%r10), %ymm4

    /* Compute A[i][j] = 0.2*(B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j]) */
    vaddpd  %ymm1, %ymm0, %ymm5
    vaddpd  %ymm2, %ymm5, %ymm5
    vaddpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmulpd  .Ltwo_fifth(%rip), %ymm5, %ymm5

    /* Store A[i][j] through A[i][j+3] */
    mov     %rsi, %rax
    add     %r8, %rax
    lea     (%r13,%rax,8), %r10
    vmovupd %ymm5, (%r10)

    /* Advance j by 4 */
    add     $4, %r8
    jmp     .col_loop_avx

.row_loop_avx_done:
    /* Move to next row */
    add     %r14, %rsi          /* rsi += n */
    cmp     %r10, %rsi          /* check if row < n-1 */
    jl      .row_loop_avx

    /* Done with this tstep */
    dec     %rcx
    jnz     .inner_tsteps_loop

    jmp     .done

scalar_loop:
    /* Scalar version for small n or non-AVX2 */
    mov     %r15, %rcx
    test    %rcx, %rcx
    jle     .done

.scalar_tsteps:
    mov     $1, %rbx            /* i = 1 */

.scalar_row:
    cmp     %r10, %rbx          /* i < n-1 */
    jge     .scalar_next_tstep

    mov     $1, %r8             /* j = 1 */

.scalar_col:
    cmp     %r9, %r8            /* j < n-2 */
    jge     .scalar_next_row

    /* Compute B[i][j] */
    mov     %rbx, %rax
    imul    %r14, %rax
    add     %r8, %rax           /* offset = i*n + j */
    mov     %rax, %rdi

    /* A[i][j] */
    mov     (%r13,%rdi,8), %xmm0
    /* A[i][j-1] */
    mov     %rdi, %rsi
    dec     %rsi
    movsd   (%r13,%rsi,8), %xmm1
    /* A[i][j+1] */
    mov     %rdi, %rsi
    inc     %rsi
    movsd   (%r13,%rsi,8), %xmm2
    /* A[i+1][j] */
    mov     %rdi, %rsi
    add     %r14, %rsi
    movsd   (%r13,%rsi,8), %xmm3
    /* A[i-1][j] */
    mov     %rdi, %rsi
    sub     %r14, %rsi
    movsd   (%r13,%rsi,8), %xmm4

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   .Ltwo_fifth_scalar(%rip), %xmm0

    /* Store B[i][j] */
    mov     %rdi, %rax
    movsd   %xmm0, (%r12,%rax,8)

    /* Compute A[i][j] from B */
    /* B[i][j] */
    movsd   (%r12,%rdi,8), %xmm0
    /* B[i][j-1] */
    mov     %rdi, %rsi
    dec     %rsi
    movsd   (%r12,%rsi,8), %xmm1
    /* B[i][j+1] */
    mov     %rdi, %rsi
    inc     %rsi
    movsd   (%r12,%rsi,8), %xmm2
    /* B[i+1][j] */
    mov     %rdi, %rsi
    add     %r14, %rsi
    movsd   (%r12,%rsi,8), %xmm3
    /* B[i-1][j] */
    mov     %rdi, %rsi
    sub     %r14, %rsi
    movsd   (%r12,%rsi,8), %xmm4

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   .Ltwo_fifth_scalar(%rip), %xmm0

    /* Store A[i][j] */
    movsd   %xmm0, (%r13,%rdi,8)

    inc     %r8
    jmp     .scalar_col

.scalar_next_row:
    inc     %rbx
    jmp     .scalar_row

.scalar_next_tstep:
    dec     %rcx
    jnz     .scalar_tsteps

.done:
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .section .rodata
    .align 32
.Ltwo_fifth:
    .double 0.2
    .double 0.2
    .double 0.2
    .double 0.2
    .align 8
.Ltwo_fifth_scalar:
    .double 0.2
    .size jacobi2d, .-jacobi2d
