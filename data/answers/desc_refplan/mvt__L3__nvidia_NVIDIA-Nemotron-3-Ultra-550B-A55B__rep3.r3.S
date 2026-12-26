/* mvt.S - Matrix-Vector Transpose multiplication with AVX2 */
.text
.global mvt
.type   mvt, @function
.align  16

mvt:
    /* Arguments: %rdi=n, %rsi=x1, %rdx=x2, %rcx=y_1, %r8=y_2, %r9=A */
    /* Caller-saved registers used: %rax, %rcx, %rdx, %rsi, %rdi, %r8, %r9, %r10, %r11 */
    /* %r10 = row index i, %r11 = column index j, %rax = n & -4 */

    movq    %rdi, %rax            /* %rax = n */
    andq    $-4, %rax             /* %rax = n_vec = n & ~3 */
    xorq    %r10, %r10            /* i = 0 */

.Louter:
    cmpq    %rdi, %r10
    jge     .Lend                 /* if i >= n, exit */

    vxorpd  %ymm2, %ymm2, %ymm2   /* clear vector dot-product accumulator */
    vxorpd  %xmm0, %xmm0, %xmm0   /* clear scalar sum for this row */

    /* load y_2[i] into %xmm7, then broadcast to %ymm3 */
    vmovsd  (%r8,%r10,8), %xmm7   /* %xmm7 = y_2[i] (preserved for scalar loop) */
    vbroadcastsd %xmm7, %ymm3     /* %ymm3 = [y_2[i], y_2[i], y_2[i], y_2[i]] */

    xorq    %r11, %r11            /* j = 0 */

.Lvec_loop:
    cmpq    %rax, %r11
    jge     .Lscalar_loop         /* if j >= n_vec, go to scalar tail */

    /* Load 4 elements of A[i][j..j+3] */
    vmovupd (%r9,%r11,8), %ymm4   /* %ymm4 = A row elements */
    /* Load 4 elements of y_1[j..j+3] */
    vmovupd (%rcx,%r11,8), %ymm5  /* %ymm5 = y_1 elements */

    /* %ymm2 += A * y_1 */
    vmulpd  %ymm4, %ymm5, %ymm5   /* %ymm5 = A * y_1 */
    vaddpd  %ymm5, %ymm2, %ymm2   /* %ymm2 += %ymm5 */

    /* x2[j..j+3] += A * y_2[i] */
    vmovupd (%rdx,%r11,8), %ymm5  /* load x2 */
    vmulpd  %ymm3, %ymm4, %ymm4   /* %ymm4 = A * y_2[i] (overwrites A, ok) */
    vaddpd  %ymm4, %ymm5, %ymm5   /* %ymm5 += %ymm4 */
    vmovupd %ymm5, (%rdx,%r11,8)  /* store x2 */

    addq    $4, %r11
    jmp     .Lvec_loop

.Lscalar_loop:
    cmpq    %rdi, %r11
    jge     .Lreduce              /* if j >= n, reduce vector accumulator */

    /* Scalar dot product for x1 */
    vmovsd  (%r9,%r11,8), %xmm5   /* A_ij */
    vmovsd  (%rcx,%r11,8), %xmm6  /* y_1_j */
    vmulsd  %xmm5, %xmm6, %xmm5   /* %xmm5 = A_ij * y_1_j */
    vaddsd  %xmm5, %xmm0, %xmm0   /* %xmm0 += %xmm5 */

    /* Scalar update for x2: x2[j] += A[i][j] * y_2[i] */
    vmovsd  (%rdx,%r11,8), %xmm5  /* x2_j */
    vmovsd  (%r9,%r11,8), %xmm6   /* A_ij */
    vmulsd  %xmm7, %xmm6, %xmm6   /* %xmm6 = A_ij * y_2_i (using preserved %xmm7) */
    vaddsd  %xmm6, %xmm5, %xmm5   /* %xmm5 += %xmm6 */
    vmovsd  %xmm5, (%rdx,%r11,8)  /* store x2 */

    incq    %r11
    jmp     .Lscalar_loop

.Lreduce:
    /* Horizontal sum of %ymm2 (4 doubles) into %xmm0 */
    vextractf128 $1, %ymm2, %xmm1
    vaddpd  %xmm1, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    /* x1[i] += sum */
    vmovsd  (%rsi,%r10,8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi,%r10,8)

    /* Advance to next row: A += n * sizeof(double) */
    leaq    (%r9,%rdi,8), %r9

    incq    %r10
    jmp     .Louter

.Lend:
    vzeroupper
    ret

.size mvt, .-mvt
