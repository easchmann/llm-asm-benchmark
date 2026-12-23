.globl mvt

mvt:
    /* Save callee-saved registers */
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Arguments: rdi=n, rsi=x1, rdx=x2, rcx=y_1, r8=y_2, r9=A */
    movq %rdi, %r12          /* r12 = n */
    movq %rsi, %r13          /* r13 = x1 */
    movq %rdx, %r14          /* r14 = x2 */
    movq %rcx, %r15          /* r15 = y_1 */
    /* r8 = y_2, r9 = A */

    /* Compute n & -4 for vector loop bound */
    movq %r12, %rax
    andq $-4, %rax           /* rax = number of vector iterations * 4 */

    /* If n < 4, go to scalar only */
    cmpq $4, %r12
    jl .Lscalar_only

    /* Main loop over rows */
    xorl %r10d, %r10d        /* i = 0 */
    movq %r9, %rbx           /* current row pointer = A */

.Lrow_loop:
    cmpq %r12, %r10
    jge .Ldone

    /* Clear ymm2 for dot product accumulation */
    vxorpd %ymm2, %ymm2, %ymm2

    /* Broadcast y_2[i] into ymm3 */
    movq %r8, %rcx
    vbroadcastsd (%rcx, %r10, 8), %ymm3

    /* Vector loop: j = 0 to rax-1, step 4 */
    xorl %r11d, %r11d        /* j = 0 */
    testq %rax, %rax
    jle .Ldot_reduce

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

    addq $4, %r11
    cmpq %rax, %r11
    jl .Lvec_loop

.Ldot_reduce:
    /* Reduce ymm2 to scalar sum */
    vextractf128 $1, %ymm2, %xmm5
    vaddpd %xmm2, %xmm5, %xmm5
    vpermilpd $0x1, %xmm5, %xmm6
    vaddpd %xmm5, %xmm6, %xmm5
    vmovsd %xmm5, %xmm1, %xmm1   /* xmm1 = sum */

    /* Scalar tail: j from rax to n-1 */
    movq %rax, %r11             /* j = rax */
.Lscalar_loop:
    cmpq %r12, %r11
    jge .Lrow_done

    /* A[i][j] */
    movsd (%rbx, %r11, 8), %xmm4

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
    jmp .Lscalar_loop

.Lrow_done:
    /* x1[i] += sum */
    movsd (%r13, %r10, 8), %xmm5
    addsd %xmm1, %xmm5
    movsd %xmm5, (%r13, %r10, 8)

    /* Advance row pointer by n*8 */
    leaq (%rbx, %r12, 8), %rbx

    /* i++ */
    incq %r10
    jmp .Lrow_loop

/* Scalar only for n < 4 */
.Lscalar_only:
    xorl %r10d, %r10d        /* i = 0 */
    movq %r9, %rbx           /* row pointer = A */

.Ls_row_loop:
    cmpq %r12, %r10
    jge .Ldone

    xorpd %xmm1, %xmm1       /* sum = 0 */

    xorl %r11d, %r11d        /* j = 0 */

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

    leaq (%rbx, %r12, 8), %rbx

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
