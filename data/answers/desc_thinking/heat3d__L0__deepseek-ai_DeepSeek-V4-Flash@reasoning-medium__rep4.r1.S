.section .rodata
.align 8
const_0_125: .double 0.125
const_0_25:  .double 0.25

.text
.globl heat3d
.type heat3d, @function

heat3d:
    /*-------------------- prologue --------------------*/
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $16, %rsp

    /*-------------------- save arguments --------------------*/
    movq %rdi, %r12          /* tsteps */
    movq %rsi, %r13          /* n */
    movq %rdx, %r14          /* A */
    movq %rcx, %r15          /* B */

    /* rbx = n-1 */
    leaq -1(%r13), %rbx

    /* store n^2 at -56(%rbp) */
    movq %r13, %rax
    imulq %r13, %rax
    movq %rax, -56(%rbp)

    /* load constants */
    movsd const_0_125(%rip), %xmm8
    movsd const_0_25(%rip),  %xmm9

    /* t = 0, stored at -48(%rbp) */
    movq $0, -48(%rbp)

t_loop:
    movq -48(%rbp), %rax
    cmpq %r12, %rax
    jge  .end_t_loop

    /*==================== Phase 1: A -> B ====================*/
    movq $1, %r8                    /* i = 1 */
.Li1:
    cmpq %rbx, %r8
    jae  .end_i1

    movq $1, %r9                    /* j = 1 */
.Lj1:
    cmpq %rbx, %r9
    jae  .end_j1

    /* compute base offset = ((i*n + j)*n)*8 */
    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    imulq %r13, %rax
    shlq $3, %rax

    /* A_base = A + offset, B_base = B + offset */
    leaq (%r14,%rax), %r10          /* r10 = A_base */
    leaq (%r15,%rax), %r11          /* r11 = B_base */

    /* center read pointer = A_base + 8 (k=1) */
    addq $8, %r10
    /* out pointer = B_base + 8 (k=1) */
    addq $8, %r11

    /* load strides */
    movq -56(%rbp), %rcx            /* rcx = n^2 */
    shlq $3, %rcx                   /* rcx = n^2 * 8 */
    movq %r13, %rdx
    shlq $3, %rdx                   /* rdx = n * 8 */

    /* neighbours of A[i][j][k] */
    movq %r10, %rsi
    addq %rcx, %rsi                 /* rsi = A[i+1][j][k] */
    movq %r10, %rdi
    subq %rcx, %rdi                 /* rdi = A[i-1][j][k] */
    movq %r10, %rax
    addq %rdx, %rax                 /* rax = A[i][j+1][k] */
    movq %r10, %rcx
    subq %rdx, %rcx                 /* rcx = A[i][j-1][k] */

    /* k counter = n-2 */
    movq %r13, %rdx
    subq $2, %rdx

.k_loop1:
    testq %rdx, %rdx
    jle   .end_k1

    /* load A values */
    movsd (%r10), %xmm0             /* A[i][j][k] */
    movsd (%rsi), %xmm1             /* A[i+1][j][k] */
    movsd (%rdi), %xmm2             /* A[i-1][j][k] */
    movsd (%rax), %xmm3             /* A[i][j+1][k] */
    movsd (%rcx), %xmm4             /* A[i][j-1][k] */
    movsd -8(%r10), %xmm5           /* A[i][j][k-1] */
    movsd 8(%r10),  %xmm6           /* A[i][j][k+1] */

    /* sum of six neighbours */
    movsd %xmm1, %xmm7
    addsd %xmm2, %xmm7
    addsd %xmm3, %xmm7
    addsd %xmm4, %xmm7
    addsd %xmm5, %xmm7
    addsd %xmm6, %xmm7

    /* B = 0.125*sum + 0.25*A[i][j][k] */
    mulsd %xmm8, %xmm7
    movsd %xmm0, %xmm10
    mulsd %xmm9, %xmm10
    addsd %xmm10, %xmm7

    movsd %xmm7, (%r11)             /* store to B */

    /* advance pointers */
    addq $8, %r10
    addq $8, %rsi
    addq $8, %rdi
    addq $8, %rax
    addq $8, %rcx
    addq $8, %r11
    decq %rdx
    jmp  .k_loop1
