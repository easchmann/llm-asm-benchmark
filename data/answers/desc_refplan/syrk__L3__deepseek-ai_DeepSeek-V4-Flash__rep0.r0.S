    .text
    .globl syrk
    .type syrk, @function

syrk:
    pushq %rbx
    vzeroupper

    /* Compute m & -4 for the vector loop bound */
    movq %rsi, %rbx
    andq $-4, %rbx

    /* r9 = C, we'll advance it after each row */
    movq %rdx, %r9

    /* outer loop over i (rdx as index) */
    xorl %edx, %edx         /* i = 0 */
.Lrow_loop:
    cmpq %rdi, %rdx
    jge .Ldone

    /* r8 = row i of A */
    movq %rcx, %r8
    imulq $8, %rsi, %rax
    imulq %rdx, %rax
    addq %rax, %r8

    /* inner loop over j (r11) from 0 to i */
    xorl %r11d, %r11d      /* j = 0 */
.Lcol_loop:
    cmpq %rdx, %r11
    jg .Lnext_row

    /* r10 = row j of A */
    movq %rcx, %r10
    imulq $8, %rsi, %rax
    imulq %r11, %rax
    addq %rax, %r10

    /* vector dot product */
    vxorpd %ymm2, %ymm2, %ymm2
    xorl %eax, %eax         /* k = 0 */
    cmpq %rbx, %rax
    jge .Lscalar_tail

.Lvec_loop:
    vmovupd (%r8,%rax,8), %ymm3
    vmovupd (%r10,%rax,8), %ymm4
    vmulpd %ymm4, %ymm3, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    addq $4, %rax
    cmpq %rbx, %rax
    jl .Lvec_loop

    /* reduce ymm2 to scalar d in xmm2 */
    vperm2f128 $1, %ymm2, %ymm2, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    vhaddpd %ymm2, %ymm2, %ymm2
    vmovddup %ymm2, %ymm2      /* upper lane duplicated for reduce */
    vperm2f128 $1, %ymm2, %ymm2, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    /* now xmm2 has scalar sum */

.Lscalar_tail:
    cmpq %rsi, %rax
    jge .Lapply_beta
.Ltail_loop:
    vmovsd (%r8,%rax,8), %xmm3
    vmovsd (%r10,%rax,8), %xmm4
    vmulsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    incq %rax
    cmpq %rsi, %rax
    jl .Ltail_loop

.Lapply_beta:
    /* d is in xmm2 */
    movq %r9, %rax          /* C + 8*j */
    imulq $8, %r11, %rcx
    addq %rcx, %rax

    vmovsd (%rax), %xmm3    /* C[i][j] */
    vmulsd %xmm1, %xmm3, %xmm3   /* beta * C */
    vmulsd %xmm0, %xmm2, %xmm2    /* alpha * d */
    vaddsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%rax)

    incq %r11
    jmp .Lcol_loop

.Lnext_row:
    addq $8, %rdi, %rax     /* 8*n */
    addq %rax, %r9
    incq %rdx
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    popq %rbx
    ret
    .size syrk, .-syrk
