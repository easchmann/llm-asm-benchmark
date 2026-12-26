.globl mm3
.type mm3, @function
mm3:
    /* Prologue: save callee-saved registers */
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Load stack arguments (7th to 12th) into callee-saved registers.
       Stack layout after 6 pushes: return address at 48(%rsp),
       7th arg (A) at 56(%rsp), 8th (B) at 64(%rsp), 9th (F) at 72(%rsp),
       10th (C) at 80(%rsp), 11th (D) at 88(%rsp), 12th (G) at 96(%rsp). */
    movq 56(%rsp), %rbx     /* A */
    movq 64(%rsp), %rbp     /* B */
    movq 72(%rsp), %r12     /* F */
    movq 80(%rsp), %r13     /* C */
    movq 88(%rsp), %r14     /* D */
    movq 96(%rsp), %r15     /* G */

    /* Allocate local stack frame (96 bytes) */
    subq $96, %rsp

    /* Local stack layout (relative to %rsp after subq):
       0:   saved E pointer
       8:   saved nl
       16:  saved nm
       24:  nj8 (nj*8)
       32:  nk8 (nk*8)
       40:  nl8 (nl*8)
       48:  nm8 (nm*8)
       56:  base1 (A_base / C_base / E_base)
       64:  base2 (E_base / F_base / G_base)
       72:  ptr   (B_ptr / D_ptr / F_ptr)
       80:  vec_count
       88:  remainder */

    /* Save E, nl, nm */
    movq %r9, 0(%rsp)       /* E (6th arg in %r9) */
    movq %rcx, 8(%rsp)      /* nl (4th arg in %rcx) */
    movq %r8, 16(%rsp)      /* nm (5th arg in %r8) */

    /* Compute strides */
    movq %rsi, %rax
    salq $3, %rax
    movq %rax, 24(%rsp)     /* nj8 */

    movq %rdx, %rax
    salq $3, %rax
    movq %rax, 32(%rsp)     /* nk8 */

    movq 8(%rsp), %rax      /* nl */
    salq $3, %rax
    movq %rax, 40(%rsp)     /* nl8 */

    movq 16(%rsp), %rax     /* nm */
    salq $3, %rax
    movq %rax, 48(%rsp)     /* nm8 */

    /* ================================================================
     * First multiplication: E = A * B   (ni x nj) = (ni x nk) * (nk x nj)
     *   ni = %rdi, nj = %rsi, nk = %rdx
     *   A = %rbx, B = %rbp, E = 0(%rsp)
     * ================================================================ */
    /* vec_count = nj/4, remainder = nj%4 */
    movq %rsi, %rax
    shrq $2, %rax
    movq %rax, 80(%rsp)     /* vec_count */
    movq %rsi, %rax
    andq $3, %rax
    movq %rax, 88(%rsp)     /* remainder */

    xorq %rax, %rax         /* i = 0 */
i_loop1:
    /* E_base = E + i * nj8 */
    movq 0(%rsp), %r10      /* E */
    movq 24(%rsp), %r11     /* nj8 */
    imulq %rax, %r11
    addq %r10, %r11
    movq %r11, 64(%rsp)     /* base2 = E_base */

    /* A_base = A + i * nk8 */
    movq %rbx, %r10         /* A */
    movq 32(%rsp), %r11     /* nk8 */
    imulq %rax, %r11
    addq %r10, %r11
    movq %r11, 56(%rsp)     /* base1 = A_base */

    /* B_ptr = B */
    movq %rbp, 72(%rsp)     /* ptr = B_ptr */

    /* Zero E row (vector part) */
    vxorpd %ymm0, %ymm0, %ymm0
    movq 80(%rsp), %r10     /* vec_count */
    testq %r10, %r10
    jz zero_vec_done1
    xorq %r8, %r8           /* byte offset = 0 */
    movq 64(%rsp), %r11     /* E_base */
