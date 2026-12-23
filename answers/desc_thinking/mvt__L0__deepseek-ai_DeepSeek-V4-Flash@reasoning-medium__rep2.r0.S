/* mvt.S */
.globl mvt
.type mvt, @function
mvt:
    /* Save callee-saved registers */
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Move arguments to callee-saved registers */
    movq %rdi, %rbp      /* n */
    movq %rsi, %r12      /* x1 */
    movq %rdx, %r13      /* x2 */
    movq %rcx, %r14      /* y1 */
    movq %r8,  %r15      /* y2 */
    movq %r9,  %rbx      /* A */

    /* Compute x1 = x1 + A * y1 */
    /* Outer loop over i (rows) */
    xorl %r10d, %r10d          /* i = 0 */
    movq %rbx, %r11            /* row_ptr = A */
.Lx1_outer:
    cmpq %r10, %rbp
    jle .Lx1_done              /* if i >= n, done */

    /* Prepare inner loop for this row */
    vxorpd %ymm0, %ymm0, %ymm0 /* vector accumulator = 0 */
    vxorpd %xmm4, %xmm4, %xmm4 /* scalar accumulator = 0 */
    movq %r14, %rcx            /* pj = y1 */
    movq %r11, %rdi            /* ptmp = row_ptr */
    leaq (%r14, %rbp, 8), %rsi /* y1_end = y1 + n*8 */

    /* Inner loop over j, processing 4 doubles at a time */
.Lx1_j_main:
    leaq 32(%rcx), %rax
    cmpq %rsi, %rax
    jg .Lx1_j_remainder
    vmovupd (%rdi), %ymm1      /* A[i][j..j+3] */
    vmovupd (%rcx), %ymm2      /* y1[j..j+3] */
    vmulpd %ymm2, %ymm1, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0
    addq $32, %rdi
    addq $32, %rcx
    jmp .Lx1_j_main

    /* Handle remaining elements (j) */
.Lx1_j_remainder:
    cmpq %rsi, %rcx
    jge .Lx1_j_done
    vmovsd (%rdi), %xmm1
    vmovsd (%rcx), %xmm2
    vmulsd %xmm2, %xmm1, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    addq $8, %rdi
    addq $8, %rcx
    jmp .Lx1_j_remainder

.Lx1_j_done:
    /* Horizontal sum of vector accumulator */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd %xmm4, %xmm0, %xmm0  /* add scalar remainder */

    /* x1[i] += sum */
    vmovsd (%r12, %r10, 8), %xmm1
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r12, %r10, 8)

    /* next i */
    incq %r10
    /* row_ptr += n*8 */
    movq %rbp, %rax
    shlq $3, %rax
    addq %rax, %r11
    jmp .Lx1_outer
.Lx1_done:

    /* Compute x2 = x2 + A^T * y2 */
    /* Outer loop over j (rows of A) */
    xorl %r10d, %r10d          /* j = 0 */
    movq %rbx, %r11            /* row_ptr = A (row j) */
.Lx2_outer:
    cmpq %r10, %rbp
    jle .Lx2_done              /* if j >= n, done */

    /* Broadcast y2[j] */
    vbroadcastsd (%r15, %r10, 8), %ymm0

    /* Inner loop over i, processing 4 doubles at a time */
    xorl %edi, %edi            /* i = 0 */
.Lx2_inner:
    leaq 4(%rdi), %rax
    cmpq %rbp, %rax
    jg .Lx2_remainder
    vmovupd (%r13, %rdi, 8), %ymm2   /* x2[i..i+3] */
    vmovupd (%r11, %rdi, 8), %ymm3   /* A[j*n + i..i+3] */
    vmulpd %ymm0, %ymm3, %ymm3       /* product with y2[j] */
    vaddpd %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r13, %rdi, 8)
    addq $4, %rdi
    jmp .Lx2_inner

    /* Handle remaining elements (i) */
.Lx2_remainder:
    cmpq %rdi, %rbp
    jle .Lx2_inner_done
    vmovsd (%r13, %rdi, 8), %xmm1
    vmovsd (%r11, %rdi, 8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%r13, %rdi, 8)
    incq %rdi
    jmp .Lx2_remainder
.Lx2_inner_done:

    /* next j */
    incq %r10
    /* row_ptr += n*8 */
    movq %rbp, %rax
    shlq $3, %rax
    addq %rax, %r11
    jmp .Lx2_outer
.Lx2_done:

    /* Restore callee-saved registers */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size mvt, .-mvt
