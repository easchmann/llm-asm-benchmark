/* heat3d implementation for x86-64, AT&T syntax, with SSE2 scalar operations */
.section .rodata
.align 8
const_0_125: .double 0.125
const_0_25:  .double 0.25

.text
.globl heat3d
.type heat3d, @function

heat3d:
    /* prologue */
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp               /* space for t counter */

    /* save arguments */
    movq %rdi, %r12             /* tsteps */
    movq %rsi, %r13             /* n */
    movq %rdx, %r14             /* A */
    movq %rcx, %r15             /* B */

    /* compute n-1 into rbp */
    movq %r13, %rbp
    decq %rbp                   /* rbp = n-1 */

    /* compute n^2 into rbx */
    movq %r13, %rax
    imulq %r13, %rax
    movq %rax, %rbx             /* rbx = n*n */

    /* load constants */
    movsd const_0_125(%rip), %xmm8
    movsd const_0_25(%rip), %xmm9

    /* t = 0 */
    movq $0, -8(%rbp)

t_loop:
    movq -8(%rbp), %rax
    cmpq %r12, %rax
    jge end_t_loop

    /* ==================== Phase 1: A -> B ==================== */
    movq $1, %r8                /* i = 1 */
i_loop1:
    cmpq %rbp, %r8
    jae end_i_loop1
    movq $1, %r9                /* j = 1 */
j_loop1:
    cmpq %rbp, %r9
    jae end_j_loop1

    /* compute base_A = A + ((i*n + j)*n)*8 */
    movq %r8, %rax
    imulq %r13, %rax            /* i*n */
    addq %r9, %rax              /* i*n + j */
    imulq %r13, %rax            /* (i*n + j)*n */
    leaq (%r14,%rax,8), %r10    /* base_A */
    leaq (%r15,%rax,8), %r11    /* base_B */

    /* set pointers for k = 1 */
    leaq 8(%r10), %rsi          /* A[i][j][1] */
    movq %rbx, %rdx
    shlq $3, %rdx               /* n^2 * 8 */
    movq %rsi, %rdi
    addq %rdx, %rdi             /* A[i+1][j][1] */
    movq %rsi, %rcx
    subq %rdx, %rcx             /* A[i-1][j][1] */

    movq %r13, %rdx
    shlq $3, %rdx               /* n * 8 */
    movq %rsi, %rax
    addq %rdx, %rax             /* A[i][j+1][1] */
    movq %rsi, %r10
    subq %rdx, %r10             /* A[i][j-1][1] */

    addq $8, %r11               /* B[i][j][1] (write) */

    movq %r13, %rdx
    subq $2, %rdx               /* k counter = n-2 */

k_loop1:
    testq %rdx, %rdx
    jz end_k_loop1

    /* load A values */
    movsd (%rsi), %xmm0         /* A[i][j][k] */
    movsd (%rdi), %xmm1         /* A[i+1][j][k] */
    movsd (%rcx), %xmm2         /* A[i-1][j][k] */
    movsd (%rax), %xmm3         /* A[i][j+1][k] */
    movsd (%r10), %xmm4         /* A[i][j-1][k] */
    movsd -8(%rsi), %xmm5       /* A[i][j][k-1] */
    movsd 8(%rsi), %xmm6        /* A[i][j][k+1] */

    /* compute B = 0.125*(sum of six) + 0.25*A_center */
    movsd %xmm1, %xmm7
    addsd %xmm2, %xmm7
    addsd %xmm3, %xmm7
    addsd %xmm4, %xmm7
    addsd %xmm5, %xmm7
    addsd %xmm6, %xmm7
    mulsd %xmm8, %xmm7
    movsd %xmm0, %xmm10
    mulsd %xmm9, %xmm10
    addsd %xmm10, %xmm7

    movsd %xmm7, (%r11)         /* store to B */

    /* advance pointers */
    addq $8, %rsi
    addq $8, %rdi
    addq $8, %rcx
    addq $8, %rax
    addq $8, %r10
    addq $8, %r11
    decq %rdx
    jmp k_loop1
end_k_loop1:
    incq %r9
    jmp j_loop1
end_j_loop1:
    incq %r8
    jmp i_loop1
end_i_loop1:

    /* ==================== Phase 2: B -> A ==================== */
    movq $1, %r8                /* i = 1 */
i_loop2:
    cmpq %rbp, %r8
    jae end_i_loop2
    movq $1, %r9                /* j = 1 */
j_loop2:
    cmpq %rbp, %r9
    jae end_j_loop2

    /* compute base_A and base_B */
    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    imulq %r13, %rax
    leaq (%r14,%rax,8), %r10    /* base_A */
    leaq (%r15,%rax,8), %r11    /* base_B */

    /* A[i][j][1] (write) */
    addq $8, %r10

    /* B[i][j][1] (read) */
    leaq 8(%r11), %rsi

    /* B neighbors */
    movq %rbx, %rdx
    shlq $3, %rdx               /* n^2 * 8 */
    movq %rsi, %rdi
    addq %rdx, %rdi             /* B[i+1][j][1] */
    movq %rsi, %rcx
    subq %rdx, %rcx             /* B[i-1][j][1] */

    movq %r13, %rdx
    shlq $3, %rdx               /* n * 8 */
    movq %rsi, %rax
    addq %rdx, %rax             /* B[i][j+1][1] */
    movq %rsi, %r11
    subq %rdx, %r11             /* B[i][j-1][1] */

    movq %r13, %rdx
    subq $2, %rdx               /* k counter = n-2 */

k_loop2:
    testq %rdx, %rdx
    jz end_k_loop2

    /* load B values */
    movsd (%rsi), %xmm0         /* B[i][j][k] */
    movsd (%rdi), %xmm1         /* B[i+1][j][k] */
    movsd (%rcx), %xmm2         /* B[i-1][j][k] */
    movsd (%rax), %xmm3         /* B[i][j+1][k] */
    movsd (%r11), %xmm4         /* B[i][j-1][k] */
    movsd -8(%rsi), %xmm5       /* B[i][j][k-1] */
    movsd 8(%rsi), %xmm6        /* B[i][j][k+1] */

    /* compute A = 0.125*(sum of six) + 0.25*B_center */
    movsd %xmm1, %xmm7
    addsd %xmm2, %xmm7
    addsd %xmm3, %xmm7
    addsd %xmm4, %xmm7
    addsd %xmm5, %xmm7
    addsd %xmm6, %xmm7
    mulsd %xmm8, %xmm7
    movsd %xmm0, %xmm10
    mulsd %xmm9, %xmm10
    addsd %xmm10, %xmm7

    movsd %xmm7, (%r10)         /* store to A */

    /* advance pointers */
    addq $8, %rsi
    addq $8, %rdi
    addq $8, %rcx
    addq $8, %rax
    addq $8, %r11
    addq $8, %r10
    decq %rdx
    jmp k_loop2
end_k_loop2:
    incq %r9
    jmp j_loop2
end_j_loop2:
    incq %r8
    jmp i_loop2
end_i_loop2:

    /* increment t */
    incq -8(%rbp)
    jmp t_loop

end_t_loop:
    /* epilogue */
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size heat3d, .-heat3d
