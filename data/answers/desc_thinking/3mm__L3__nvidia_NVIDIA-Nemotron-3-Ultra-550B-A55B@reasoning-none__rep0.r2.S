.section .text
.global mm3
.type mm3, @function
mm3:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Save arguments */
    movq %rdi, %r15    /* ni */
    movq %rsi, %r14    /* nj */
    movq %rdx, %r13    /* nk */
    movq %rcx, %r12    /* nl */
    movq %r8, %r11     /* nm */
    /* r9 = E */
    movq 16(%rbp), %r10 /* F */
    movq 24(%rbp), %r9  /* G */
    /* A = [rbp+32], B = [rbp+40], C = [rbp+48], D = [rbp+56] */
    movq 32(%rbp), %rax /* A */
    movq 40(%rbp), %rbx /* B */
    movq 48(%rbp), %rcx /* C */
    movq 56(%rbp), %rdx /* D */

    /* R15=ni, R14=nj, R13=nk, R12=nl, R11=nm */
    /* R9=G, R10=F, [rbp+16]=E */
    /* RAX=A, RBX=B, RCX=C, RDX=D */

    /* 1) Compute E = A * B  (ni x nk * nk x nj -> ni x nj) */
    movq %r15, %rdi       /* ni */
    movq %r14, %rsi       /* nj */
    movq %r13, %rdx       /* nk */
    movq 16(%rbp), %rcx   /* E */
    movq %rax, %r8        /* A */
    movq %rbx, %r9        /* B */
    call matmul_ni_nj_nk  /* matmul(ni, nj, nk, E, A, B) */

    /* 2) Compute F = C * D  (nj x nm * nm x nl -> nj x nl) */
    movq %r14, %rdi       /* nj */
    movq %r12, %rsi       /* nl */
    movq %r11, %rdx       /* nm */
    movq %r10, %rcx       /* F */
    movq %rcx, %r8        /* C */
    movq %rdx, %r9        /* D */
    call matmul_ni_nj_nk  /* matmul(nj, nl, nm, F, C, D) */

    /* 3) Compute G = E * F  (ni x nj * nj x nl -> ni x nl) */
    movq %r15, %rdi       /* ni */
    movq %r12, %rsi       /* nl */
    movq %r14, %rdx       /* nj */
    movq %r9, %rcx        /* G */
    movq 16(%rbp), %r8    /* E */
    movq %r10, %r9        /* F */
    call matmul_ni_nj_nk  /* matmul(ni, nl, nj, G, E, F) */

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

/* Helper function: matmul(ni, nj, nk, dst, src1, src2)
 * Computes dst = src1 * src2
 * src1: ni x nk (row-major)
 * src2: nk x nj (row-major)
 * dst:  ni x nj (row-major)
 * Arguments in registers:
 *   RDI = ni, RSI = nj, RDX = nk
 *   RCX = dst, R8 = src1, R9 = src2
 * Uses AVX2 (YMM registers, 4 doubles per vector)
 * Clobbers: RAX, RBX, R10, R11, R12, R13, R14, R15, YMM0-YMM15
 */
.type matmul_ni_nj_nk, @function
matmul_ni_nj_nk:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r15    /* ni */
    movq %rsi, %r14    /* nj */
    movq %rdx, %r13    /* nk */
    movq %rcx, %r12    /* dst */
    movq %r8, %r11     /* src1 (A) */
    movq %r9, %r10     /* src2 (B) */

    testq %r15, %r15
    jz .matmul_done
    testq %r14, %r14
    jz .matmul_done
    testq %r13, %r13
    jz .matmul_zero_dst

.outer_i_loop:
    /* Process 2 rows of dst at a time */
    movq %r15, %rax
    andq $1, %rax
    testq %rax, %rax
    jz .two_rows

    /* Single row */
    movq %r14, %rdi
    movq %r13, %rsi
    movq %r12, %rdx
    movq %r11, %rcx
    movq %r10, %r8
    call matmul_row
    jmp .matmul_done

.two_rows:
    /* Two rows */
    subq $2, %r15
    movq %r14, %rdi
    movq %r13, %rsi
    movq %r12, %rdx
    movq %r11, %rcx
    movq %r10, %r8
    call matmul_two_rows
    addq $16, %r12       /* dst += 2 * nj * 8 */
    addq $16, %r11       /* src1 += 2 * nk * 8 */
    testq %r15, %r15
    jnz .outer_i_loop
    jmp .matmul_done