.end_k1:

    incq %r9
    jmp  .Lj1
.end_j1:
    incq %r8
    jmp  .Li1
.end_i1:

    /*==================== Phase 2: B -> A ====================*/
    movq $1, %r8                    /* i = 1 */
.Li2:
    cmpq %rbx, %r8
    jae  .end_i2

    movq $1, %r9                    /* j = 1 */
.Lj2:
    cmpq %rbx, %r9
    jae  .end_j2

    /* compute base offset = ((i*n + j)*n)*8 */
    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    imulq %r13, %rax
    shlq $3, %rax

    /* A_base = A + offset (write), B_base = B + offset (read) */
    leaq (%r14,%rax), %r10          /* r10 = A_base */
    leaq (%r15,%rax), %r11          /* r11 = B_base */

    /* out pointer = A_base + 8 (k=1) */
    addq $8, %r10
    /* center read pointer = B_base + 8 (k=1) */
    addq $8, %r11

    /* load strides */
    movq -56(%rbp), %rcx            /* rcx = n^2 * 8 */
    shlq $3, %rcx
    movq %r13, %rdx
    shlq $3, %rdx                   /* rdx = n * 8 */

    /* neighbours of B[i][j][k] */
    movq %r11, %rsi
    addq %rcx, %rsi                 /* rsi = B[i+1][j][k] */
    movq %r11, %rdi
    subq %rcx, %rdi                 /* rdi = B[i-1][j][k] */
    movq %r11, %rax
    addq %rdx, %rax                 /* rax = B[i][j+1][k] */
    movq %r11, %rcx
    subq %rdx, %rcx                 /* rcx = B[i][j-1][k] */

    /* k counter = n-2 */
    movq %r13, %rdx
    subq $2, %rdx

.k_loop2:
    testq %rdx, %rdx
    jle   .end_k2

    /* load B values */
    movsd (%r11), %xmm0             /* B[i][j][k] */
    movsd (%rsi), %xmm1             /* B[i+1][j][k] */
    movsd (%rdi), %xmm2             /* B[i-1][j][k] */
    movsd (%rax), %xmm3             /* B[i][j+1][k] */
    movsd (%rcx), %xmm4             /* B[i][j-1][k] */
    movsd -8(%r11), %xmm5           /* B[i][j][k-1] */
    movsd 8(%r11),  %xmm6           /* B[i][j][k+1] */

    /* sum of six neighbours */
    movsd %xmm1, %xmm7
    addsd %xmm2, %xmm7
    addsd %xmm3, %xmm7
    addsd %xmm4, %xmm7
    addsd %xmm5, %xmm7
    addsd %xmm6, %xmm7

    /* A = 0.125*sum + 0.25*B[i][j][k] */
    mulsd %xmm8, %xmm7
    movsd %xmm0, %xmm10
    mulsd %xmm9, %xmm10
    addsd %xmm10, %xmm7

    movsd %xmm7, (%r10)             /* store to A */

    /* advance pointers */
    addq $8, %r11
    addq $8, %rsi
    addq $8, %rdi
    addq $8, %rax
    addq $8, %rcx
    addq $8, %r10
    decq %rdx
    jmp  .k_loop2
.end_k2:

    incq %r9
    jmp  .Lj2
.end_j2:
    incq %r8
    jmp  .Li2
.end_i2:

    /*-------------------- increment t --------------------*/
    incq -48(%rbp)
    jmp  t_loop

.end_t_loop:

    /*-------------------- epilogue --------------------*/
    addq $16, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size heat3d, .-heat3d
