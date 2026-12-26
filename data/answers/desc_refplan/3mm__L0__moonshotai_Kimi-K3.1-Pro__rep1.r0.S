    .text
    .globl mm3
    .type mm3, @function
mm3:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /*
     * After the six pushes, stack arguments are:
     *   56(%rsp) = A
     *   64(%rsp) = B
     *   72(%rsp) = F
     *   80(%rsp) = C
     *   88(%rsp) = D
     *   96(%rsp) = G
     */

    /* E = A * B: p = ni, r = nk, q = nj. */
    movq %r9, %r13              /* Row i of E. */
    movq 56(%rsp), %r14         /* Row i of A. */
    movq 64(%rsp), %r12         /* Base of B. */
    xorl %ebx, %ebx             /* i = 0. */

.L_e_row:
    vxorpd %ymm0, %ymm0, %ymm0
    movq %rsi, %r10
    andq $-4, %r10              /* nj rounded down to a multiple of 4. */
    xorl %eax, %eax             /* j = 0. */

.L_e_zero_vector:
    cmpq %r10, %rax
    jge .L_e_zero_scalar
    vmovupd %ymm0, (%r13,%rax,8)
    addq $4, %rax
    jmp .L_e_zero_vector

.L_e_zero_scalar:
    cmpq %rsi, %rax
    jge .L_e_zero_done
    vmovsd %xmm0, (%r13,%rax,8)
    incq %rax
    jmp .L_e_zero_scalar

.L_e_zero_done:
    movq %r12, %r15             /* Row k of B, initially row 0. */
    xorl %ebp, %ebp             /* k = 0. */

.L_e_k:
    vbroadcastsd (%r14,%rbp,8), %ymm0
    xorl %eax, %eax             /* j = 0. */

.L_e_vector:
    cmpq %r10, %rax
    jge .L_e_scalar
    vmovupd (%r13,%rax,8), %ymm1
    vmovupd (%r15,%rax,8), %ymm2
    vmulpd %ymm2, %ymm0, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%rax,8)
    addq $4, %rax
    jmp .L_e_vector

.L_e_scalar:
    cmpq %rsi, %rax
    jge .L_e_k_done
    vmovsd (%r13,%rax,8), %xmm1
    vmovsd (%r15,%rax,8), %xmm2
    vmulsd %xmm2, %xmm0, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%r13,%rax,8)
    incq %rax
    jmp .L_e_scalar

.L_e_k_done:
    movq %rsi, %r11
    salq $3, %r11
    addq %r11, %r15             /* Advance to the next row of B. */
    incq %rbp
    cmpq %rdx, %rbp
    jl .L_e_k

    addq %r11, %r13             /* Advance E by nj doubles. */
    movq %rdx, %r11
    salq $3, %r11
    addq %r11, %r14             /* Advance A by nk doubles. */
    incq %rbx
    cmpq %rdi, %rbx
    jl .L_e_row

    /* F = C * D: p = nj, r = nm, q = nl. */
    movq 72(%rsp), %r13         /* Row i of F. */
    movq 80(%rsp), %r14         /* Row i of C. */
    movq 88(%rsp), %r12         /* Base of D. */
    xorl %ebx, %ebx             /* i = 0. */

.L_f_row:
    vxorpd %ymm0, %ymm0, %ymm0
    movq %rcx, %r10
    andq $-4, %r10              /* nl rounded down to a multiple of 4. */
    xorl %eax, %eax             /* j = 0. */

.L_f_zero_vector:
    cmpq %r10, %rax
    jge .L_f_zero_scalar
    vmovupd %ymm0, (%r13,%rax,8)
    addq $4, %rax
    jmp .L_f_zero_vector

.L_f_zero_scalar:
    cmpq %rcx, %rax
    jge .L_f_zero_done
    vmovsd %xmm0, (%r13,%rax,8)
    incq %rax
    jmp .L_f_zero_scalar

