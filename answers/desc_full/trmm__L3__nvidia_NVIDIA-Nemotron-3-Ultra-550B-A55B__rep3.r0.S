.globl trmm
.type trmm, @function
trmm:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Move arguments to callee-saved registers */
    movq    %rdi, %r12        /* m */
    movq    %rsi, %r13        /* n */
    movq    %rdx, %r14        /* A */
    movq    %rcx, %r15        /* B */

    /* Precompute constants */
    movq    %r12, %rax
    shlq    $3, %rax
    movq    %rax, %r8         /* r8 = lda8 = m*8 */

    movq    %r13, %rax
    shlq    $3, %rax
    movq    %rax, %r9         /* r9 = ldb8 = n*8 */

    movq    %r13, %r10
    andq    $-4, %r10         /* r10 = n_vec = n & ~3 (multiple of 4) */

    /* Broadcast alpha to all lanes of ymm0 */
    vbroadcastsd %xmm0, %ymm0

    /* Outer loop over k = 0 .. m-1 */
    xorq    %rbx, %rbx        /* k = 0 */
.Lk_loop:
    cmpq    %r12, %rbx
    jge     .Lk_done

    /* Pointers to current row of A and B */
    leaq    (%r14,%rbx,%r8), %rsi     /* A_k = A + k*lda8 */
    leaq    (%r15,%rbx,%r9), %rdi     /* B_k = B + k*ldb8 */

    /* Vectorized loop over columns (4 at a time) */
    xorq    %rbp, %rbp        /* j = 0 */
.Lj_loop_vec:
    cmpq    %r10, %rbp
    jge     .Lj_vec_done

    /* Load B[k][j:j+3] and scale by alpha */
    vmovupd (%rdi,%rbp,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1

    /* Inner loop over i = 0 .. k-1 */
    leaq    (%r15,%rbp,8), %rdx     /* base pointer for B[i][j] */
    xorq    %r11, %r11              /* i = 0 */
.Li_loop_vec:
    cmpq    %rbx, %r11
    jge     .Li_done_vec

    vmovsd  (%rsi,%r11,8), %xmm2    /* A[k][i] */
    vbroadcastsd %xmm2, %ymm2
    vmovupd (%rdx), %ymm3           /* B[i][j:j+3] */
    vfmadd231pd %ymm2, %ymm1, %ymm3 /* B[i][j] += A[k][i] * temp */
    vmovupd %ymm3, (%rdx)

    addq    %r9, %rdx               /* advance to next row of B */
    incq    %r11
    jmp     .Li_loop_vec
.Li_done_vec:

    /* Store updated B[k][j:j+3] */
    vmovupd %ymm1, (%rdi,%rbp,8)

    addq    $4, %rbp
    jmp     .Lj_loop_vec
.Lj_vec_done:

    /* Scalar cleanup for remaining columns (n % 4) */
    movq    %r10, %rbp        /* j = n_vec */
.Lj_loop_scalar:
    cmpq    %r13, %rbp
    jge     .Lj_scalar_done

    vmovsd  (%rdi,%rbp,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1

    leaq    (%r15,%rbp,8), %rdx
    xorq    %r11, %r11
.Li_loop_scalar:
    cmpq    %rbx, %r11
    jge     .Li_done_scalar

    vmovsd  (%rsi,%r11,8), %xmm2
    vmovsd  (%rdx), %xmm3
    vfmadd231sd %xmm2, %xmm1, %xmm3
    vmovsd  %xmm3, (%rdx)

    addq    %r9, %rdx
    incq    %r11
    jmp     .Li_loop_scalar
.Li_done_scalar:

    vmovsd  %xmm1, (%rdi,%rbp,8)

    incq    %rbp
    jmp     .Lj_loop_scalar
.Lj_scalar_done:

    incq    %rbx
    jmp     .Lk_loop
.Lk_done:

    /* Epilogue */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
.size trmm, .-trmm