zero_vec_loop1:
    vmovupd %ymm0, (%r11, %r8)
    addq $32, %r8
    decq %r10
    jnz zero_vec_loop1
zero_vec_done1:

    /* Scalar zero remainder */
    movq 88(%rsp), %r8      /* remainder */
    testq %r8, %r8
    jz zero_done1
    movq 80(%rsp), %r9      /* vec_count */
    salq $2, %r9            /* first scalar element index */
    movq 64(%rsp), %r10     /* E_base */
    vxorpd %xmm0, %xmm0, %xmm0
    movq %r8, %r8           /* counter in %r8 */
scalar_zero_loop1:
    vmovsd %xmm0, (%r10, %r9, 8)
    incq %r9
    decq %r8
    jnz scalar_zero_loop1
zero_done1:

    /* k loop */
    xorq %rcx, %rcx         /* k = 0 */
k_loop1:
    /* Load a = A_base[k] and broadcast */
    movq 56(%rsp), %r10     /* A_base */
    vmovsd (%r10, %rcx, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    /* Load B_ptr and E_base */
    movq 72(%rsp), %r11     /* B_ptr */
    movq 64(%rsp), %r10     /* E_base */

    /* Inner vector loop over j */
    movq 80(%rsp), %r8      /* vec_count */
    testq %r8, %r8
    jz inner_vec_done1
    xorq %r9, %r9           /* byte offset = 0 */
inner_vec_loop1:
    vmovupd (%r11, %r9), %ymm1         /* b */
    vmovupd (%r10, %r9), %ymm2         /* accum */
    vmulpd %ymm0, %ymm1, %ymm3         /* a * b */
    vaddpd %ymm3, %ymm2, %ymm2         /* accum + a*b */
    vmovupd %ymm2, (%r10, %r9)         /* store */
    addq $32, %r9
    decq %r8
    jnz inner_vec_loop1
inner_vec_done1:

    /* Scalar remainder */
    movq 88(%rsp), %r8      /* remainder */
    testq %r8, %r8
    jz inner_done1
    movq 80(%rsp), %r9      /* vec_count */
    salq $2, %r9            /* first scalar element index */
    movq 72(%rsp), %r10     /* B_ptr */
    movq 64(%rsp), %r11     /* E_base */
    movq %r8, %r8           /* counter in %r8 */
scalar_inner_loop1:
    vmovsd (%r10, %r9, 8), %xmm2         /* b */
    vmovsd (%r11, %r9, 8), %xmm1         /* accum */
    vmulsd %xmm0, %xmm2, %xmm2           /* b * a */
    vaddsd %xmm2, %xmm1, %xmm1           /* accum + b*a */
    vmovsd %xmm1, (%r11, %r9, 8)         /* store */
    incq %r9
    decq %r8
    jnz scalar_inner_loop1
inner_done1:

    /* Update B_ptr += nj8 */
    movq 72(%rsp), %r10
    addq 24(%rsp), %r10     /* nj8 */
    movq %r10, 72(%rsp)

    incq %rcx
    cmpq %rdx, %rcx         /* nk */
    jl k_loop1

    incq %rax
    cmpq %rdi, %rax         /* ni */
    jl i_loop1

    /* ================================================================
     * Second multiplication: F = C * D   (nj x nl) = (nj x nm) * (nm x nl)
     *   nj = %rsi, nl = 8(%rsp), nm = 16(%rsp)
     *   C = %r13, D = %r14, F = %r12
     * ================================================================ */
    /* vec_count = nl/4, remainder = nl%4 */
    movq 8(%rsp), %rax      /* nl */
    shrq $2, %rax
    movq %rax, 80(%rsp)     /* vec_count */
    movq 8(%rsp), %rax
    andq $3, %rax
    movq %rax, 88(%rsp)     /* remainder */

    xorq %rax, %rax         /* i = 0 */
i_loop2:
    /* F_base = F + i * nl8 */
    movq %r12, %r10         /* F */
    movq 40(%rsp), %r11     /* nl8 */
    imulq %rax, %r11
    addq %r10, %r11
    movq %r11, 64(%rsp)     /* base2 = F_base */

    /* C_base = C + i * nm8 */
    movq %r13, %r10         /* C */
    movq 48(%rsp), %r11     /* nm8 */
    imulq %rax, %r11
    addq %r10, %r11
    movq %r11, 56(%rsp)     /* base1 = C_base */

    /* D_ptr = D */
    movq %r14, 72(%rsp)     /* ptr = D_ptr */

    /* Zero F row (vector part) */
    vxorpd %ymm0, %ymm0, %ymm0
    movq 80(%rsp), %r10     /* vec_count */
    testq %r10, %r10
    jz zero_vec_done2
    xorq %r8, %r8
    movq 64(%rsp), %r11     /* F_base */
zero_vec_loop2:
    vmovupd %ymm0, (%r11, %r8)
    addq $32, %r8
    decq %r10
    jnz zero_vec_loop2
zero_vec_done2:

    /* Scalar zero remainder */
    movq 88(%rsp), %r8      /* remainder */
    testq %r8, %r8
    jz zero_done2
    movq 80(%rsp), %r9      /* vec_count */
    salq $2, %r9
    movq 64(%rsp), %r10     /* F_base */
    vxorpd %xmm0, %xmm0, %xmm0
    movq %r8, %r8
scalar_zero_loop2:
    vmovsd %xmm0, (%r10, %r9, 8)
    incq %r9
    decq %r8
    jnz scalar_zero_loop2
zero_done2:

    /* k loop */
    xorq %rcx, %rcx         /* k = 0 */
k_loop2:
    /* Load c = C_base[k] and broadcast */
    movq 56(%rsp), %r10     /* C_base */
    vmovsd (%r10, %rcx, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    /* Load D_ptr and F_base */
    movq 72(%rsp), %r11     /* D_ptr */
    movq 64(%rsp), %r10     /* F_base */

    /* Inner vector loop */
    movq 80(%rsp), %r8      /* vec_count */
    testq %r8, %r8
    jz inner_vec_done2
    xorq %r9, %r9
inner_vec_loop2:
    vmovupd (%r11, %r9), %ymm1
    vmovupd (%r10, %r9), %ymm2
    vmulpd %ymm0, %ymm1, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r10, %r9)
    addq $32, %r9
    decq %r8
    jnz inner_vec_loop2
inner_vec_done2:

    /* Scalar remainder */
    movq 88(%rsp), %r8      /* remainder */
    testq %r8, %r8
    jz inner_done2
    movq 80(%rsp), %r9      /* vec_count */
    salq $2, %r9
    movq 72(%rsp), %r10     /* D_ptr */
    movq 64(%rsp), %r11     /* F_base */
    movq %r8, %r8
scalar_inner_loop2:
    vmovsd (%r10, %r9, 8), %xmm2
    vmovsd (%r11, %r9, 8), %xmm1
    vmulsd %xmm0, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%r11, %r9, 8)
    incq %r9
    decq %r8
    jnz scalar_inner_loop2
