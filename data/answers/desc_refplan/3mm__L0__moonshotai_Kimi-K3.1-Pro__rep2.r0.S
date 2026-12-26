    .text
    .globl mm3
    .type mm3, @function
mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /*
     * E = A * B
     * p = ni (rdi), r = nk (rdx), q = nj (rsi)
     */
    movq    %r9, %r13              /* row i of E */
    movq    56(%rsp), %r14         /* row i of A */
    movq    64(%rsp), %r12         /* B */
    movq    %rsi, %r10
    andq    $-4, %r10              /* nj & -4 */
    xorl    %ebx, %ebx             /* i = 0 */

.La_row:
    vxorpd  %ymm1, %ymm1, %ymm1
    xorl    %eax, %eax             /* j = 0 */

.La_zero_vector:
    cmpq    %r10, %rax
    jge     .La_zero_scalar
    vmovupd %ymm1, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .La_zero_vector

.La_zero_scalar:
    cmpq    %rsi, %rax
    jge     .La_init_k
    vmovsd  %xmm1, (%r13,%rax,8)
    incq    %rax
    jmp     .La_zero_scalar

.La_init_k:
    xorl    %ebp, %ebp             /* k = 0 */
    movq    %r12, %r15             /* row k of B */

.La_k_loop:
    cmpq    %rdx, %rbp
    jge     .La_next_row
    vbroadcastsd (%r14,%rbp,8), %ymm0
    xorl    %eax, %eax             /* j = 0 */

.La_j_vector:
    cmpq    %r10, %rax
    jge     .La_j_scalar
    vmovupd (%r15,%rax,8), %ymm1
    vmovupd (%r13,%rax,8), %ymm2
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .La_j_vector

.La_j_scalar:
    cmpq    %rsi, %rax
    jge     .La_next_k
    vmovsd  (%r15,%rax,8), %xmm1
    vmovsd  (%r13,%rax,8), %xmm2
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rax,8)
    incq    %rax
    jmp     .La_j_scalar

.La_next_k:
    incq    %rbp
    leaq    (%r15,%rsi,8), %r15
    jmp     .La_k_loop

.La_next_row:
    incq    %rbx
    leaq    (%r13,%rsi,8), %r13
    leaq    (%r14,%rdx,8), %r14
    cmpq    %rdi, %rbx
    jl      .La_row

    /*
     * F = C * D
     * p = nj (rsi), r = nm (r8), q = nl (rcx)
     */
    movq    72(%rsp), %r13         /* row i of F */
    movq    80(%rsp), %r14         /* row i of C */
    movq    88(%rsp), %r12         /* D */
    movq    %rcx, %r10
    andq    $-4, %r10              /* nl & -4 */
    xorl    %ebx, %ebx             /* i = 0 */

.Lb_row:
    vxorpd  %ymm1, %ymm1, %ymm1
    xorl    %eax, %eax             /* j = 0 */

.Lb_zero_vector:
    cmpq    %r10, %rax
    jge     .Lb_zero_scalar
    vmovupd %ymm1, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lb_zero_vector

.Lb_zero_scalar:
    cmpq    %rcx, %rax
    jge     .Lb_init_k
    vmovsd  %xmm1, (%r13,%rax,8)
    incq    %rax
    jmp     .Lb_zero_scalar

.Lb_init_k:
    xorl    %ebp, %ebp             /* k = 0 */
    movq    %r12, %r15             /* row k of D */

.Lb_k_loop:
    cmpq    %r8, %rbp
    jge     .Lb_next_row
    vbroadcastsd (%r14,%rbp,8), %ymm0
    xorl    %eax, %eax             /* j = 0 */

.Lb_j_vector:
    cmpq    %r10, %rax
    jge     .Lb_j_scalar
    vmovupd (%r15,%rax,8), %ymm1
    vmovupd (%r13,%rax,8), %ymm2
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lb_j_vector

.Lb_j_scalar:
    cmpq    %rcx, %rax
    jge     .Lb_next_k
    vmovsd  (%r15,%rax,8), %xmm1
    vmovsd  (%r13,%rax,8), %xmm2
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rax,8)
    incq    %rax
    jmp     .Lb_j_scalar

.Lb_next_k:
    incq    %rbp
    leaq    (%r15,%rcx,8), %r15
    jmp     .Lb_k_loop

.Lb_next_row:
    incq    %rbx
    leaq    (%r13,%rcx,8), %r13
    leaq    (%r14,%r8,8), %r14
    cmpq    %rsi, %rbx
    jl      .Lb_row

    /*
     * G = E * F
     * p = ni (rdi), r = nj (rsi), q = nl (rcx)
     */
    movq    96(%rsp), %r13         /* row i of G */
    movq    %r9, %r14              /* row i of E */
    movq    72(%rsp), %r12         /* F */
    movq    %rcx, %r10
    andq    $-4, %r10              /* nl & -4 */
    xorl    %ebx, %ebx             /* i = 0 */

.Lc_row:
    vxorpd  %ymm1, %ymm1, %ymm1
    xorl    %eax, %eax             /* j = 0 */

.Lc_zero_vector:
    cmpq    %r10, %rax
    jge     .Lc_zero_scalar
    vmovupd %ymm1, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lc_zero_vector

.Lc_zero_scalar:
    cmpq    %rcx, %rax
    jge     .Lc_init_k
    vmovsd  %xmm1, (%r13,%rax,8)
    incq    %rax
    jmp     .Lc_zero_scalar

.Lc_init_k:
    xorl    %ebp, %ebp             /* k = 0 */
    movq    %r12, %r15             /* row k of F */

.Lc_k_loop:
    cmpq    %rsi, %rbp
    jge     .Lc_next_row
    vbroadcastsd (%r14,%rbp,8), %ymm0
    xorl    %eax, %eax             /* j = 0 */

.Lc_j_vector:
    cmpq    %r10, %rax
    jge     .Lc_j_scalar
    vmovupd (%r15,%rax,8), %ymm1
    vmovupd (%r13,%rax,8), %ymm2
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lc_j_vector

.Lc_j_scalar:
    cmpq    %rcx, %rax
    jge     .Lc_next_k
    vmovsd  (%r15,%rax,8), %xmm1
    vmovsd  (%r13,%rax,8), %xmm2
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rax,8)
    incq    %rax
    jmp     .Lc_j_scalar

.Lc_next_k:
    incq    %rbp
    leaq    (%r15,%rcx,8), %r15
    jmp     .Lc_k_loop

.Lc_next_row:
    incq    %rbx
    leaq    (%r13,%rcx,8), %r13
    leaq    (%r14,%rsi,8), %r14
    cmpq    %rdi, %rbx
    jl      .Lc_row

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
