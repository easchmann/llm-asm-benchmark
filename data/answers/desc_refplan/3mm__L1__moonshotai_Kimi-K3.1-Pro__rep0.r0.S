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
    movq    56(%rsp), %r14        /* current row of A */
    movq    64(%rsp), %r12        /* base of B */
    movq    %r9, %r13             /* current row of E */
    movq    %rsi, %r10
    andq    $-4, %r10             /* vectorized column bound */
    xorl    %ebx, %ebx            /* i = 0 */

.Lmm3_e_row:
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax            /* j = 0 */

.Lmm3_e_zero_vector:
    cmpq    %r10, %rax
    jae     .Lmm3_e_zero_scalar
    vmovups %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lmm3_e_zero_vector

.Lmm3_e_zero_scalar:
    cmpq    %rsi, %rax
    jae     .Lmm3_e_k_init
    movq    $0, (%r13,%rax,8)
    incq    %rax
    jmp     .Lmm3_e_zero_scalar

.Lmm3_e_k_init:
    xorl    %ebp, %ebp            /* k = 0 */
    movq    %r12, %r15            /* current row of B */

.Lmm3_e_k:
    vbroadcastsd (%r14,%rbp,8), %ymm0
    xorl    %eax, %eax            /* j = 0 */

.Lmm3_e_vector:
    cmpq    %r10, %rax
    jae     .Lmm3_e_scalar
    vmovups (%r13,%rax,8), %ymm1
    vmovups (%r15,%rax,8), %ymm2
    vmulpd  %ymm2, %ymm0, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovups %ymm1, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lmm3_e_vector

.Lmm3_e_scalar:
    cmpq    %rsi, %rax
    jae     .Lmm3_e_k_next
    vmovsd  (%r13,%rax,8), %xmm1
    vmulsd  (%r15,%rax,8), %xmm0, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rax,8)
    incq    %rax
    jmp     .Lmm3_e_scalar

.Lmm3_e_k_next:
    incq    %rbp
    leaq    (%r15,%rsi,8), %r15
    cmpq    %rdx, %rbp
    jb      .Lmm3_e_k

    leaq    (%r13,%rsi,8), %r13   /* next row of E */
    leaq    (%r14,%rdx,8), %r14   /* next row of A */
    incq    %rbx
    cmpq    %rdi, %rbx
    jb      .Lmm3_e_row

    /*
     * F = C * D
     * p = nj (rsi), r = nm (r8), q = nl (rcx)
     */
    movq    72(%rsp), %r13        /* current row of F */
    movq    80(%rsp), %r14        /* current row of C */
    movq    88(%rsp), %r12        /* base of D */
    movq    %rcx, %r10
    andq    $-4, %r10
    xorl    %ebx, %ebx

.Lmm3_f_row:
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax

.Lmm3_f_zero_vector:
    cmpq    %r10, %rax
    jae     .Lmm3_f_zero_scalar
    vmovups %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lmm3_f_zero_vector

.Lmm3_f_zero_scalar:
    cmpq    %rcx, %rax
    jae     .Lmm3_f_k_init
    movq    $0, (%r13,%rax,8)
    incq    %rax
    jmp     .Lmm3_f_zero_scalar

.Lmm3_f_k_init:
    xorl    %ebp, %ebp
    movq    %r12, %r15            /* current row of D */

.Lmm3_f_k:
    vbroadcastsd (%r14,%rbp,8), %ymm0
    xorl    %eax, %eax

.Lmm3_f_vector:
    cmpq    %r10, %rax
    jae     .Lmm3_f_scalar
    vmovups (%r13,%rax,8), %ymm1
    vmovups (%r15,%rax,8), %ymm2
    vmulpd  %ymm2, %ymm0, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovups %ymm1, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lmm3_f_vector

.Lmm3_f_scalar:
    cmpq    %rcx, %rax
    jae     .Lmm3_f_k_next
    vmovsd  (%r13,%rax,8), %xmm1
    vmulsd  (%r15,%rax,8), %xmm0, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rax,8)
    incq    %rax
    jmp     .Lmm3_f_scalar

.Lmm3_f_k_next:
    incq    %rbp
    leaq    (%r15,%rcx,8), %r15
    cmpq    %r8, %rbp
    jb      .Lmm3_f_k

    leaq    (%r13,%rcx,8), %r13   /* next row of F */
    leaq    (%r14,%r8,8), %r14    /* next row of C */
    incq    %rbx
    cmpq    %rsi, %rbx
    jb      .Lmm3_f_row

    /*
     * G = E * F
     * p = ni (rdi), r = nj (rsi), q = nl (rcx)
     */
    movq    96(%rsp), %r13        /* current row of G */
    movq    %r9, %r14             /* current row of E */
    movq    72(%rsp), %r12        /* base of F */
    movq    %rcx, %r10
    andq    $-4, %r10
    xorl    %ebx, %ebx

.Lmm3_g_row:
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax

.Lmm3_g_zero_vector:
    cmpq    %r10, %rax
    jae     .Lmm3_g_zero_scalar
    vmovups %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lmm3_g_zero_vector

.Lmm3_g_zero_scalar:
    cmpq    %rcx, %rax
    jae     .Lmm3_g_k_init
    movq    $0, (%r13,%rax,8)
    incq    %rax
    jmp     .Lmm3_g_zero_scalar

.Lmm3_g_k_init:
    xorl    %ebp, %ebp
    movq    %r12, %r15            /* current row of F */

.Lmm3_g_k:
    vbroadcastsd (%r14,%rbp,8), %ymm0
    xorl    %eax, %eax

.Lmm3_g_vector:
    cmpq    %r10, %rax
    jae     .Lmm3_g_scalar
    vmovups (%r13,%rax,8), %ymm1
    vmovups (%r15,%rax,8), %ymm2
    vmulpd  %ymm2, %ymm0, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovups %ymm1, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lmm3_g_vector

.Lmm3_g_scalar:
    cmpq    %rcx, %rax
    jae     .Lmm3_g_k_next
    vmovsd  (%r13,%rax,8), %xmm1
    vmulsd  (%r15,%rax,8), %xmm0, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rax,8)
    incq    %rax
    jmp     .Lmm3_g_scalar

.Lmm3_g_k_next:
    incq    %rbp
    leaq    (%r15,%rcx,8), %r15
    cmpq    %rsi, %rbp
    jb      .Lmm3_g_k

    leaq    (%r13,%rcx,8), %r13   /* next row of G */
    leaq    (%r14,%rsi,8), %r14   /* next row of E */
    incq    %rbx
    cmpq    %rdi, %rbx
    jb      .Lmm3_g_row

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