.L_f_zero_done:
    movq %r12, %r15             /* Row k of D, initially row 0. */
    xorl %ebp, %ebp             /* k = 0. */

.L_f_k:
    vbroadcastsd (%r14,%rbp,8), %ymm0
    xorl %eax, %eax             /* j = 0. */

.L_f_vector:
    cmpq %r10, %rax
    jge .L_f_scalar
    vmovupd (%r13,%rax,8), %ymm1
    vmovupd (%r15,%rax,8), %ymm2
    vmulpd %ymm2, %ymm0, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%rax,8)
    addq $4, %rax
    jmp .L_f_vector

.L_f_scalar:
    cmpq %rcx, %rax
    jge .L_f_k_done
    vmovsd (%r13,%rax,8), %xmm1
    vmovsd (%r15,%rax,8), %xmm2
    vmulsd %xmm2, %xmm0, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%r13,%rax,8)
    incq %rax
    jmp .L_f_scalar

.L_f_k_done:
    movq %rcx, %r11
    salq $3, %r11
    addq %r11, %r15             /* Advance to the next row of D. */
    incq %rbp
    cmpq %r8, %rbp
    jl .L_f_k

    addq %r11, %r13             /* Advance F by nl doubles. */
    movq %r8, %r11
    salq $3, %r11
    addq %r11, %r14             /* Advance C by nm doubles. */
    incq %rbx
    cmpq %rsi, %rbx
    jl .L_f_row

    /* G = E * F: p = ni, r = nj, q = nl. */
    movq 96(%rsp), %r13         /* Row i of G. */
    movq %r9, %r14              /* Row i of E. */
    movq 72(%rsp), %r12         /* Base of F. */
    xorl %ebx, %ebx             /* i = 0. */

.L_g_row:
    vxorpd %ymm0, %ymm0, %ymm0
    movq %rcx, %r10
    andq $-4, %r10              /* nl rounded down to a multiple of 4. */
    xorl %eax, %eax             /* j = 0. */

.L_g_zero_vector:
    cmpq %r10, %rax
    jge .L_g_zero_scalar
    vmovupd %ymm0, (%r13,%rax,8)
    addq $4, %rax
    jmp .L_g_zero_vector

.L_g_zero_scalar:
    cmpq %rcx, %rax
    jge .L_g_zero_done
    vmovsd %xmm0, (%r13,%rax,8)
    incq %rax
    jmp .L_g_zero_scalar

.L_g_zero_done:
    movq %r12, %r15             /* Row k of F, initially row 0. */
    xorl %ebp, %ebp             /* k = 0. */

.L_g_k:
    vbroadcastsd (%r14,%rbp,8), %ymm0
    xorl %eax, %eax             /* j = 0. */

.L_g_vector:
    cmpq %r10, %rax
    jge .L_g_scalar
    vmovupd (%r13,%rax,8), %ymm1
    vmovupd (%r15,%rax,8), %ymm2
    vmulpd %ymm2, %ymm0, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%rax,8)
    addq $4, %rax
    jmp .L_g_vector

.L_g_scalar:
    cmpq %rcx, %rax
    jge .L_g_k_done
    vmovsd (%r13,%rax,8), %xmm1
    vmovsd (%r15,%rax,8), %xmm2
    vmulsd %xmm2, %xmm0, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%r13,%rax,8)
    incq %rax
    jmp .L_g_scalar

.L_g_k_done:
    movq %rcx, %r11
    salq $3, %r11
    addq %r11, %r15             /* Advance to the next row of F. */
    incq %rbp
    cmpq %rsi, %rbp
    jl .L_g_k

    addq %r11, %r13             /* Advance G by nl doubles. */
    movq %rsi, %r11
    salq $3, %r11
    addq %r11, %r14             /* Advance E by nj doubles. */
    incq %rbx
    cmpq %rdi, %rbx
    jl .L_g_row

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    vzeroupper
    ret

    .size mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
