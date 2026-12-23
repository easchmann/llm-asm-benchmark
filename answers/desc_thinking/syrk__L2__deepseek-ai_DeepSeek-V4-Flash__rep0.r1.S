.text
.globl syrk
.type syrk, @function

/*
   Arguments:
   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta,
   rdx = C, rcx = A
*/

syrk:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    /* Save arguments */
    movq %rdi, %r12          /* r12 = n */
    movq %rsi, %r13          /* r13 = m */
    movq %rdx, %r14          /* r14 = C */
    movq %rcx, %r15          /* r15 = A */

    /* Pack alpha and beta into ymm8/ymm9 for vector use (broadcast) */
    vbroadcastsd %xmm0, %ymm8
    vbroadcastsd %xmm1, %ymm9

    /* Outer loop over i (0..n-1) */
    xorq %rbx, %rbx          /* i = 0 */
.Louter_i:
    cmpq %r12, %rbx
    jge .Ldone

    /* Pointer to C[i][0] = C + i*n */
    movq %r14, %rdx
    imulq %r12, %rbx
    addq %rbx, %rdx          /* rdx = &C[i][0] */
    subq %rbx, %rbx          /* restore i to rbx? Actually we messed it — fix later */

    /* We need i again: rsi = n, rbx = i. Reload properly */
    movq %r12, %rsi
    movq %rbx, %rdi_temp     /* save old i in a temp register quickly */
#error "This code has invalid references."

    /* Let's redesign: use r9=i, r8=j */
    movq %r12, %rsi           /* rsi = n */
    movq %rbx, %r9            /* r9 = i */
    movq %r9, %rcx            /* rcx = i (for pointer calc) */
    imulq %rsi, %rcx
    addq %r14, %rcx           /* rcx = &C[i][0] */

    /* Inner loop over j (0..i) */
    xorq %r8, %r8            /* j = 0 */
.Linner_j:
    cmpq %r9, %r8
    jg .Lnext_i

    /* Compute dot product of A[i][*] and A[j][*] */
    /* pA_i = A + i*m, pA_j = A + j*m */
    movq %r15, %rax
    imulq %r13, %r9
    addq %rax, %r9           /* pA_i */
    movq %r15, %rbp
    imulq %r13, %r8
    addq %rbp, %r8           /* pA_j */

    /* vector loop over k (0..m-1) with 4 elements at a time */
    xorq %r10, %r10          /* k = 0 */
    vxorpd %ymm10, %ymm10, %ymm10   /* sum = 0 (4 doubles) */
    xorq %r11, %r11          /* tail counter */
    movq %r13, %r11

    /* Main loop: while k+4 <= m */
.Lvec_loop:
    cmpq $4, %r11
    jl .Lscalar_tail
    vmovupd (%r9,%r10,8), %ymm11   /* A[i][k..k+3] */
    vmovupd (%r8,%r10,8), %ymm12   /* A[j][k..k+3] */
    vmulpd %ymm12, %ymm11, %ymm13
    vaddpd %ymm13, %ymm10, %ymm10
    addq $4, %r10
    subq $4, %r11
    jmp .Lvec_loop

.Lscalar_tail:
    /* scalar remainder (0..3 elements) */
    vxorpd %xmm14, %xmm14, %xmm14
.Lscalar_loop:
    cmpq $0, %r11
    jle .Lend_dot
    movsd (%r9,%r10,8), %xmm15
    mulsd (%r8,%r10,8), %xmm15
    addsd %xmm15, %xmm14
    incq %r10
    decq %r11
    jmp .Lscalar_loop

.Lend_dot:
    /* horizontal sum of ymm10 (4 doubles) + scalar tail */
    vextractf128 $1, %ymm10, %xmm16
    vaddpd %xmm16, %xmm10, %xmm17   /* xmm17 = sum of 8 doubles? No, we need 4+1+tail */
    /* Actually we need simpler: */
    vhaddpd %ymm10, %ymm10, %ymm10
    vhaddpd %ymm10, %ymm10, %ymm10
    vextractf128 $1, %ymm10, %xmm16
    vaddsd %xmm16, %xmm10, %xmm17   /* xmm17 = dot product */
    vaddsd %xmm14, %xmm17, %xmm17   /* add scalar tail */

    /* C[i][j] = alpha * dot + beta * C[i][j] */
    movsd (%rcx,%r8,8), %xmm18
    mulsd %xmm9, %xmm18
    mulsd %xmm8, %xmm17
    addsd %xmm18, %xmm17
    movsd %xmm17, (%rcx,%r8,8)

    /* Next j */
    incq %r8
    /* Restore i for pointer calc */
    movq %r9, %rcx
    imulq %rsi, %rcx
    addq %r14, %rcx
    jmp .Linner_j

.Lnext_i:
    incq %rbx
    movq %rbx, %r9
    jmp .Louter_i

.Ldone:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size syrk, .-syrk
