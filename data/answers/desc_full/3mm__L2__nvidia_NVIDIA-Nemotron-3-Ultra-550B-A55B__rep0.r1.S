.globl mm3
.type mm3, @function
mm3:
    /* Save callee-saved registers */
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Load stack arguments (7th to 13th) */
    /* At this point, %rsp points to saved %r15.
       Return address at 48(%rsp).
       7th arg (A) at 56(%rsp), 8th (B) at 64(%rsp), 9th (F) at 72(%rsp),
       10th (C) at 80(%rsp), 11th (D) at 88(%rsp), 12th (G) at 96(%rsp). */
    movq 56(%rsp), %rbx     /* A */
    movq 64(%rsp), %rbp     /* B */
    movq 72(%rsp), %r12     /* F */
    movq 80(%rsp), %r13     /* C */
    movq 88(%rsp), %r14     /* D */
    movq 96(%rsp), %r15     /* G */

    /* Save %r8 (nm) and %rcx (nl) to use as temporaries */
    pushq %r8
    pushq %rcx

    /* Allocate space for local variables (80 bytes = 10 qwords) */
    subq $80, %rsp

    /* Stack layout (relative to %rsp after subq):
       0:   nj8 (nj*8)
       8:   nk8 (nk*8)
       16:  nl8 (nl*8)
       24:  nm8 (nm*8)
       32:  base1 (A_base / C_base / E_base)
       40:  base2 (E_base / F_base / G_base)
       48:  ptr   (B_ptr / D_ptr / F_ptr)
       56:  vec_count
       64:  remainder
       72:  unused
       80:  saved nl (from push %rcx)
       88:  saved nm (from push %r8)
       96:  saved %r15
       104: saved %r14
       112: saved %r13
       120: saved %r12
       128: saved %rbp
       136: saved %rbx
       144: return address */

    /* Compute strides */
    movq %rsi, %rax
    salq $3, %rax
    movq %rax, (%rsp)          /* nj8 */

    movq %rdx, %rax
    salq $3, %rax
    movq %rax, 8(%rsp)         /* nk8 */

    movq 80(%rsp), %rax        /* nl */
    salq $3, %rax
    movq %rax, 16(%rsp)        /* nl8 */

    movq 88(%rsp), %rax        /* nm */
    salq $3, %rax
    movq %rax, 24(%rsp)        /* nm8 */

    /* ================================================================
     * First multiplication: E = A * B   (ni x nj) = (ni x nk) * (nk x nj)
     *   ni = %rdi, nj = %rsi, nk = %rdx
     *   A = %rbx, B = %rbp, E = %r9
     * ================================================================ */
    /* vec_count = nj/4, remainder = nj%4 */
    movq %rsi, %rax
    shrq $2, %rax
    movq %rax, 56(%rsp)        /* vec_count */
    movq %rsi, %rax
    andq $3, %rax
    movq %rax, 64(%rsp)        /* remainder */

    xorq %rax, %rax            /* i = 0 */
i_loop1:
    /* E_base = %r9 + i * nj8 */
    movq (%rsp), %r10          /* nj8 */
    imulq %rax, %r10
    addq %r9, %r10
    movq %r10, 40(%rsp)        /* save E_base */

    /* A_base = %rbx + i * nk8 */
    movq 8(%rsp), %r10         /* nk8 */
    imulq %rax, %r10
    addq %rbx, %r10
    movq %r10, 32(%rsp)        /* save A_base */

    /* B_ptr = %rbp */
    movq %rbp, 48(%rsp)        /* save B_ptr */

    /* Zero E row (vector part) */
    vxorpd %ymm0, %ymm0, %ymm0
    movq 56(%rsp), %r10        /* vec_count */
    testq %r10, %r10
    jz zero_vec_done1
    xorq %r8, %r8              /* byte offset = 0 */
    movq 40(%rsp), %r11        /* E_base */
zero_vec_loop1:
    vmovupd %ymm0, (%r11, %r8)
    addq $32, %r8
    decq %r10
    jnz zero_vec_loop1
zero_vec_done1:

    /* Scalar zero remainder */
    movq 64(%rsp), %r10        /* remainder */
    testq %r10, %r10
    jz zero_done1
    movq 56(%rsp), %r10        /* vec_count */
    salq $2, %r10              /* first non-zeroed element index */
    movq 40(%rsp), %r11        /* E_base */
    vxorpd %xmm0, %xmm0, %xmm0
scalar_zero_loop1:
    vmovsd %xmm0, (%r11, %r10, 8)
    incq %r10
    decq 64(%rsp)
    jnz scalar_zero_loop1
zero_done1:

    /* k loop */
    xorq %rcx, %rcx            /* k = 0 */