.matmul_zero_dst:
    /* Zero dst matrix */
    movq %r14, %rax
    imulq %r15, %rax     /* ni * nj */
    salq $3, %rax        /* bytes */
    movq %r12, %rdi
    xorl %esi, %esi
    call memset
    jmp .matmul_done

.matmul_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

/* matmul_row(nj, nk, dst_row, src1_row, src2)
 * Computes one row of dst = src1_row * src2
 * RDI = nj, RSI = nk, RDX = dst_row, RCX = src1_row, R8 = src2
 */
.type matmul_row, @function
matmul_row:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r14    /* nj */
    movq %rsi, %r13    /* nk */
    movq %rdx, %r12    /* dst_row */
    movq %rcx, %r11    /* src1_row */
    movq %r8, %r10     /* src2 */

    /* Initialize dst_row to zero */
    movq %r14, %rax
    salq $3, %rax
    movq %r12, %rdi
    xorl %esi, %esi
    call memset

    /* Vectorized loop over k */
    movq %r13, %rcx
    shrq $2, %rcx       /* nk / 4 */
    testq %rcx, %rcx
    jz .row_scalar_k

    /* Broadcast src1 elements and multiply-add */
    movq %r11, %rax     /* src1_row */
    movq %r10, %rbx     /* src2 */
    movq %r12, %rdi     /* dst_row */
    movq %r14, %rsi     /* nj */

.row_vec_k_loop:
    /* Load 4 elements from src1_row */
    vmovupd (%rax), %ymm0
    vmovupd 32(%rax), %ymm1
    vmovupd 64(%rax), %ymm2
    vmovupd 96(%rax), %ymm3

    /* Process nj in chunks of 4 */
    movq %rsi, %r8
    shrq $2, %r8        /* nj / 4 */
    testq %r8, %r8
    jz .row_vec_k_remainder

    xorq %r9, %r9       /* j index */
.row_vec_j_loop:
    /* Load 4 elements from src2 for each of 4 k's */
    vmovupd (%rbx,%r9,8), %ymm4
    vmovupd 32(%rbx,%r9,8), %ymm5
    vmovupd 64(%rbx,%r9,8), %ymm6
    vmovupd 96(%rbx,%r9,8), %ymm7

    /* Broadcast src1 elements */
    vbroadcastsd (%rax), %ymm8
    vbroadcastsd 8(%rax), %ymm9
    vbroadcastsd 16(%rax), %ymm10
    vbroadcastsd 24(%rax), %ymm11

    /* Multiply-add: dst += src1_k * src2_k */
    vfmadd231pd %ymm4, %ymm8, (%rdi,%r9,8)
    vfmadd231pd %ymm5, %ymm9, (%rdi,%r9,8)
    vfmadd231pd %ymm6, %ymm10, (%rdi,%r9,8)
    vfmadd231pd %ymm7, %ymm11, (%rdi,%r9,8)

    addq $4, %r9
    decq %r8
    jnz .row_vec_j_loop

.row_vec_k_remainder:
    /* Handle nj % 4 */
    movq %rsi, %r8
    andq $3, %r8
    testq %r8, %r8
    jz .row_next_k

    xorq %r9, %r9
.row_scalar_j_loop:
    vmovupd (%rbx,%r9,8), %ymm4
    vmovupd 32(%rbx,%r9,8), %ymm5
    vmovupd 64(%rbx,%r9,8), %ymm6
    vmovupd 96(%rbx,%r9,8), %ymm7

    vbroadcastsd (%rax), %ymm8
    vbroadcastsd 8(%rax), %ymm9
    vbroadcastsd 16(%rax), %ymm10
    vbroadcastsd 24(%rax), %ymm11

    /* Scalar fallback for remainder */
    vmovsd (%rdi,%r9,8), %xmm12
    vfmadd213sd %xmm8, %xmm4, %xmm12
    vmovsd %xmm12, (%rdi,%r9,8)

    vmovsd 8(%rdi,%r9,8), %xmm12
    vfmadd213sd %xmm9, %xmm5, %xmm12
    vmovsd %xmm12, 8(%rdi,%r9,8)

    vmovsd 16(%rdi,%r9,8), %xmm12
    vfmadd213sd %xmm10, %xmm6, %xmm12
    vmovsd %xmm12, 16(%rdi,%r9,8)

    vmovsd 24(%rdi,%r9,8), %xmm12
    vfmadd213sd %xmm11, %xmm7, %xmm12
    vmovsd %xmm12, 24(%rdi,%r9,8)

    addq $4, %r9
    decq %r8
    jnz .row_scalar_j_loop

