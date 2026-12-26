    .text
    .globl jacobi2d
    .type jacobi2d, @function

jacobi2d:
    /* System V ABI: rdi=tsteps, rsi=n, rdx=A, rcx=B */
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    /* Save tsteps, n, A, B */
    mov    %rdi, %r12          /* tsteps */
    mov    %rsi, %r13          /* n */
    mov    %rdx, %r14          /* A */
    mov    %rcx, %r15          /* B */

    vzeroupper

    /* Load constant 0.2 into ymm15 (all 4 lanes of double) */
    vbroadcastsd .Lfpoint2(%rip), %ymm15
    movsd  .Lfpoint2(%rip), %xmm14    /* scalar version for tail */

    /* Outer time loop: t = 0 .. tsteps-1 */
    xor    %rbx, %rbx          /* t = 0 */
.t_loop:
    cmp    %r12, %rbx
    jae    .done

    /* ========== Sweep 1: A -> B ========== */
    /* For i = 1 .. n-2 */
    mov    $1, %r9             /* i = 1 */
.s1_i_loop:
    mov    %r13, %rax
    dec    %rax                /* rax = n-1 */
    cmp    %rax, %r9
    jae    .s1_i_done

    /* row_base = i*n, used for both A row and B row */
    mov    %r9, %rsi
    imul   %r13, %rsi          /* rsi = i*n */
    lea    (%r14, %rsi, 8), %r10   /* r10 = A + i*n*8 */
    lea    (%r15, %rsi, 8), %r11   /* r11 = B + i*n*8 */

    /* rdx = 8*n (row stride in bytes) */
    mov    %r13, %rdx
    shl    $3, %rdx            /* rdx = 8*n */
    /* rbp = -8*n */
    mov    %rdx, %rbp
    neg    %rbp

    /* Vectorized inner loop: j = 1, 5, 9, ...  (process 4 columns at a time) */
    mov    $1, %rax            /* j = 1 */
    /* vectorized limit: we need j+4 <= n-1, i.e., j <= n-5 */
    mov    %r13, %rdi
    sub    $5, %rdi            /* rdi = n-5 */
.s1_j_vec:
    cmp    %rdi, %rax
    ja     .s1_j_scalar

    /* Load A[i*n + j .. j+3] */
    vmovupd (%r10, %rax, 8), %ymm0
    /* A[i*n + (j-1) .. j+2] */
    vmovupd -8(%r10, %rax, 8), %ymm1
    /* A[i*n + (j+1) .. j+4] */
    vmovupd 8(%r10, %rax, 8), %ymm2
    /* A[(i+1)*n + j .. j+3] */
    lea    (%r10, %rdx, 1), %rcx
    vmovupd (%rcx, %rax, 8), %ymm3
    /* A[(i-1)*n + j .. j+3] */
    lea    (%r10, %rbp, 1), %rcx
    vmovupd (%rcx, %rax, 8), %ymm4

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0

    vmovupd %ymm0, (%r11, %rax, 8)

    add    $4, %rax
    jmp    .s1_j_vec

.s1_j_scalar:
    /* Scalar tail: j = rax .. n-2 */
    mov    %r13, %rdi
    dec    %rdi
    dec    %rdi                /* rdi = n-2 */
.s1_j_scalar_loop:
    cmp    %rdi, %rax
    ja     .s1_i_next

    movsd  (%r10, %rax, 8), %xmm0
    addsd  -8(%r10, %rax, 8), %xmm0
    addsd  8(%r10, %rax, 8), %xmm0
    lea    (%r10, %rdx, 1), %rcx
    addsd  (%rcx, %rax, 8), %xmm0
    lea    (%r10, %rbp, 1), %rcx
    addsd  (%rcx, %rax, 8), %xmm0
    mulsd  %xmm14, %xmm0
    movsd  %xmm0, (%r11, %rax, 8)

    inc    %rax
    jmp    .s1_j_scalar_loop

.s1_i_next:
    inc    %r9
    jmp    .s1_i_loop

.s1_i_done:

    /* ========== Sweep 2: B -> A ========== */
    mov    $1, %r9             /* i = 1 */
.s2_i_loop:
    mov    %r13, %rax
    dec    %rax                /* rax = n-1 */
    cmp    %rax, %r9
    jae    .s2_i_done

    mov    %r9, %rsi
    imul   %r13, %rsi          /* rsi = i*n */
    lea    (%r15, %rsi, 8), %r10   /* r10 = B + i*n*8 */
    lea    (%r14, %rsi, 8), %r11   /* r11 = A + i*n*8 */

    mov    %r13, %rdx
    shl    $3, %rdx            /* rdx = 8*n */
    mov    %rdx, %rbp
    neg    %rbp                /* rbp = -8*n */

    mov    $1, %rax            /* j = 1 */
    mov    %r13, %rdi
    sub    $5, %rdi            /* rdi = n-5 */
.s2_j_vec:
    cmp    %rdi, %rax
    ja     .s2_j_scalar

    vmovupd (%r10, %rax, 8), %ymm0
    vmovupd -8(%r10, %rax, 8), %ymm1
    vmovupd 8(%r10, %rax, 8), %ymm2
    lea    (%r10, %rdx, 1), %rcx
    vmovupd (%rcx, %rax, 8), %ymm3
    lea    (%r10, %rbp, 1), %rcx
    vmovupd (%rcx, %rax, 8), %ymm4

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0

    vmovupd %ymm0, (%r11, %rax, 8)

    add    $4, %rax
    jmp    .s2_j_vec

.s2_j_scalar:
    mov    %r13, %rdi
    dec    %rdi
    dec    %rdi                /* rdi = n-2 */
.s2_j_scalar_loop:
    cmp    %rdi, %rax
    ja     .s2_i_next

    movsd  (%r10, %rax, 8), %xmm0
    addsd  -8(%r10, %rax, 8), %xmm0
    addsd  8(%r10, %rax, 8), %xmm0
    lea    (%r10, %rdx, 1), %rcx
    addsd  (%rcx, %rax, 8), %xmm0
    lea    (%r10, %rbp, 1), %rcx
    addsd  (%rcx, %rax, 8), %xmm0
    mulsd  %xmm14, %xmm0
    movsd  %xmm0, (%r11, %rax, 8)

    inc    %rax
    jmp    .s2_j_scalar_loop

.s2_i_next:
    inc    %r9
    jmp    .s2_i_loop

.s2_i_done:

    inc    %rbx
    jmp    .t_loop

.done:
    vzeroupper

    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret

    .size jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.Lfpoint2:
    .quad 0x3fc999999999999a   /* 0.2 as double */
