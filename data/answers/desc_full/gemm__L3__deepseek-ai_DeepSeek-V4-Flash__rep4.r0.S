/* gemm.S - GEMM implementation in x86-64 assembly with AVX2 */

    .text
    .globl gemm
    .type gemm, @function

gemm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save arguments in non-volatile registers */
    movq    %rdi, %r12          /* ni */
    movq    %rsi, %r13          /* nj */
    movq    %rdx, %r14          /* nk */
    movsd   %xmm0, %xmm8        /* alpha */
    movsd   %xmm1, %xmm9        /* beta */

    /* C in rdi, A in rsi, B in rdx */
    movq    %rdi, %r15          /* C */
    movq    %rsi, %rbx          /* A */
    movq    %rdx, %rcx          /* B */

    /* Precompute strides in bytes */
    /* A stride = nk * 8 */
    imulq   $8, %r14, %rax
    movq    %rax, -8(%rbp)
    /* B stride = nj * 8 */
    imulq   $8, %r13, %rax
    movq    %rax, -16(%rbp)
    /* C stride = nj * 8 */
    movq    %rax, -24(%rbp)

    /* Broadcast alpha and beta to ymm */
    vbroadcastsd %xmm8, %ymm10   /* alpha_vec */
    vbroadcastsd %xmm9, %ymm11   /* beta_vec */

    /* Loop over i */
    xorq    %r8, %r8             /* i = 0 */
.Li_loop:
    cmpq    %r12, %r8
    jge     .Ldone

    /* Compute A_row = A + i * nk */
    movq    %rbx, %rdi           /* A_row = A */
    imulq   $8, %r14, %rax
    imulq   %r8, %rax
    addq    %rax, %rdi

    /* Compute C_row = C + i * nj */
    movq    %r15, %r9            /* C_row = C */
    imulq   $8, %r13, %rax
    imulq   %r8, %rax
    addq    %rax, %r9

    /* Loop over j */
    xorq    %r10, %r10           /* j = 0 */
.Lj_loop:
    cmpq    %r13, %r10
    jge     .Li_next

    /* Compute C_idx = j*8 for this row */
    movq    %r10, %rax
    shlq    $3, %rax             /* j*8 */
    addq    %rax, %r9

    /* Initialize acc = 0 */
    vxorpd  %ymm12, %ymm12, %ymm12   /* acc[0..3] = 0 */
    vxorpd  %ymm13, %ymm13, %ymm13

    /* Compute B_col = B + j */
    movq    %rcx, %r11
    shlq    $3, %r10             /* j*8 bytes */
    addq    %r10, %r11           /* B + j */

    /* Loop over k, but we only vectorize for remaining elements */
    xorq    %rdx, %rdx           /* k = 0 */
    movq    %r14, %rsi
    andq    $-4, %rsi            /* k_vec_end = nk & ~3 */

.Lk_vec:
    cmpq    %rsi, %rdx
    jge     .Lk_scalar

    /* Load 4 A values: A_row[k..k+3] */
    vmovupd (%rdi,%rdx,8), %ymm0
    /* Load 4 B values from column: B + k*nj (since row-major) */
    /* B_col index = (k)*nj + j */
    /* We'll compute B_col_ptr incrementally */
    movq    %r11, %rax
    imulq   %rdx, %r13           /* k * nj */
    shlq    $3, %r13
    addq    %r13, %rax           /* B + (k*nj + j) */
    vmovupd (%rax), %ymm1

    /* FMA: acc += A * B */
    vfmadd231pd %ymm0, %ymm1, %ymm12

    addq    $4, %rdx
    jmp     .Lk_vec

.Lk_scalar:
    /* Handle remaining k elements */
    cmpq    %r14, %rdx
    jge     .Lacc_ready

    /* For each remaining k, scalar update */
.Lk_one:
    /* Load A[k] */
    movsd   (%rdi,%rdx,8), %xmm0
    /* Load B at (k*nj + j) */
    movq    %r11, %rax
    imulq   %rdx, %r13
    shlq    $3, %r13
    addq    %r13, %rax
    movsd   (%rax), %xmm1

    /* acc[0] += A[k]*B[k] */
    mulsd   %xmm1, %xmm0
    vaddsd  %xmm0, %xmm12, %xmm12

    incq    %rdx
    cmpq    %r14, %rdx
    jl      .Lk_one

.Lacc_ready:
    /* Sum the 4 lanes of ymm12 to get scalar acc */
    vextractf128 $1, %ymm12, %xmm1
    vaddpd  %xmm1, %xmm12, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, -40(%rbp)    /* keep acc in stack */
    movsd   -40(%rbp), %xmm0

    /* Load C[i*nj + j] */
    movsd   (%r9), %xmm1
    /* beta * C */
    vfmadd231sd %xmm11, %xmm1, %xmm0
    /* alpha * acc (acc in xmm0) */
    mulsd   %xmm10, %xmm0     /* alpha * acc */
    /* Store result */
    movsd   %xmm0, (%r9)

    /* Reset r9 to row start for next j */
    movq    %r15, %r9
    imulq   $8, %r13, %rax
    imulq   %r8, %rax
    addq    %rax, %r9

    /* Increment j (restore r10) */
    movq    %r10, %r10
    shrq    $3, %r10           /* restore j = j (original) + 1 */
    addq    $1, %r10

    /* Move to next C element */
    addq    $8, %r9
    jmp     .Lj_loop

.Li_next:
    /* Increment i */
    incq    %r8
    jmp     .Li_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemm, .-gemm
