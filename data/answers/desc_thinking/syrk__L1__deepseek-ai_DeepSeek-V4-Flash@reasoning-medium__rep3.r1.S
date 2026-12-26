    .text
    .globl syrk
syrk:
    /* Prologue */
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Save arguments */
    movq %rdi, %r12        /* n */
    movq %rsi, %r13        /* m */
    movq %rdx, %rbx        /* C */
    movq %rcx, %r14        /* A */
    movsd %xmm0, %xmm12    /* alpha */
    movsd %xmm1, %xmm13    /* beta */

    /* i = 0 */
    xorl %r8d, %r8d

.Li_loop:
    cmpq %r12, %r8
    jge .Lend

    /* A_row_i = A + i * m * 8 */
    movq %r13, %rax
    imulq %r8, %rax
    shlq $3, %rax
    addq %r14, %rax
    movq %rax, %r15        /* r15 = A_row_i */

    /* C_row_i = C + i * n * 8 */
    movq %r12, %rax
    imulq %r8, %rax
    shlq $3, %rax
    addq %rbx, %rax
    movq %rax, %rbp        /* rbp = C_row_i */

    /* j = 0 */
    xorl %r9d, %r9d

.Lj_loop:
    cmpq %r9, %r8
    jl .Lnext_i

    /* A_row_j = A + j * m * 8 */
    movq %r13, %rax
    imulq %r9, %rax
    shlq $3, %rax
    addq %r14, %rax        /* rax = A_row_j */

    movq %r15, %rsi        /* rsi = A_row_i */
    movq %rax, %rdi        /* rdi = A_row_j */

    vxorpd %ymm0, %ymm0, %ymm0
    xorl %r10d, %r10d      /* k = 0 */
    movq %r13, %rcx        /* rcx = m */

    cmpq $4, %rcx
    jl .Ldot_scalar_prep

.Ldot_vec_loop:
    leaq 4(%r10), %rax
    cmpq %rax, %rcx
    jl .Ldot_vec_done

    vmovupd (%rsi,%r10,8), %ymm1
    vmovupd (%rdi,%r10,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $4, %r10
    jmp .Ldot_vec_loop

.Ldot_vec_done:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    jmp .Ldot_scalar_loop

.Ldot_scalar_prep:
    vxorpd %xmm0, %xmm0, %xmm0

.Ldot_scalar_loop:
    cmpq %r10, %rcx
    jle .Ldot_end

    movsd (%rsi,%r10,8), %xmm1
    movsd (%rdi,%r10,8), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    incq %r10
    jmp .Ldot_scalar_loop

.Ldot_end:
    /* dot is in xmm0[0] */
    movsd (%rbp,%r9,8), %xmm1   /* C[i][j] */
    mulsd %xmm13, %xmm1         /* beta * C[i][j] */
    mulsd %xmm12, %xmm0         /* alpha * dot */
    addsd %xmm1, %xmm0          /* plus */
    movsd %xmm0, (%rbp,%r9,8)   /* store */

    incq %r9
    jmp .Lj_loop

.Lnext_i:
    incq %r8
    jmp .Li_loop

.Lend:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
