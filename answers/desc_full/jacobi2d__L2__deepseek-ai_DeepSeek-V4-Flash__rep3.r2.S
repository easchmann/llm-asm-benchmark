    .text
    .globl jacobi2d
    .type jacobi2d, @function

jacobi2d:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp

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

    /* Test if n >= 4 for vectorization */
    cmp     $4, %r14
    jl      .scalar_loop

    /* Vectorized version using AVX2 */
    mov     %r15, %rcx
    test    %rcx, %rcx
    jle     .done

.outer_loop_avx:
    /* Process rows i = 1 to n-2 */
    mov     %rax, %rbx        /* offset for row i (starting at row 1) */
    
.row_loop_avx:
    cmp     %r10, %rbx        /* if row >= n-1, done rows */
    jge     .next_tstep_avx

    /* Process columns j = 1 to n-2, 4 at a time */
    mov     $1, %r8           /* j = 1 */
    mov     %r11, %r9         /* n-2 */
    add     $1, %r9           /* n-1, max j */

.col_loop_avx:
    /* Check if 4 more columns fit: j+3 <= n-2 means j <= n-5 */
    mov     %r11, %rdi
    sub     $3, %rdi          /* n-5 */
    cmp     %rdi, %r8
    jg      .col_loop_scalar_tail

    /* Compute offset for A[i][j] */
    mov     %rbx, %rax
    add     %r8, %rax         /* i*n + j */
    
    /* A[i][j-1], A[i][j], A[i][j+1], A[i][j+2], A[i][j+3] */
    lea     -1(%rax), %rcx
    lea     (%r13,%rcx,8), %rsi     /* A + (i*n+j-1)*8 */
    vmovupd (%rsi), %ymm1            /* A[i][j-1..j+2] */
    
    lea     (%r13,%rax,8), %rsi
    vmovupd (%rsi), %ymm0            /* A[i][j..j+3] */
    
    lea     1(%rax), %rcx
    lea     (%r13,%rcx,8), %rsi
    vmovupd (%rsi), %ymm2            /* A[i][j+1..j+4] */
    
    /* A[i+1][j..j+3] */
    mov     %rax, %rcx
    add     %r14, %rcx
    lea     (%r13,%rcx,8), %rsi
    vmovupd (%rsi), %ymm3
    
    /* A[i-1][j..j+3] */
    mov     %rax, %rcx
    sub     %r14, %rcx
    lea     (%r13,%rcx,8), %rsi
    vmovupd (%rsi), %ymm4

    /* Compute B = 0.2*(sum) */
    vaddpd  %ymm1, %ymm0, %ymm5
    vaddpd  %ymm2, %ymm5, %ymm5
    vaddpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmulpd  .Ltwo_fifth(%rip), %ymm5, %ymm5

    /* Store B[i][j..j+3] */
    lea     (%r12,%rax,8), %rsi
    vmovupd %ymm5, (%rsi)

    /* Now compute A from B */
    /* B[i][j-1..j+2] */
    lea     -1(%rax), %rcx
    lea     (%r12,%rcx,8), %rsi
    vmovupd (%rsi), %ymm1
    
    /* B[i][j..j+3] */
    lea     (%r12,%rax,8), %rsi
    vmovupd (%rsi), %ymm0
    
    /* B[i][j+1..j+4] */
    lea     1(%rax), %rcx
    lea     (%r12,%rcx,8), %rsi
    vmovupd (%rsi), %ymm2
    
    /* B[i+1][j..j+3] */
    mov     %rax, %rcx
    add     %r14, %rcx
    lea     (%r12,%rcx,8), %rsi
    vmovupd (%rsi), %ymm3
    
    /* B[i-1][j..j+3] */
    mov     %rax, %rcx
    sub     %r14, %rcx
    lea     (%r12,%rcx,8), %rsi
    vmovupd (%rsi), %ymm4

    /* Compute A = 0.2*(sum) */
    vaddpd  %ymm1, %ymm0, %ymm5
    vaddpd  %ymm2, %ymm5, %ymm5
    vaddpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmulpd  .Ltwo_fifth(%rip), %ymm5, %ymm5

    /* Store A[i][j..j+3] */
    lea     (%r13,%rax,8), %rsi
    vmovupd %ymm5, (%rsi)

    /* Advance j by 4 */
    add     $4, %r8
    jmp     .col_loop_avx

.col_loop_scalar_tail:
    /* Process remaining columns */
    cmp     %r11, %r8
    jg      .row_loop_avx_done

.scalar_col_avx_tail:
    /* Same scalar code as below, but using current j */
    mov     %rbx, %rax
    add     %r8, %rax
    
    /* scalar B computation */
    movsd   (%r13,%rax,8), %xmm0
    lea     -1(%rax), %rcx
    movsd   (%r13,%rcx,8), %xmm1
    lea     1(%rax), %rcx
    movsd   (%r13,%rcx,8), %xmm2
    mov     %rax, %rcx
    add     %r14, %rcx
    movsd   (%r13,%rcx,8), %xmm3
    mov     %rax, %rcx
    sub     %r14, %rcx
    movsd   (%r13,%rcx,8), %xmm4
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   .Ltwo_fifth_scalar(%rip), %xmm0
    movsd   %xmm0, (%r12,%rax,8)
    
    /* scalar A computation from B */
    movsd   (%r12,%rax,8), %xmm0
    lea     -1(%rax), %rcx
    movsd   (%r12,%rcx,8), %xmm1
    lea     1(%rax), %rcx
    movsd   (%r12,%rcx,8), %xmm2
    mov     %rax, %rcx
    add     %r14, %rcx
    movsd   (%r12,%rcx,8), %xmm3
    mov     %rax, %rcx
    sub     %r14, %rcx
    movsd   (%r12,%rcx,8), %xmm4
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   .Ltwo_fifth_scalar(%rip), %xmm0
    movsd   %xmm0, (%r13,%rax,8)
    
    inc     %r8
    jmp     .col_loop_scalar_tail

.row_loop_avx_done:
    /* Move to next row */
    add     %r14, %rbx
    jmp     .row_loop_avx

.next_tstep_avx:
    dec     %r15
    jnz     .outer_loop_avx
    jmp     .done

.scalar_loop:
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
    cmp     %r11, %r8           /* j <= n-2 */
    jg      .scalar_next_row

    /* Compute B[i][j] */
    mov     %rbx, %rax
    imul    %r14, %rax
    add     %r8, %rax           /* offset = i*n + j */
    mov     %rax, %rdi

    /* A[i][j] */
    movsd   (%r13,%rdi,8), %xmm0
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
    movsd   %xmm0, (%r12,%rdi,8)

    /* Compute A[i][j] from B */
    movsd   (%r12,%rdi,8), %xmm0
    mov     %rdi, %rsi
    dec     %rsi
    movsd   (%r12,%rsi,8), %xmm1
    mov     %rdi, %rsi
    inc     %rsi
    movsd   (%r12,%rsi,8), %xmm2
    mov     %rdi, %rsi
    add     %r14, %rsi
    movsd   (%r12,%rsi,8), %xmm3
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
    .double 0.2, 0.2, 0.2, 0.2
    .align 8
.Ltwo_fifth_scalar:
    .double 0.2
    .size jacobi2d, .-jacobi2d
