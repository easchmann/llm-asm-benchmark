.text
.globl heat3d
.type  heat3d, @function

.Lc_quarter:
    .long 0x00000000
    .long  0x3FB00000

heat3d:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    mov    %rsi, %r15              /* r15 = n */
    lea    (%rdi, %rdi), %rdi     /* rdi = 2 * tsteps */

    /* r14 = 8n */
    lea    (%r15, %r15), %r14
    lea    (%r14, %r14), %r14
    lea    (%r14, %r14), %r14

    /* r13 = 8n^2 */
    mov    %r14, %r13
    imul   %r15, %r13

    vmovddup  .Lc_quarter(%rip), %ymm15

    /* rdx/rcx -> i=1 plane */
    lea    (%rdx, %r13), %rdx
    lea    (%rcx, %r13), %rcx

    lea    (%r15, $-2), %r11      /* r11 = n-2 */

.Lhalf:
    /* i-loop: i_count = n-2, r12 holds it */
    mov    %r11, %r12

.Li:
    /* j-loop: j_count = n-2 */
    mov    %r11, %r10
    /* Current j=1 line: rdx + r14 (src), rcx + r14 (dst) */
    lea    (%rdx, %r14), %rax     /* src center line */
    lea    (%rcx, %r14), %r12     /* dst center line -- OVERWRITES r12 (i_count)! */
    /* Fix: save i_count in r8 */
    mov    %r12, %r8              /* r8 = i_count (was n-2) */

.Lj:
    /* k-loop: k from 1 to n-2 */
    mov    $1, %r9                /* k = 1 */

.Lk:
    /* offset = 8*k */
    mov    %r9, %r10
    imul   $8, %r10

    /* Load 6 neighbors + center */
    movsd  (%rax, %r10),       %xmm0   /* c = A[i][j][k] */
    movsd  (%rax, %r13, %r10), %xmm1   /* A[i+1][j][k] */
    movsd  (%rax, -%r13, %r10), %xmm2  /* A[i-1][j][k] */
    movsd  (%rax, %r14, %r10), %xmm3   /* A[i][j+1][k] */
    movsd  (%rax, -%r14, %r10), %xmm4  /* A[i][j-1][k] */
    movsd  8(%rax, %r10),      %xmm5   /* A[i][j][k+1] */
    movsd  -8(%rax, %r10),     %xmm6   /* A[i][j][k-1] */

    /* d_i = xmm1 - 2*xmm0 + xmm2 */
    movsd  %xmm0, %xmm7
    addsd  %xmm7, %xmm7         /* 2c */
    addsd  %xmm2, %xmm1
    subsd  %xmm7, %xmm1         /* d_i */

    /* d_j = xmm3 - 2*xmm0 + xmm4 */
    movsd  %xmm0, %xmm7
    addsd  %xmm7, %xmm7         /* 2c */
    addsd  %xmm4, %xmm3
    subsd  %xmm7, %xmm3         /* d_j */

    /* d_k = xmm5 - 2*xmm0 + xmm6 */
    movsd  %xmm0, %xmm7
    addsd  %xmm7, %xmm7         /* 2c */
    addsd  %xmm6, %xmm5
    subsd  %xmm7, %xmm5         /* d_k */

    /* result = c + 0.125*(d_i + d_j + d_k) */
    addsd  %xmm3, %xmm1         /* d_i + d_j */
    addsd  %xmm5, %xmm1         /* d_i + d_j + d_k */
    mulsd  %xmm15, %xmm1        /* 0.125 * sum */
    addsd  %xmm0, %xmm1         /* c + 0.125*sum */

    movsd  %xmm1, (%r12, %r10)  /* store to B[i][j][k] */

    inc    %r9
    lea    (%r15, $-1), %r10
    cmp    %r9, %r10
    jle    .Lk

    /* Next j */
    dec    %r10                  /* j_count */
    jle    .Lj_done
    lea    (%rax, %r14), %rax    /* advance src line */
    lea    (%r12, %r14), %r12    /* advance dst line */
    jmp    .Lj
.Lj_done:
    /* Next i */
    dec    %r8                   /* i_count */
    jle    .Li_done
    lea    (%rdx, %r13), %rdx    /* advance src i-plane */
    lea    (%rcx, %r13), %rcx    /* advance dst i-plane */
    jmp    .Li
.Li_done:

    /* Swap src/dst for next half-step */
    xchg   %rdx, %rcx

    dec    %rdi
    jnz    .Lhalf

    vzeroupper
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret

.size heat3d, .-heat3d

.section .rodata
.p2align 3
.Lc_quarter:
    .long 0x00000000
    .long  0x3FB00000
