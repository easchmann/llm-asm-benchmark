.section .rodata
.align 32
const_0_2:
    .double 0.2

.section .text
.global jacobi2d
.type jacobi2d, @function
jacobi2d:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Move arguments to callee-saved registers */
    movq    %rdi, %r12          /* tsteps */
    movq    %rsi, %r13          /* n */
    movq    %rdx, %r14          /* A */
    movq    %rcx, %r15          /* B */

    /* Broadcast 0.2 to YMM0 */
    vbroadcastsd const_0_2(%rip), %ymm0

    /* row_stride = n * 8 */
    leaq    (,%r13,8), %rbp     /* n*8 */

    /* vec_bytes_per_row = ((n-2)/4) * 32 */
    movq    %r13, %rax
    subq    $2, %rax
    xorq    %rdx, %rdx
    movq    $4, %rcx
    divq    %rcx                    /* rax = (n-2)/4 */
    shlq    $5, %rax                /* *32 */
    movq    %rax, %rbx              /* RBX = vec_bytes_per_row */

    /* Outer loop over tsteps */
.outer_loop:
    testq   %r12, %r12
    je      .done

    /* Set up row bases for first interior row (i=1) */
    leaq    (%r14,%rbp), %r8        /* rowA_base = A + row_stride */
    leaq    (%r15,%rbp), %r11       /* rowB_base = B + row_stride */
    movq    $1, %rsi                /* i = 1 */

.row_loop:
    /* last_interior = rowA_base + (n-2)*8 */
    leaq    (%r8,%rbp), %rax
    subq    $16, %rax               /* rowA_base + n*8 - 16 = rowA_base + (n-2)*8 */
    movq    %rax, %r9               /* R9 = last_interior */

    /* Vector loop end = rowA_base + 8 + vec_bytes_per_row */
    leaq    8(%r8,%rbx), %rax       /* RAX = vector loop end pointer */

    /* center_ptr starts at rowA_base + 8 */
    leaq    8(%r8), %rcx

.vector_loop:
    cmpq    %rax, %rcx
    jge     .end_vector

    /* Load center, left, right, up, down */
    vmovupd (%rcx), %ymm1           /* center */
    vmovupd -8(%rcx), %ymm2         /* left */
    vmovupd 8(%rcx), %ymm3          /* right */

    /* down = center_ptr + row_stride */
    leaq    (%rcx,%rbp), %rdx
    vmovupd (%rdx), %ymm4           /* down */

    /* up = center_ptr - row_stride */
    leaq    (%rcx,%rbp), %rdx       /* rdx = center_ptr + row_stride */
    subq    %rbp, %rdx              /* rdx = center_ptr */
    subq    %rbp, %rdx              /* rdx = center_ptr - row_stride */
    vmovupd (%rdx), %ymm5           /* up */

    /* Sum: ymm1 = center + left + right + up + down */
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm1, %ymm1

    /* Multiply by 0.2 */
    vmulpd  %ymm0, %ymm1, %ymm1

    /* Store to destination: rowB_base + (center_ptr - rowA_base) */
    leaq    (%rcx,%r11), %rdx
    subq    %r8, %rdx
    vmovupd %ymm1, (%rdx)

    /* Next vector */
    addq    $32, %rcx
    jmp     .vector_loop

.end_vector:
    /* Scalar loop for remainder (0..3 elements) */
    cmpq    %r9, %rcx
    jg      .end_scalar

.scalar_loop:
    /* Load five scalars */
    vmovsd  (%rcx), %xmm1           /* center */
    vmovsd  -8(%rcx), %xmm2         /* left */
    vmovsd  8(%rcx), %xmm3          /* right */

    /* up = center_ptr - row_stride */
    leaq    (%rcx,%rbp), %rdx
    subq    %rbp, %rdx
    subq    %rbp, %rdx              /* rdx = center_ptr - row_stride */
    vmovsd  (%rdx), %xmm4           /* up */

    /* down = center_ptr + row_stride */
    leaq    (%rcx,%rbp), %rdx
    vmovsd  (%rdx), %xmm5           /* down */

    /* Sum */
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm4, %xmm1, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm1

    /* Multiply by 0.2 (low 64 bits of ymm0) */
    vmulsd  %xmm0, %xmm1, %xmm1

    /* Store */
    leaq    (%rcx,%r11), %rdx
    subq    %r8, %rdx
    vmovsd  %xmm1, (%rdx)

    addq    $8, %rcx
    cmpq    %r9, %rcx
    jle     .scalar_loop

.end_scalar:
    /* Advance to next row */
    addq    %rbp, %r8               /* rowA_base += row_stride */
    addq    %rbp, %r11              /* rowB_base += row_stride */
    incq    %rsi                    /* i++ */
    movq    %r13, %rax
    subq    $2, %rax                /* n-2 */
    cmpq    %rax, %rsi
    jle     .row_loop

    /* Swap A and B pointers for next step */
    movq    %r14, %rax
    movq    %r15, %r14
    movq    %rax, %r15

    decq    %r12
    jmp     .outer_loop

.done:
    /* Epilogue: restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size jacobi2d, .-jacobi2d
