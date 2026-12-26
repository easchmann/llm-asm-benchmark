.section .text
.globl syrk
.type syrk, @function

syrk:
    /* Save callee-saved registers */
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Reserve space for alpha and beta */
    subq $16, %rsp
    vmovsd %xmm0, (%rsp)      /* store alpha */
    vmovsd %xmm1, 8(%rsp)     /* store beta */

    /* Move arguments to persistent registers */
    movq %rdi, %r12           /* r12 = n */
    movq %rsi, %r13           /* r13 = m */
    movq %rdx, %r14           /* r14 = C */
    movq %rcx, %r15           /* r15 = A */

    /* i = 0 */
    xorl %ebx, %ebx

.Li_loop:
    cmpq %r12, %rbx
    jge .Lend

    /* row_i_ptr = A + i*m*8 */
    movq %rbx, %rax
    imulq %r13, %rax
    shlq $3, %rax
    addq %r15, %rax
    movq %rax, %r9            /* r9 = A + i*m*8 */

    /* C_i_ptr = C + i*n*8 */
    movq %rbx, %rax
    imulq %r12, %rax
    shlq $3, %rax
    addq %r14, %rax
    movq %rax, %r10           /* r10 = C + i*n*8 */

    /* j = 0 */
    xorl %ebp, %ebp

.Lj_loop:
    cmpq %rbx, %rbp
    ja .Ldone_j

    /* row_j_ptr = A + j*m*8 */
    movq %rbp, %rax
    imulq %r13, %rax
    shlq $3, %rax
    addq %r15, %rax
    movq %rax, %r11           /* r11 = A + j*m*8 */

    /* Dot product: sum = row_i * row_j */
    vxorpd %ymm0, %ymm0, %ymm0

    /* k = 0 */
    xorl %r8d, %r8d

    /* Main vector loop: while k+4 <= m */
    movq %r13, %rsi
    subq $4, %rsi
    cmpq %rsi, %r8
    jg .Ltail_dot

.Ldot_main:
    movq %r8, %rcx
    shlq $3, %rcx

    vmovupd (%r9,%rcx), %ymm1
    vmovupd (%r11,%rcx), %ymm2
    vmulpd %ymm1, %ymm2, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0

    addq $4, %r8
    cmpq %rsi, %r8
    jle .Ldot_main

.Ltail_dot:
    /* Reduce the 4 partial sums to one scalar */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    /* Tail loop for remaining k */
    cmpq %r13, %r8
    jge .Ldone_dot

.Ltail_loop:
    movq %r8, %rcx
    shlq $3, %rcx
    vmovsd (%r9,%rcx), %xmm1
    vmovsd (%r11,%rcx), %xmm2
    vmulsd %xmm1, %xmm2, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0

    incq %r8
    cmpq %r13, %r8
    jl .Ltail_loop

.Ldone_dot:
    /* Compute alpha*sum + beta*C[i,j] */
    movq %rbp, %rcx
    shlq $3, %rcx

    vmovsd (%rsp), %xmm4      /* alpha */
    vmulsd %xmm4, %xmm0, %xmm1
    vmovsd (%r10,%rcx), %xmm2 /* C[i,j] */
    vmovsd 8(%rsp), %xmm5     /* beta */
    vmulsd %xmm5, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%r10,%rcx)

    /* j++ */
    incq %rbp
    jmp .Lj_loop

.Ldone_j:
    /* i++ */
    incq %rbx
    jmp .Li_loop

.Lend:
    /* Restore stack */
    addq $16, %rsp

    /* Restore callee-saved integer registers */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp

    /* Avoid AVX-SSE transition penalty */
    vzeroupper
    ret

.size syrk, .-syrk
