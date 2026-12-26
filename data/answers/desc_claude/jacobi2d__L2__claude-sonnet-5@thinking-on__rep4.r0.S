/* jacobi2d.S
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * SysV AMD64 ABI:
 *   rdi = tsteps
 *   rsi = n
 *   rdx = A
 *   rcx = B
 *
 * Register usage inside the function body:
 *   rbx = tsteps countdown
 *   r12 = n
 *   r13 = A base pointer
 *   r14 = B base pointer
 *   r15 = n-2 (last interior row/column index)
 *   r9  = n*8 (bytes per row)
 *   r8  = i   (outer/row loop index)
 *   r10 = j   (inner/column loop index)
 *   xmm15 = constant 0.2
 *
 * Within the inner loops, several registers hold moving pointers into
 * the rows that are incremented by 8 bytes per column step.
 */

.section .rodata
.align 8
.LC_02:
    .double 0.2

.section .text
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    movq %rdi, %rbx          /* tsteps counter                */
    movq %rsi, %r12          /* n                              */
    movq %rdx, %r13          /* A base                         */
    movq %rcx, %r14          /* B base                         */

    leaq -2(%r12), %r15      /* r15 = n-2 (last interior idx)  */

    movq %r12, %r9
    shlq $3, %r9             /* r9 = n*8 (bytes per row)       */

    movsd .LC_02(%rip), %xmm15

.Lt_loop:
    testq %rbx, %rbx
    jle .Ldone

    /* ---------------- phase 1: B = f(A) ---------------- */
    movq $1, %r8
.Li1_loop:
    cmpq %r15, %r8
    jg .Li1_end

    movq %r8, %rax
    imulq %r9, %rax           /* rax = i*n*8 (row i byte offset) */

    leaq (%r13,%rax), %r11    /* rowA_i                         */
    movq %r11, %rdi
    subq %r9, %rdi             /* rowA_im1                      */
    leaq (%r11,%r9), %rsi       /* rowA_ip1                      */

    leaq (%r14,%rax), %rdx     /* rowB_i (output)                */

    addq $8, %r11
    addq $8, %rdi
    addq $8, %rsi
    addq $8, %rdx

    movq $1, %r10
.Lj1_loop:
    cmpq %r15, %r10
    jg .Lj1_end

    movsd (%r11), %xmm0
    movsd -8(%r11), %xmm1
    addsd %xmm1, %xmm0
    movsd 8(%r11), %xmm1
    addsd %xmm1, %xmm0
    movsd (%rsi), %xmm1
    addsd %xmm1, %xmm0
    movsd (%rdi), %xmm1
    addsd %xmm1, %xmm0
    mulsd %xmm15, %xmm0
    movsd %xmm0, (%rdx)

    addq $8, %r11
    addq $8, %rdi
    addq $8, %rsi
    addq $8, %rdx
    incq %r10
    jmp .Lj1_loop
.Lj1_end:

    incq %r8
    jmp .Li1_loop
.Li1_end:

    /* ---------------- phase 2: A = f(B) ---------------- */
    movq $1, %r8
.Li2_loop:
    cmpq %r15, %r8
    jg .Li2_end

    movq %r8, %rax
    imulq %r9, %rax

    leaq (%r14,%rax), %rdx     /* rowB_i                          */
    movq %rdx, %rcx
    subq %r9, %rcx              /* rowB_im1                       */
    leaq (%rdx,%r9), %rbp        /* rowB_ip1                       */

    leaq (%r13,%rax), %r11      /* rowA_i (output)                 */

    addq $8, %rdx
    addq $8, %rcx
    addq $8, %rbp
    addq $8, %r11

    movq $1, %r10
.Lj2_loop:
    cmpq %r15, %r10
    jg .Lj2_end

    movsd (%rdx), %xmm0
    movsd -8(%rdx), %xmm1
    addsd %xmm1, %xmm0
    movsd 8(%rdx), %xmm1
    addsd %xmm1, %xmm0
    movsd (%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd (%rcx), %xmm1
    addsd %xmm1, %xmm0
    mulsd %xmm15, %xmm0
    movsd %xmm0, (%r11)

    addq $8, %rdx
    addq $8, %rcx
    addq $8, %rbp
    addq $8, %r11
    incq %r10
    jmp .Lj2_loop
.Lj2_end:

    incq %r8
    jmp .Li2_loop
.Li2_end:

    decq %rbx
    jmp .Lt_loop

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
.size jacobi2d, .-jacobi2d
