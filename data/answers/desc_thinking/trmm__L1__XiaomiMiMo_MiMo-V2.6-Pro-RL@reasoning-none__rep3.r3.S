.text
.globl trmm
trmm:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    cmpq $1, %rdi
    jl .Ldone
    cmpq $1, %rsi
    jl .Ldone

    vmovsd %xmm0, %xmm0, %xmm15    /* alpha, zero-extended to ymm/xmm15 safe */

    movq %rdi, %r15                /* m */
    movq %rsi, %r14                /* n */
    movq %rcx, %r13                /* A base */
    movq %r8,  %r12                /* B base */

    leaq (,%r15,8), %r10           /* A row stride = 8*m */
    leaq (,%r14,8), %r11           /* B row stride = 8*n */

    xorl %ebp, %ebp                /* i = 0 */

.Lrow_loop:
    cmpq %r15, %rbp
    jge .Ldone

    /* rdi = &B[i][0] */
    movq %rbp, %rax
    imulq %r11, %rax
    leaq (%r12, %rax), %rdi

    /* rsi = &A[i+1][i] */
    movq %rbp, %rax
    addq $1, %rax
    imulq %r10, %rax
    leaq (%rax, %rbp, 8), %rax
    addq %r13, %rax
    movq %rax, %rsi

    /* r9 = m - 1 - i = number of k values */
    movq %r15, %r9
    subq %rbp, %r9
    subq $1, %r9

    xorl %ebx, %ebx                /* j = 0 */

.Lavx_try:
    movq %r14, %rax
    subq %rbx, %rax
    cmpq $4, %rax
    jl .Lscalar_loop

    /* r8 = &B[i][j] */
    leaq (%rdi, %rbx, 8), %r8
    vmovupd (%r8), %ymm4

    /* k-loop setup */
    movq %rsi, %rcx                /* A ptr */
    leaq (%r8, %r11), %rdx         /* B ptr = &B[i+1][j] */
    movq %r9, %rax                 /* k count */

.Lavx_k:
    testq %rax, %rax
    jz .Lavx_k_done
    vbroadcastsd (%rcx), %ymm3
    vmovupd (%rdx), %ymm2
    vmulpd %ymm2, %ymm3, %ymm2
    vaddpd %ymm2, %ymm4, %ymm4
    addq %r10, %rcx
    addq %r11, %rdx
    decq %rax
    jmp .Lavx_k

.Lavx_k_done:
    vbroadcastsd %xmm15, %ymm2
    vmulpd %ymm2, %ymm4, %ymm4
    vmovupd %ymm4, (%r8)

    addq $4, %rbx
    jmp .Lavx_try

.Lscalar_loop:
    cmpq %r14, %rbx
    jge .Lrow_end

    /* r8 = &B[i][j] */
    leaq (%rdi, %rbx, 8), %r8
    vmovsd (%r8), %xmm4

    /* k-loop setup */
    movq %rsi, %rcx
    leaq (%r8, %r11), %rdx
    movq %r9, %rax

.Lscalar_k:
    testq %rax, %rax
    jz .Lscalar_k_done
    vmovsd (%rcx), %xmm3
    vmulsd (%rdx), %xmm3, %xmm3
    vaddsd %xmm3, %xmm4, %xmm4
    addq %r10, %rcx
    addq %r11, %rdx
    decq %rax
    jmp .Lscalar_k

.Lscalar_k_done:
    vmulsd %xmm15, %xmm4, %xmm4
    vmovsd %xmm4, (%r8)

    incq %rbx
    jmp .Lscalar_loop

.Lrow_end:
    incq %rbp
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