inner_done2:

    /* Update D_ptr += nl8 */
    movq 72(%rsp), %r10
    addq 40(%rsp), %r10     /* nl8 */
    movq %r10, 72(%rsp)

    incq %rcx
    cmpq 16(%rsp), %rcx     /* nm */
    jl k_loop2

    incq %rax
    cmpq %rsi, %rax         /* nj */
    jl i_loop2

    /* ================================================================
     * Third multiplication: G = E * F   (ni x nl) = (ni x nj) * (nj x nl)
     *   ni = %rdi, nl = 8(%rsp), nj = %rsi
     *   E = 0(%rsp), F = %r12, G = %r15
     * ================================================================ */
    /* vec_count and remainder for nl (same as second mult) */
    movq 8(%rsp), %rax
    shrq $2, %rax
    movq %rax, 80(%rsp)
    movq 8(%rsp), %rax
    andq $3, %rax
    movq %rax, 88(%rsp)

    xorq %rax, %rax         /* i = 0 */
i_loop3:
    /* G_base = G + i * nl8 */
    movq %r15, %r10         /* G */
    movq 40(%rsp), %r11     /* nl8 */
    imulq %rax, %r11
    addq %r10, %r11
    movq %r11, 64(%rsp)     /* base2 = G_base */

    /* E_base = E + i * nj8 */
    movq 0(%rsp), %r10      /* E */
    movq 24(%rsp), %r11     /* nj8 */
    imulq %rax, %r11
    addq %r10, %r11
    movq %r11, 56(%rsp)     /* base1 = E_base */

    /* F_ptr = F */
    movq %r12, 72(%rsp)     /* ptr = F_ptr */

    /* Zero G row (vector part) */
    vxorpd %ymm0, %ymm0, %ymm0
    movq 80(%rsp), %r10     /* vec_count */
    testq %r10, %r10
    jz zero_vec_done3
    xorq %r8, %r8
    movq 64(%rsp), %r11     /* G_base */
