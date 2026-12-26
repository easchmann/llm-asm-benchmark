    .text
    .globl bicg
    .type bicg, @function

/* 
    void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
    rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, stack+8=r
*/
bicg:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load arguments into persistent registers */
    movq    %rdi, %rbx          /* m */
    movq    %rsi, %rbp          /* n */
    movq    %rdx, %r12          /* A */
    movq    %rcx, %r15          /* s */
    movq    %r8,  %r10          /* q */
    movq    %r9,  %r13          /* p */
    movq    56(%rsp), %r14      /* r (6 pushes = 48 bytes, +8 for return addr = 56) */

    /* ----------------------  Compute s = A^T r ---------------------- */
    /* First zero entire s array, length m */
    xorl    %eax, %eax          /* use rax as loop index for zeroing */

.L_zero_s:
    cmpq    %rbx, %rax
    jge     .L_zero_s_done
    /* Vector store if 4 or more elements remain */
    leaq    4(%rax), %rcx
    cmpq    %rbx, %rcx
    jg      .L_zero_s_scalar
    leaq    (%r15,%rax,8), %rcx
    vxorps  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx)
    addq    $4, %rax
    jmp     .L_zero_s
.L_zero_s_scalar:
    leaq    (%r15,%rax,8), %rcx
    movq    $0, (%rcx)
    incq    %rax
    jmp     .L_zero_s
.L_zero_s_done:

    /* Main column-block loop for s: for (b=0; b+4<=m; b+=4) */
    xorl    %r8d, %r8d              /* b = 0 */
.L_s_col_loop:
    leaq    4(%r8), %r9
    cmpq    %rbx, %r9
    jg      .L_s_scalar_tail        /* if 4 more columns don't fit, tail */

    /* zero accumulator for this block */
    vxorps  %ymm0, %ymm0, %ymm0

    /* inner row loop: for (i=0; i<n; i++) */
    xorl    %r11d, %r11d            /* i = 0 */
    movq    %r12, %rax              /* rowptr = A */
.L_s_row_loop:
    cmpq    %rbp, %r11
    jge     .L_s_row_done

    /* load r[i] and broadcast */
    vmovsd  (%r14,%r11,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    /* load 4 doubles from A[i*m + b] */
    vmovupd (%rax,%r8,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    /* next row: rowptr += m*8 */
    leaq    (%rax,%rbx,8), %rax
    incq    %r11
    jmp     .L_s_row_loop
.L_s_row_done:

    /* store 4 results to s[b..b+3] */
    vmovupd %ymm0, (%r15,%r8,8)

    /* next block */
    addq    $4, %r8
    jmp     .L_s_col_loop

.L_s_scalar_tail:
    /* scalar remainder columns: for (j = m-(m%4); j<m; j++) */
    movq    %rbx, %r8
    andq    $3, %r8                 /* r8 = m%4 */
    movq    %rbx, %r9
    subq    %r8, %r9                /* r9 = m - m%4 = start of tail */
    cmpq    %rbx, %r9
    jge     .L_s_done

.L_s_tail_loop:
    /* sum = 0 */
    vxorpd  %xmm0, %xmm0, %xmm0
    xorl    %r11d, %r11d            /* i = 0 */
    movq    %r12, %rax              /* rowptr = A */
.L_s_tail_inner:
    cmpq    %rbp, %r11
    jge     .L_s_tail_inner_done
    vmovsd  (%rax,%r9,8), %xmm1     /* A[i*m + j] */
    vmovsd  (%r14,%r11,8), %xmm2     /* r[i] */
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    leaq    (%rax,%rbx,8), %rax
    incq    %r11
    jmp     .L_s_tail_inner
.L_s_tail_inner_done:
    vmovsd  %xmm0, (%r15,%r9,8)
    incq    %r9
    cmpq    %rbx, %r9
    jl      .L_s_tail_loop
.L_s_done:

    /* ----------------------  Compute q = A p ---------------------- */
    xorl    %r11d, %r11d            /* i = 0 */
.L_q_row_loop:
    cmpq    %rbp, %r11
    jge     .L_q_done

    /* zero accumulator */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %r8d, %r8d              /* j = 0 */
    /* rowptr = A + i*m*8 */
    movq    %r11, %rax
    imulq   %rbx, %rax
    shlq    $3, %rax
    addq    %r12, %rax              /* rax = A + i*m*8 */

    /* compute tail start once for this row */
    movq    %rbx, %rcx
    andq    $3, %rcx                /* rcx = m%4 */
    subq    %rcx, %rcx              /* rcx = m - (m%4) = tail start */

.L_q_col_loop:
    cmpq    %rcx, %r8
    jge     .L_q_scalar_tail

    vmovupd (%rax,%r8,8), %ymm1      /* A[i][j..j+3] */
    vmovupd (%r13,%r8,8), %ymm2      /* p[j..j+3] */
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    addq    $4, %r8
    jmp     .L_q_col_loop

.L_q_scalar_tail:
    /* horizontal sum ymm0 -> xmm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    /* now xmm0 has [a0+a2, a1+a3, a4+a6, a5+a7] */
    vshufpd $1, %xmm0, %xmm0, %xmm1  /* xmm1 = [a1+a3, a0+a2, ...] */
    vaddsd  %xmm1, %xmm0, %xmm0      /* xmm0 = sum of all 4 */

    /* scalar tail for this row */
.L_q_tail_inner:
    cmpq    %rbx, %r8
    jge     .L_q_tail_done
    vmovsd  (%rax,%r8,8), %xmm1
    vmovsd  (%r13,%r8,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r8
    jmp     .L_q_tail_inner
.L_q_tail_done:
    vmovsd  %xmm0, (%r10,%r11,8)     /* q[i] = result */

    incq    %r11
    jmp     .L_q_row_loop
.L_q_done:

    /* restore registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
.size bicg, .-bicg