.row_next_k:
    addq $32, %rax
    addq $128, %rbx     /* 4 rows * 32 bytes */
    decq %rcx
    jnz .row_vec_k_loop

.row_scalar_k:
    /* Handle nk % 4 */
    movq %r13, %rcx
    andq $3, %rcx
    testq %rcx, %rcx
    jz .matmul_row_done

    movq %r11, %rax
    movq %r10, %rbx
    movq %r12, %rdi
    movq %r14, %rsi
.row_scalar_k_loop:
    /* Load single element from src1_row */
    vmovsd (%rax), %xmm0
    /* Process nj */
    movq %rsi, %r8
    xorq %r9, %r9
.row_scalar_k_j_loop:
    vmovsd (%rbx,%r9,8), %xmm1
    vfmadd213sd %xmm0, %xmm1, (%rdi,%r9,8)
    incq %r9
    decq %r8
    jnz .row_scalar_k_j_loop
    addq $8, %rax
    addq $32, %rbx      /* next row of src2 */
    decq %rcx
    jnz .row_scalar_k_loop

.matmul_row_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

/* matmul_two_rows(nj, nk, dst_rows, src1_rows, src2)
 * Computes two rows of dst = src1_rows * src2
 * RDI = nj, RSI = nk, RDX = dst_rows (2 rows), RCX = src1_rows (2 rows), R8 = src2
 */
.type matmul_two_rows, @function
matmul_two_rows:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r14    /* nj */
    movq %rsi, %r13    /* nk */
    movq %rdx, %r12    /* dst_rows */
    movq %rcx, %r11    /* src1_rows */
    movq %r8, %r10     /* src2 */

    /* Initialize dst_rows to zero (2 * nj elements) */
    movq %r14, %rax
    salq $4, %rax       /* 2 * nj * 8 */
    movq %r12, %rdi
    xorl %esi, %esi
    call memset

    /* Vectorized loop over k */
    movq %r13, %rcx
    shrq $2, %rcx       /* nk / 4 */
    testq %rcx, %rcx
    jz .two_rows_scalar_k

    movq %r11, %rax     /* src1_rows */
    movq %r10, %rbx     /* src2 */
    movq %r12, %rdi     /* dst_rows */
    movq %r14, %rsi     /* nj */

.two_rows_vec_k_loop:
    /* Load 4 elements from each of the 2 src1 rows */
    vmovupd (%rax), %ymm0       /* row0, k0..k3 */
    vmovupd 32(%rax), %ymm1     /* row1, k0..k3 */
    vmovupd 64(%rax), %ymm2     /* row0, k4..k7 */
    vmovupd 96(%rax), %ymm3     /* row1, k4..k7 */
    vmovupd 128(%rax), %ymm4    /* row0, k8..k11 */
    vmovupd 160(%rax), %ymm5    /* row1, k8..k11 */
    vmovupd 192(%rax), %ymm6    /* row0, k12..k15 */
    vmovupd 224(%rax), %ymm7    /* row1, k12..k15 */

    /* Process nj in chunks of 4 */
    movq %rsi, %r8
    shrq $2, %r8        /* nj / 4 */
    testq %r8, %r8
    jz .two_rows_vec_k_remainder

    xorq %r9, %r9       /* j index */
