.text
.globl mm3
.type mm3, @function

mm3:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $64, %rsp

    /* Save dimensions */
    mov %rdi, %rbx          /* ni */
    mov %rsi, %r12          /* nj */
    mov %rdx, %r13          /* nk */
    mov %rcx, %r14          /* nl */
    mov %r8, %r15           /* nm */

    /* Save pointers */
    mov %r9, -48(%rbp)      /* E */
    mov 16(%rbp), %rax
    mov %rax, -56(%rbp)     /* A */
    mov 24(%rbp), %rax
    mov %rax, -64(%rbp)     /* B */
    mov 32(%rbp), %rax
    mov %rax, -72(%rbp)     /* F */
    mov 40(%rbp), %rax
    mov %rax, -80(%rbp)     /* C */
    mov 48(%rbp), %rax
    mov %rax, -88(%rbp)     /* D */
    mov 56(%rbp), %rax
    mov %rax, -96(%rbp)     /* G */

    /* E = A * B */
    xor %r8d, %r8d          /* i = 0 */
.L_e_i:
    cmp %r8, %rbx
    jle .L_e_done

    mov %r8, %rax
    imul %r12, %rax
    mov -48(%rbp), %r11
    lea (%r11,%rax,8), %rdi

    vxorpd %xmm0, %xmm0, %xmm0
    xor %r10d, %r10d
.L_e_zero_j:
    cmp %r10, %r12
    jle .L_e_zero_done
    vmovsd %xmm0, (%rdi,%r10,8)
    inc %r10
    jmp .L_e_zero_j
.L_e_zero_done:

    xor %r9d, %r9d          /* k = 0 */
.L_e_k:
    cmp %r9, %r13
    jle .L_e_k_done

    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    mov -56(%rbp), %r11
    vmovsd (%r11,%rax,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    xor %r10d, %r10d        /* j = 0 */
.L_e_k_j:
    lea 4(%r10), %rax
    cmp %rax, %r12
    jl .L_e_k_j_tail

    mov %r9, %rcx
    imul %r12, %rcx
    add %r10, %rcx
    shl $3, %rcx
    mov -64(%rbp), %r11
    lea (%r11,%rcx), %rsi

    vmovupd (%rsi), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%rdi,%r10,8), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi,%r10,8)

    add $4, %r10
    jmp .L_e_k_j

.L_e_k_j_tail:
    cmp %r10, %r12
    jle .L_e_k_j_finish

    mov %r9, %rcx
    imul %r12, %rcx
    add %r10, %rcx
    shl $3, %rcx
    mov -64(%rbp), %r11
    lea (%r11,%rcx), %rsi

    vmovsd (%rsi), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd (%rdi,%r10,8), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%rdi,%r10,8)

    inc %r10
    jmp .L_e_k_j_tail

.L_e_k_j_finish:
    inc %r9
    jmp .L_e_k
.L_e_k_done:

    inc %r8
    jmp .L_e_i
.L_e_done:

    /* F = C * D */
    xor %r8d, %r8d          /* i = 0 */
.L_f_i:
    cmp %r8, %r12
    jle .L_f_done

    mov %r8, %rax
    imul %r14, %rax
    mov -72(%rbp), %r11
    lea (%r11,%rax,8), %rdi

    vxorpd %xmm0, %xmm0, %xmm0
    xor %r10d, %r10d
.L_f_zero_j:
    cmp %r10, %r14
    jle .L_f_zero_done
    vmovsd %xmm0, (%rdi,%r10,8)
    inc %r10
    jmp .L_f_zero_j
.L_f_zero_done:

    xor %r9d, %r9d          /* k = 0 */
.L_f_k:
    cmp %r9, %r15
    jle .L_f_k_done

    mov %r8, %rax
    imul %r15, %rax
    add %r9, %rax
    mov -80(%rbp), %r11
    vmovsd (%r11,%rax,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    xor %r10d, %r10d        /* j = 0 */
.L_f_k_j:
    lea 4(%r10), %rax
    cmp %rax, %r14
    jl .L_f_k_j_tail

    mov %r9, %rcx
    imul %r14, %rcx
    add %r10, %rcx
    shl $3, %rcx
    mov -88(%rbp), %r11
    lea (%r11,%rcx), %rsi

    vmovupd (%rsi), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%rdi,%r10,8), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi,%r10,8)

    add $4, %r10
    jmp .L_f_k_j

.L_f_k_j_tail:
    cmp %r10, %r14
    jle .L_f_k_j_finish

    mov %r9, %rcx
    imul %r14, %rcx
    add %r10, %rcx
    shl $3, %rcx
    mov -88(%rbp), %r11
    lea (%r11,%rcx), %rsi

    vmovsd (%rsi), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd (%rdi,%r10,8), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%rdi,%r10,8)

    inc %r10
    jmp .L_f_k_j_tail

.L_f_k_j_finish:
    inc %r9
    jmp .L_f_k
.L_f_k_done:

    inc %r8
    jmp .L_f_i
.L_f_done:

    /* G = E * F */
    xor %r8d, %r8d          /* i = 0 */
.L_g_i:
    cmp %r8, %rbx
    jle .L_g_done

    mov %r8, %rax
    imul %r14, %rax
    mov -96(%rbp), %r11
    lea (%r11,%rax,8), %rdi

    vxorpd %xmm0, %xmm0, %xmm0
    xor %r10d, %r10d
.L_g_zero_j:
    cmp %r10, %r14
    jle .L_g_zero_done
    vmovsd %xmm0, (%rdi,%r10,8)
    inc %r10
    jmp .L_g_zero_j
.L_g_zero_done:

    xor %r9d, %r9d          /* k = 0 */
.L_g_k:
    cmp %r9, %r12
    jle .L_g_k_done

    mov %r8, %rax
    imul %r12, %rax
    add %r9, %rax
    mov -48(%rbp), %r11
    vmovsd (%r11,%rax,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    xor %r10d, %r10d        /* j = 0 */
.L_g_k_j:
    lea 4(%r10), %rax
    cmp %rax, %r14
    jl .L_g_k_j_tail

    mov %r9, %rcx
    imul %r14, %rcx
    add %r10, %rcx
    shl $3, %rcx
    mov -72(%rbp), %r11
    lea (%r11,%rcx), %rsi

    vmovupd (%rsi), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%rdi,%r10,8), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi,%r10,8)

    add $4, %r10
    jmp .L_g_k_j

.L_g_k_j_tail:
    cmp %r10, %r14
    jle .L_g_k_j_finish

    mov %r9, %rcx
    imul %r14, %rcx
    add %r10, %rcx
    shl $3, %rcx
    mov -72(%rbp), %r11
    lea (%r11,%rcx), %rsi

    vmovsd (%rsi), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd (%rdi,%r10,8), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%rdi,%r10,8)

    inc %r10
    jmp .L_g_k_j_tail

.L_g_k_j_finish:
    inc %r9
    jmp .L_g_k
.L_g_k_done:

    inc %r8
    jmp .L_g_i
.L_g_done:

    vzeroupper
    add $64, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size mm3, .-mm3