zero_vec_loop3:
    vmovupd %ymm0, (%r11, %r8)
    addq $32, %r8
    decq %r10
    jnz zero_vec_loop3
zero_vec_done3:

    /* Scalar zero remainder */
    movq 88(%rsp), %r8      /* remainder */
    testq %r8, %r8
    jz zero_done3
    movq 80(%rsp), %r9      /* vec_count */
    salq $2, %r9
    movq 64(%rsp), %r10     /* G_base */
    vxorpd %xmm0, %xmm0, %xmm0
    movq %r8, %r8
scalar_zero_loop3:
    vmovsd %xmm0, (%r10, %r9, 8)
    incq %r9
    decq %r8
    jnz scalar_zero_loop3
zero_done3:

    /* k loop */
    xorq %rcx, %rcx         /* k = 0 */
k_loop3:
    /* Load e = E_base[k] and broadcast */
    movq 56(%rsp), %r10     /* E_base */
    vmovsd (%r10, %rcx, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    /* Load F_ptr and G_base */
    movq 72(%rsp), %r11     /* F_ptr */
    movq 64(%rsp), %r10     /* G_base */

    /* Inner vector loop */
    movq 80(%rsp), %r8      /* vec_count */
    testq %r8, %r8
    jz inner_vec_done3
    xorq %r9, %r9
inner_vec_loop3:
    vmovupd (%r11, %r9), %ymm1
    vmovupd (%r10, %r9), %ymm2
    vmulpd %ymm0, %ymm1, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r10, %r9)
    addq $32, %r9
    decq %r8
    jnz inner_vec_loop3
inner_vec_done3:

    /* Scalar remainder */
    movq 88(%rsp), %r8      /* remainder */
    testq %r8, %r8
    jz inner_done3
    movq 80(%rsp), %r9      /* vec_count */
    salq $2, %r9
    movq 72(%rsp), %r10     /* F_ptr */
    movq 64(%rsp), %r11     /* G_base */
    movq %r8, %r8
scalar_inner_loop3:
    vmovsd (%r10, %r9, 8), %xmm2
    vmovsd (%r11, %r9, 8), %xmm1
    vmulsd %xmm0, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%r11, %r9, 8)
    incq %r9
    decq %r8
    jnz scalar_inner_loop3
inner_done3:

    /* Update F_ptr += nl8 */
    movq 72(%rsp), %r10
    addq 40(%rsp), %r10     /* nl8 */
    movq %r10, 72(%rsp)

    incq %rcx
    cmpq %rsi, %rcx         /* nj */
    jl k_loop3

    incq %rax
    cmpq %rdi, %rax         /* ni */
    jl i_loop3

    /* ================================================================
     * Epilogue: restore stack and registers
     * ================================================================ */
    addq $96, %rsp          /* deallocate locals */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size mm3, .-mm3
