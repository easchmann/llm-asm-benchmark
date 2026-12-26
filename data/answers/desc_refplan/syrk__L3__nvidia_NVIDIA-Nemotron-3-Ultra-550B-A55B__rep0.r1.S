.text
.globl syrk
.type syrk, @function
syrk:
    pushq %rbx
    pushq %r12
    pushq %r13

    /* rbx = m & -4 (multiple of 4) */
    movq %rsi, %rbx
    andq $-4, %rbx

    /* r13 = A base, r8 = row i of A, r9 = row i of C */
    movq %rcx, %r13          /* A base */
    movq %r13, %r8           /* row i of A */
    movq %rdx, %r9           /* row i of C */

    /* rcx = 8*m (row stride for A), r12 = 8*n (row stride for C) */
    movq %rsi, %rcx
    salq $3, %rcx            /* 8*m */
    movq %rdi, %r12
    salq $3, %r12            /* 8*n */

    xorq %rdx, %rdx          /* i = 0 */

.Louter:
    cmpq %rdi, %rdx
    jge .Louter_done

    xorq %r11, %r11          /* j = 0 */
    movq %r13, %r10          /* row j of A = A base */

.Linner:
    cmpq %rdx, %r11
    jg .Linner_done

    /* dot product of row i (r8) and row j (r10) */
    vxorpd %ymm2, %ymm2, %ymm2
    xorq %rax, %rax
    testq %rbx, %rbx
    jz .Lvector_done

.Lvector_loop:
    vmovupd (%r8, %rax, 8), %ymm3
    vmulpd (%r10, %rax, 8), %ymm3, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    addq $4, %rax
    cmpq %rbx, %rax
    jl .Lvector_loop

.Lvector_done:
    /* reduce ymm2 (4 lanes) to scalar in xmm2 */
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2

    /* scalar tail k = rbx .. m-1 */
    vxorpd %xmm3, %xmm3, %xmm3
    movq %rbx, %rax
    cmpq %rsi, %rax
    jge .Lscalar_done

.Lscalar_loop:
    vmovsd (%r8, %rax, 8), %xmm4
    vmulsd (%r10, %rax, 8), %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    incq %rax
    cmpq %rsi, %rax
    jl .Lscalar_loop

.Lscalar_done:
    vaddsd %xmm3, %xmm2, %xmm2        /* xmm2 = dot product */

    /* C[i][j] = beta * C[i][j] + alpha * dot */
    vmovsd (%r9, %r11, 8), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3        /* beta * C[i][j] */
    vmulsd %xmm0, %xmm2, %xmm2        /* alpha * dot */
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%r9, %r11, 8)

    incq %r11
    addq %rcx, %r10                   /* next row of A */
    jmp .Linner

.Linner_done:
    addq %rcx, %r8                    /* next row of A */
    addq %r12, %r9                    /* next row of C */
    incq %rdx                         /* i++ */
    jmp .Louter

.Louter_done:
    popq %r13
    popq %r12
    popq %rbx
    vzeroupper
    ret

.size syrk, .-syrk
