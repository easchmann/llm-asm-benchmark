/* x86-64 GEMM implementation (System V ABI, AT&T syntax) */
    .text
    .globl gemm
gemm:
    /* Save callee-saved registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Move arguments to callee-saved registers */
    movq    %rdi, %r12          /* ni */
    movq    %rsi, %r13          /* nj */
    movq    %rdx, %r14          /* nk */
    movq    %rcx, %r15          /* C */
    movq    %r8,  %rbx          /* A */
    movq    %r9,  %rbp          /* B */
    vmovsd  %xmm0, %xmm8        /* alpha */
    vmovsd  %xmm1, %xmm9        /* beta */

    /* Outer loop over i */
    xorl    %r8d, %r8d          /* i = 0 */
.Li_loop:
    cmpq    %r12, %r8
    jge     .Lend               /* if i >= ni, exit */

    /* Compute C_row = C + i*nj */
    movq    %r8, %rax
    imulq   %r13, %rax
    leaq    (%r15,%rax,8), %rdi

    /* Compute A_row = A + i*nk */
    movq    %r8, %rax
    imulq   %r14, %rax
    leaq    (%rbx,%rax,8), %rsi

    /* Inner loop over j in chunks of 4 */
    xorl    %r10d, %r10d        /* j = 0 */
.Lj_loop:
    /* Check if remaining j's >= 4 */
    movq    %r13, %rax
    subq    %r10, %rax
    cmpq    $4, %rax
    jl      .Lj_remainder

    /* Vector case: process j..j+3 */
    vxorpd  %ymm12, %ymm12, %ymm12   /* acc = 0 */

    /* Inner loop over k */
    xorl    %r11d, %r11d        /* k = 0 */
.Lk_loop_4:
    cmpq    %r14, %r11
    jge     .Lk_done_4

    /* a = A_row[k] * alpha */
    vmovsd  (%rsi,%r11,8), %xmm10
    vmulsd  %xmm8, %xmm10, %xmm10
    vbroadcastsd %xmm10, %ymm13

    /* B[k][j..j+3] */
    movq    %r11, %rax
    imulq   %r13, %rax
    addq    %r10, %rax
    leaq    (%rbp,%rax,8), %rcx
    vmovupd (%rcx), %ymm14

    /* acc += alpha * A_row[k] * B[k][j..j+3] */
    vmulpd  %ymm13, %ymm14, %ymm15
    vaddpd  %ymm15, %ymm12, %ymm12

    incq    %r11
    jmp     .Lk_loop_4

.Lk_done_4:
    /* C_row[j..j+3] = beta * C_row[j..j+3] + acc */
    leaq    (%rdi,%r10,8), %rcx
    vmovupd (%rcx), %ymm14
    vbroadcastsd %xmm9, %ymm13
    vmulpd  %ymm13, %ymm14, %ymm14
    vaddpd  %ymm14, %ymm12, %ymm12
    vmovupd %ymm12, (%rcx)

    addq    $4, %r10
    jmp     .Lj_loop

    /* Scalar remainder for j */
.Lj_remainder:
    cmpq    %r13, %r10
    jge     .Lnext_i

.Lj_remainder_loop:
    cmpq    %r13, %r10
    jge     .Lnext_i

    /* Compute C[i][j] with scalar dot product */
    vxorpd  %xmm12, %xmm12, %xmm12   /* sum = 0 */
    xorl    %r11d, %r11d             /* k = 0 */
.Lrem_k_loop:
    cmpq    %r14, %r11
    jge     .Lrem_k_done

    /* a = A_row[k] * alpha */
    vmovsd  (%rsi,%r11,8), %xmm10
    vmulsd  %xmm8, %xmm10, %xmm10

    /* B[k][j] */
    movq    %r11, %rax
    imulq   %r13, %rax
    addq    %r10, %rax
    leaq    (%rbp,%rax,8), %rcx
    vmovsd  (%rcx), %xmm14
    vmulsd  %xmm10, %xmm14, %xmm14
    vaddsd  %xmm14, %xmm12, %xmm12

    incq    %r11
    jmp     .Lrem_k_loop

.Lrem_k_done:
    /* C = beta * C + sum */
    leaq    (%rdi,%r10,8), %rcx
    vmovsd  (%rcx), %xmm14
    vmulsd  %xmm9, %xmm14, %xmm14
    vaddsd  %xmm14, %xmm12, %xmm12
    vmovsd  %xmm12, (%rcx)

    incq    %r10
    jmp     .Lj_remainder_loop

.Lnext_i:
    incq    %r8
    jmp     .Li_loop

.Lend:
    /* Epilogue */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