k_loop1:
    /* Load a = A_base[k] and broadcast */
    movq 32(%rsp), %r10        /* A_base */
    vmovsd (%r10, %rcx, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    /* Load B_ptr and E_base */
    movq 48(%rsp), %r11        /* B_ptr */
    movq 40(%rsp), %r10        /* E_base */

    /* Inner vector loop over j */
    movq 56(%rsp), %r8         /* vec_count */
    testq %r8, %r8
    jz inner_vec_done1
    xorq %r9, %r9              /* byte offset = 0 */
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
    movq 64(%rsp), %r8         /* remainder */
    testq %r8, %r8
    jz inner_done1
    movq 56(%rsp), %r8         /* vec_count */
    salq $2, %r8               /* first scalar element index */
    movq 48(%rsp), %r10        /* B_ptr */
    movq 40(%rsp), %r11        /* E_base */
scalar_inner_loop1:
    vmovsd (%r10, %r8, 8), %xmm2         /* b */
    vmovsd (%r11, %r8, 8), %xmm1         /* accum */
    vmulsd %xmm0, %xmm2, %xmm2           /* b * a */
    vaddsd %xmm2, %xmm1, %xmm1           /* accum + b*a */
    vmovsd %xmm1, (%r11, %r8, 8)         /* store */
    incq %r8
    decq 64(%rsp)
    jnz scalar_inner_loop1
inner_done1:

    /* Update B_ptr += nj8 */
    movq 48(%rsp), %r10
    addq (%rsp), %r10          /* nj8 */
    movq %r10, 48(%rsp)

    incq %rcx
    cmpq %rdx, %rcx            /* nk */
    jl k_loop1

    incq %rax
    cmpq %rdi, %rax            /* ni */
    jl i_loop1

    /* ================================================================
     * Second multiplication: F = C * D   (nj x nl) = (nj x nm) * (nm x nl)
     *   nj = %rsi, nl = saved at 80(%rsp), nm = saved at 88(%rsp)
     *   C = %r13, D = %r14, F = %r12
     * ================================================================ */
    /* vec_count = nl/4, remainder = nl%4 */
    movq 80(%rsp), %rax        /* nl */
    shrq $2, %rax
    movq %rax, 56(%rsp)
    movq 80(%rsp), %rax
    andq $3, %rax
    movq %rax, 64(%rsp)

    xorq %rax, %rax            /* i = 0 */
i_loop2:
    /* F_base = %r12 + i * nl8 */
    movq 16(%rsp), %r10        /* nl8 */
    imulq %rax, %r10
    addq %r12, %r10
    movq %r10, 40(%rsp)        /* save F_base */

    /* C_base = %r13 + i * nm8 */
    movq 24(%rsp), %r10        /* nm8 */
    imulq %rax, %r10
    addq %r13, %r10
    movq %r10, 32(%rsp)        /* save C_base */

    /* D_ptr = %r14 */
    movq %r14, 48(%rsp)        /* save D_ptr */

    /* Zero F row (vector part) */
    vxorpd %ymm0, %ymm0, %ymm0
    movq 56(%rsp), %r10        /* vec_count */
    testq %r10, %r10
    jz zero_vec_done2
    xorq %r8, %r8
    movq 40(%rsp), %r11        /* F_base */
zero_vec_loop2:
    vmovupd %ymm0, (%r11, %r8)
    addq $32, %r8
    decq %r10
    jnz zero_vec_loop2
zero_vec_done2:

    /* Scalar zero remainder */
    movq 64(%rsp), %r10        /* remainder */
    testq %r10, %r10
    jz zero_done2
    movq 56(%rsp), %r10        /* vec_count */
    salq $2, %r10
    movq 40(%rsp), %r11        /* F_base */
    vxorpd %xmm0, %xmm0, %xmm0
scalar_zero_loop2:
    vmovsd %xmm0, (%r11, %r10, 8)
    incq %r10
    decq 64(%rsp)
    jnz scalar_zero_loop2
zero_done2:

    /* k loop */
    xorq %rcx, %rcx            /* k = 0 */
k_loop2:
    /* Load c = C_base[k] and broadcast */
    movq 32(%rsp), %r10        /* C_base */
    vmovsd (%r10, %rcx, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    /* Load D_ptr and F_base */
    movq 48(%rsp), %r11        /* D_ptr */
    movq 40(%rsp), %r10        /* F_base */

    /* Inner vector loop */
    movq 56(%rsp), %r8         /* vec_count */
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
    movq 64(%rsp), %r8         /* remainder */
    testq %r8, %r8
    jz inner_done2
    movq 56(%rsp), %r8         /* vec_count */
    salq $2, %r8
    movq 48(%rsp), %r10        /* D_ptr */
    movq 40(%rsp), %r11        /* F_base */
scalar_inner_loop2:
    vmovsd (%r10, %r8, 8), %xmm2
    vmovsd (%r11, %r8, 8), %xmm1
    vmulsd %xmm0, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%r11, %r8, 8)
    incq %r8
    decq 64(%rsp)
    jnz scalar_inner_loop2
inner_done2:

    /* Update D_ptr += nl8 */
    movq 48(%rsp), %r10
    addq 16(%rsp), %r10        /* nl8 */
    movq %r10, 48(%rsp)

    incq %rcx
    cmpq 88(%rsp), %rcx        /* nm */
    jl k_loop2

    incq %rax
    cmpq %rsi, %rax            /* nj */
    jl i_loop2

    /* ================================================================
     * Third multiplication: G = E * F   (ni x nl) = (ni x nj) * (nj x nl)
     *   ni = %rdi, nl = saved at 80(%rsp), nj = %rsi
     *   E = %r9, F = %r12, G = %r15
     * ================================================================ */
    /* vec_count and remainder for nl (same as second mult, recompute for safety) */
    movq 80(%rsp), %rax
    shrq $2, %rax
    movq %rax, 56(%rsp)
    movq 80(%rsp), %rax
    andq $3, %rax
    movq %rax, 64(%rsp)

    xorq %rax, %rax            /* i = 0 */
i_loop3:
    /* G_base = %r15 + i * nl8 */
    movq 16(%rsp), %r10        /* nl8 */
    imulq %rax, %r10
    addq %r15, %r10
    movq %r10, 40(%rsp)        /* save G_base */

    /* E_base = %r9 + i * nj8 */
    movq (%rsp), %r10          /* nj8 */
    imulq %rax, %r10
    addq %r9, %r10
    movq %r10, 32(%rsp)        /* save E_base */

    /* F_ptr = %r12 */
    movq %r12, 48(%rsp)        /* save F_ptr */

    /* Zero G row (vector part) */
    vxorpd %ymm0, %ymm0, %ymm0
    movq 56(%rsp), %r10        /* vec_count */
    testq %r10, %r10
    jz zero_vec_done3
    xorq %r8, %r8
    movq 40(%rsp), %r11        /* G_base */
zero_vec_loop3:
    vmovupd %ymm0, (%r11, %r8)
    addq $32, %r8
    decq %r10
    jnz zero_vec_loop3
zero_vec_done3:

    /* Scalar zero remainder */
    movq 64(%rsp), %r10        /* remainder */
    testq %r10, %r10
    jz zero_done3
    movq 56(%rsp), %r10        /* vec_count */
    salq $2, %r10
    movq 40(%rsp), %r11        /* G_base */
    vxorpd %xmm0, %xmm0, %xmm0
scalar_zero_loop3:
    vmovsd %xmm0, (%r11, %r10, 8)
    incq %r10
    decq 64(%rsp)
    jnz scalar_zero_loop3
zero_done3:

    /* k loop */
    xorq %rcx, %rcx            /* k = 0 */
k_loop3:
    /* Load e = E_base[k] and broadcast */
    movq 32(%rsp), %r10        /* E_base */
    vmovsd (%r10, %rcx, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    /* Load F_ptr and G_base */
    movq 48(%rsp), %r11        /* F_ptr */
    movq 40(%rsp), %r10        /* G_base */

    /* Inner vector loop */
    movq 56(%rsp), %r8         /* vec_count */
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
    movq 64(%rsp), %r8         /* remainder */
    testq %r8, %r8
    jz inner_done3
    movq 56(%rsp), %r8         /* vec_count */
    salq $2, %r8
    movq 48(%rsp), %r10        /* F_ptr */
    movq 40(%rsp), %r11        /* G_base */
scalar_inner_loop3:
    vmovsd (%r10, %r8, 8), %xmm2
    vmovsd (%r11, %r8, 8), %xmm1
    vmulsd %xmm0, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%r11, %r8, 8)
    incq %r8
    decq 64(%rsp)
    jnz scalar_inner_loop3
inner_done3:

    /* Update F_ptr += nl8 */
    movq 48(%rsp), %r10
    addq 16(%rsp), %r10        /* nl8 */
    movq %r10, 48(%rsp)

    incq %rcx
    cmpq %rsi, %rcx            /* nj */
    jl k_loop3

    incq %rax
    cmpq %rdi, %rax            /* ni */
    jl i_loop3

    /* ================================================================
     * Epilogue: restore stack and registers
     * ================================================================ */
    addq $80, %rsp             /* deallocate locals */
    popq %rcx                  /* restore nl */
    popq %r8                   /* restore nm */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size mm3, .-mm3