.two_rows_vec_j_loop:
    /* Load 4 elements from src2 for 4 consecutive k's */
    vmovupd (%rbx,%r9,8), %ymm8
    vmovupd 32(%rbx,%r9,8), %ymm9
    vmovupd 64(%rbx,%r9,8), %ymm10
    vmovupd 96(%rbx,%r9,8), %ymm11

    /* Broadcast src1 elements for row 0 */
    vbroadcastsd (%rax), %ymm12
    vbroadcastsd 8(%rax), %ymm13
    vbroadcastsd 16(%rax), %ymm14
    vbroadcastsd 24(%rax), %ymm15

    /* Multiply-add for row 0 */
    vfmadd231pd %ymm8, %ymm12, (%rdi,%r9,8)
    vfmadd231pd %ymm9, %ymm13, (%rdi,%r9,8)
    vfmadd231pd %ymm10, %ymm14, (%rdi,%r9,8)
    vfmadd231pd %ymm11, %ymm15, (%rdi,%r9,8)

    /* Broadcast src1 elements for row 1 */
    vbroadcastsd 32(%rax), %ymm12
    vbroadcastsd 40(%rax), %ymm13
    vbroadcastsd 48(%rax), %ymm14
    vbroadcastsd 56(%rax), %ymm15

    /* Multiply-add for row 1 (dst + 8*nj) */
    vfmadd231pd %ymm8, %ymm12, 8*8(%rdi,%r9,8)
    vfmadd231pd %ymm9, %ymm13, 8*8(%rdi,%r9,8)
    vfmadd231pd %ymm10, %ymm14, 8*8(%rdi,%r9,8)
    vfmadd231pd %ymm11, %ymm15, 8*8(%rdi,%r9,8)

    addq $4, %r9
    decq %r8
    jnz .two_rows_vec_j_loop

.two_rows_vec_k_remainder:
    /* Handle nj % 4 */
    movq %rsi, %r8
    andq $3, %r8
    testq %r8, %r8
    jz .two_rows_next_k

    xorq %r9, %r9
.two_rows_scalar_j_loop:
    /* Similar scalar fallback for remainder */
    vmovupd (%rbx,%r9,8), %ymm8
    vmovupd 32(%rbx,%r9,8), %ymm9
    vmovupd 64(%rbx,%r9,8), %ymm10
    vmovupd 96(%rbx,%r9,8), %ymm11

    vbroadcastsd (%rax), %ymm12
    vbroadcastsd 8(%rax), %ymm13
    vbroadcastsd 16(%rax), %ymm14
    vbroadcastsd 24(%rax), %ymm15

    vfmadd231pd %ymm8, %ymm12, (%rdi,%r9,8)
    vfmadd231pd %ymm9, %ymm13, (%rdi,%r9,8)
    vfmadd231pd %ymm10, %ymm14, (%rdi,%r9,8)
    vfmadd231pd %ymm11, %ymm15, (%rdi,%r9,8)

    vbroadcastsd 32(%rax), %ymm12
    vbroadcastsd 40(%rax), %ymm13
    vbroadcastsd 48(%rax), %ymm14
    vbroadcastsd 56(%rax), %ymm15

    vfmadd231pd %ymm8, %ymm12, 8*8(%rdi,%r9,8)
    vfmadd231pd %ymm9, %ymm13, 8*8(%rdi,%r9,8)
    vfmadd231pd %ymm10, %ymm14, 8*8(%rdi,%r9,8)
    vfmadd231pd %ymm11, %ymm15, 8*8(%rdi,%r9,8)

    incq %r9
    decq %r8
    jnz .two_rows_scalar_j_loop

.two_rows_next_k:
    addq $64, %rax      /* 2 rows * 4 elements * 8 bytes */
    addq $128, %rbx     /* 4 elements * 8 bytes * 4 rows (since nj step is 4) */
    decq %rcx
    jnz .two_rows_vec_k_loop

.two_rows_scalar_k:
    /* Handle nk % 4 */
    movq %r13, %rcx
    andq $3, %rcx
    testq %rcx, %rcx
    jz .matmul_two_rows_done

    movq %r11, %rax
    movq %r10, %rbx
    movq %r12, %rdi
    movq %r14, %rsi
.two_rows_scalar_k_loop:
    /* Load single element from each of 2 src1 rows */
    vmovsd (%rax), %xmm0
    vmovsd 8(%rax), %xmm1
    /* Process nj */
    movq %rsi, %r8
    xorq %r9, %r9
.two_rows_scalar_k_j_loop:
    vmovsd (%rbx,%r9,8), %xmm2
    vfmadd213sd %xmm0, %xmm2, (%rdi,%r9,8)
    vfmadd213sd %xmm1, %xmm2, 8*8(%rdi,%r9,8)
    incq %r9
    decq %r8
    jnz .two_rows_scalar_k_j_loop
    addq $16, %rax      /* 2 rows * 8 bytes */
    addq $32, %rbx      /* next row of src2 */
    decq %rcx
    jnz .two_rows_scalar_k_loop

.matmul_two_rows_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size mm3, .-mm3
.size matmul_ni_nj_nk, .-matmul_ni_nj_nk
.size matmul_row, .-matmul_row
.size matmul_two_rows, .-matmul_two_rows

