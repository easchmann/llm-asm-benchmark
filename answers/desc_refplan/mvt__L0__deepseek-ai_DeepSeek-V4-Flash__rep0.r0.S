/* mvt.S */
.globl mvt

mvt:
    /* Save callee-saved registers */
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* n in rdi, x1 in rsi, x2 in rdx, y_1 in rcx, y_2 in r8, A in r9 */
    /* We'll need to preserve n, x1, x2 since we use rdi/rsi/rdx for other things */

    movq %rdi, %r12          /* r12 = n */
    movq %rsi, %r13          /* r13 = x1 */
    movq %rdx, %r14          /* r14 = x2 */
    movq %rcx, %r15          /* r15 = y_1 */
    /* r8 = y_2, r9 = A */

    /* Compute n & -4 for vector loop bound */
    movq %r12, %rax
    andq $-4, %rax           /* rax = n & ~3 */

    /* If n < 4, skip vector loop entirely */
    cmpq $4, %r12
    jl .Lscalar_only

    /* Main loop over rows: for i = 0 .. n-1 */
    xorl %r10d, %r10d        /* r10 = i = 0 */
    movq %r9, %rbx           /* rbx = current row pointer (A + i*n) */

.Lrow_loop:
    cmpq %r12, %r10
    jge .Ldone

    /* Clear ymm2 for the dot product */
    vxorpd %ymm2, %ymm2, %ymm2

    /* Broadcast y_2[i] into ymm3 */
    movq %r8, %rax
    leaq (%rax, %r10, 8), %rax   /* address of y_2[i] */
    vbroadcastsd (%rax), %ymm3

    /* Vector loop: for j = 0; j < rax; j += 4 */
    xorl %r11d, %r11d        /* r11 = j = 0 */
    cmpq %rax, %r11
    jge .Ldot_reduce

.Lvec_loop:
    /* Load A[i][j..j+3] */
    vmovupd (%rbx, %r11, 8), %ymm4

    /* ymm2 += A * y_1[j..j+3] */
    vmovupd (%r15, %r11, 8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2

    /* x2[j..j+3] += A * y_2[i] */
    vmulpd %ymm4, %ymm3, %ymm5
    vmovupd (%r14, %r11, 8), %ymm6
    vaddpd %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%r14, %r11, 8)

    /* j += 4 */
    addq $4, %r11
    cmpq %rax, %r11
    jl .Lvec_loop

.Ldot_reduce:
    /* Reduce ymm2 (4 doubles) to scalar sum */
    vextractf128 $1, %ymm2, %xmm5
    vaddpd %xmm2, %xmm5, %xmm5   /* xmm5 = low+high */
    vpermilpd $0x1, %xmm5, %xmm6
    vaddpd %xmm5, %xmm6, %xmm5   /* xmm5[0] = sum */
    vmovsd %xmm5, %xmm5, %xmm1   /* xmm1 = sum */

    /* Scalar part: for j = rax; j < n; j++ */
    movq %rax, %r11             /* r11 = j = rax */
.Lscalar_loop:
    cmpq %r12, %r11
    jge .Lrow_done

    /* A[i][j] */
    movq (%rbx, %r11, 8), %xmm4

    /* sum += A * y_1[j] */
    movsd (%r15, %r11, 8), %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm1

    /* x2[j] += A * y_2[i] */
    mulsd %xmm4, %xmm3          /* but y_2[i] is broadcast in ymm3, need scalar */
    /* We'll use the scalar version from memory instead */
    movsd (%r8, %r10, 8), %xmm6
    mulsd %xmm4, %xmm6
    addsd (%r14, %r11, 8), %xmm6
    movsd %xmm6, (%r14, %r11, 8)

    /* restore ymm3 broadcast for next iteration */
    movq %r8, %rax
    leaq (%rax, %r10, 8), %rax
    vbroadcastsd (%rax), %ymm3

    incq %r11
    jmp .Lscalar_loop

.Lrow_done:
    /* x1[i] += sum */
    movsd (%r13, %r10, 8), %xmm5
    addsd %xmm1, %xmm5
    movsd %xmm5, (%r13, %r10, 8)

    /* Advance row pointer by n */
    imulq $8, %r12, %rax
    addq %rax, %rbx

    /* i++ */
    incq %r10
    jmp .Lrow_loop

/* Case n < 4: only scalar loops */
.Lscalar_only:
    xorl %r10d, %r10d        /* i = 0 */
    movq %r9, %rbx           /* row pointer */
.Ls_row_loop:
    cmpq %r12, %r10
    jge .Ldone

    xorpd %xmm1, %xmm1       /* sum = 0 */

    /* column j = 0 .. n-1 */
    xorl %r11d, %r11d
.Ls_col_loop:
    cmpq %r12, %r11
    jge .Ls_row_done

    movsd (%rbx, %r11, 8), %xmm4   /* A[i][j] */

    /* sum += A * y_1[j] */
    movsd (%r15, %r11, 8), %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm1

    /* x2[j] += A * y_2[i] */
    movsd (%r8, %r10, 8), %xmm6
    mulsd %xmm4, %xmm6
    addsd (%r14, %r11, 8), %xmm6
    movsd %xmm6, (%r14, %r11, 8)

    incq %r11
    jmp .Ls_col_loop

.Ls_row_done:
    /* x1[i] += sum */
    movsd (%r13, %r10, 8), %xmm5
    addsd %xmm1, %xmm5
    movsd %xmm5, (%r13, %r10, 8)

    imulq $8, %r12, %rax
    addq %rax, %rbx

    incq %r10
    jmp .Ls_row_loop

.Ldone:
    vzeroupper
    /* Restore callee-saved registers */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
