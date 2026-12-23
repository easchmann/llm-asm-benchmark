    .text
    .globl mm3
    .type mm3, @function
mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Preserve the dimensions in callee-saved registers. */
    movq    %rdi, %r12          /* ni */
    movq    %rsi, %r13          /* nj */
    movq    %rdx, %r14          /* nk */
    movq    %rcx, %r15          /* nl */
    movq    %r8, %rbx           /* nm */
                                /* r9 remains the base of E */

    /*
     * Phase 1: E = A * B
     * r10 = current A row, r11 = current E row.
     */
    movq    16(%rbp), %r10
    movq    %r9, %r11
    movq    %r13, %rcx
    andq    $-4, %rcx           /* nj rounded down to a multiple of four */
    xorl    %edi, %edi

.L_e_row:
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %edx, %edx

.L_e_zero_vector:
    cmpq    %rcx, %rdx
    jae     .L_e_zero_tail
    vmovupd %ymm0, (%r11,%rdx,8)
    addq    $4, %rdx
    jmp     .L_e_zero_vector

.L_e_zero_tail:
    cmpq    %r13, %rdx
    jae     .L_e_zero_done
    vmovsd  %xmm0, (%r11,%rdx,8)
    incq    %rdx
    jmp     .L_e_zero_tail

.L_e_zero_done:
    movq    24(%rbp), %r8       /* current B row = B base */
    xorl    %esi, %esi          /* k = 0 */

.L_e_k:
    vbroadcastsd (%r10,%rsi,8), %ymm0
    xorl    %edx, %edx          /* j = 0 */

.L_e_vector:
    cmpq    %rcx, %rdx
    jae     .L_e_tail
    vmovupd (%r8,%rdx,8), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm1
    vmovupd (%r11,%rdx,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rdx,8)
    addq    $4, %rdx
    jmp     .L_e_vector

.L_e_tail:
    cmpq    %r13, %rdx
    jae     .L_e_k_done
    vmovsd  (%r8,%rdx,8), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm1
    vmovsd  (%r11,%rdx,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%rdx,8)
    incq    %rdx
    jmp     .L_e_tail

.L_e_k_done:
    leaq    0(,%r13,8), %rax
    addq    %rax, %r8           /* next B row */
    incq    %rsi
    cmpq    %r14, %rsi
    jl      .L_e_k

    leaq    0(,%r14,8), %rax
    addq    %rax, %r10          /* next A row */
    leaq    0(,%r13,8), %rax
    addq    %rax, %r11          /* next E row */
    incq    %rdi
    cmpq    %r12, %rdi
    jl      .L_e_row

    /*
     * Phase 2: F = C * D
     * r10 = current C row, r11 = current F row.
     */
    movq    40(%rbp), %r10
    movq    32(%rbp), %r11
    movq    %r15, %rcx
    andq    $-4, %rcx           /* nl rounded down to a multiple of four */
    xorl    %edi, %edi

.L_f_row:
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %edx, %edx

.L_f_zero_vector:
    cmpq    %rcx, %rdx
    jae     .L_f_zero_tail
    vmovupd %ymm0, (%r11,%rdx,8)
    addq    $4, %rdx
    jmp     .L_f_zero_vector

.L_f_zero_tail:
    cmpq    %r15, %rdx
    jae     .L_f_zero_done
    vmovsd  %xmm0, (%r11,%rdx,8)
    incq    %rdx
    jmp     .L_f_zero_tail

.L_f_zero_done:
    movq    48(%rbp), %r8       /* current D row = D base */
    xorl    %esi, %esi          /* k = 0 */

.L_f_k:
    vbroadcastsd (%r10,%rsi,8), %ymm0
    xorl    %edx, %edx          /* j = 0 */

.L_f_vector:
    cmpq    %rcx, %rdx
    jae     .L_f_tail
    vmovupd (%r8,%rdx,8), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm1
    vmovupd (%r11,%rdx,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rdx,8)
    addq    $4, %rdx
    jmp     .L_f_vector

.L_f_tail:
    cmpq    %r15, %rdx
    jae     .L_f_k_done
    vmovsd  (%r8,%rdx,8), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm1
    vmovsd  (%r11,%rdx,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%rdx,8)
    incq    %rdx
    jmp     .L_f_tail

.L_f_k_done:
    leaq    0(,%r15,8), %rax
    addq    %rax, %r8           /* next D row */
    incq    %rsi
    cmpq    %rbx, %rsi
    jl      .L_f_k

    leaq    0(,%rbx,8), %rax
    addq    %rax, %r10          /* next C row */
    leaq    0(,%r15,8), %rax
    addq    %rax, %r11          /* next F row */
    incq    %rdi
    cmpq    %r13, %rdi
    jl      .L_f_row

    /*
     * Phase 3: G = E * F
     * r10 = current E row, r11 = current G row.
     */
    movq    %r9, %r10
    movq    56(%rbp), %r11
    movq    %r15, %rcx
    andq    $-4, %rcx           /* nl rounded down to a multiple of four */
    xorl    %edi, %edi

.L_g_row:
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %edx, %edx

.L_g_zero_vector:
    cmpq    %rcx, %rdx
    jae     .L_g_zero_tail
    vmovupd %ymm0, (%r11,%rdx,8)
    addq    $4, %rdx
    jmp     .L_g_zero_vector

.L_g_zero_tail:
    cmpq    %r15, %rdx
    jae     .L_g_zero_done
    vmovsd  %xmm0, (%r11,%rdx,8)
    incq    %rdx
    jmp     .L_g_zero_tail

.L_g_zero_done:
    movq    32(%rbp), %r8       /* current F row = F base */
    xorl    %esi, %esi          /* k = 0 */

.L_g_k:
    vbroadcastsd (%r10,%rsi,8), %ymm0
    xorl    %edx, %edx          /* j = 0 */

.L_g_vector:
    cmpq    %rcx, %rdx
    jae     .L_g_tail
    vmovupd (%r8,%rdx,8), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm1
    vmovupd (%r11,%rdx,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rdx,8)
    addq    $4, %rdx
    jmp     .L_g_vector

.L_g_tail:
    cmpq    %r15, %rdx
    jae     .L_g_k_done
    vmovsd  (%r8,%rdx,8), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm1
    vmovsd  (%r11,%rdx,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%rdx,8)
    incq    %rdx
    jmp     .L_g_tail

.L_g_k_done:
    leaq    0(,%r15,8), %rax
    addq    %rax, %r8           /* next F row */
    incq    %rsi
    cmpq    %r13, %rsi
    jl      .L_g_k

    leaq    0(,%r13,8), %rax
    addq    %rax, %r10          /* next E row */
    leaq    0(,%r15,8), %rax
    addq    %rax, %r11          /* next G row */
    incq    %rdi
    cmpq    %r12, %rdi
    jl      .L_g_row

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
