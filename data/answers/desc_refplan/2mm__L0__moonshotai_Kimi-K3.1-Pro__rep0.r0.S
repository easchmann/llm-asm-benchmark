    .text
    .globl mm2
    .type mm2, @function
mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Load the stack arguments after the six pushes. */
    movq 56(%rsp), %r10       /* B */
    movq 64(%rsp), %r11       /* C */
    movq 72(%rsp), %r12       /* D */

    /* Phase 1: tmp = alpha * A * B. */
    movq %r9, %r14            /* current row of A */
    movq %r8, %r13            /* current row of tmp */
    movq %rsi, %r9
    andq $-4, %r9             /* nj rounded down to a multiple of 4 */
    xorl %ebx, %ebx           /* i */

.Lp1_row:
    cmpq %rdi, %rbx
    jge .Lp1_done

    /* Clear the current tmp row. */
    vxorpd %ymm4, %ymm4, %ymm4
    xorl %eax, %eax           /* column index */

.Lp1_zero_vector:
    cmpq %r9, %rax
    jge .Lp1_zero_tail
    vmovupd %ymm4, (%r13,%rax,8)
    addq $4, %rax
    jmp .Lp1_zero_vector

.Lp1_zero_tail:
    cmpq %rsi, %rax
    jge .Lp1_zero_done
    vmovsd %xmm4, (%r13,%rax,8)
    incq %rax
    jmp .Lp1_zero_tail

.Lp1_zero_done:
    xorl %ebp, %ebp           /* k */
    movq %r10, %r15           /* current row of B */

.Lp1_k:
    cmpq %rdx, %rbp
    jge .Lp1_k_done

    /* Broadcast alpha * A[i][k]. */
    vmovsd (%r14,%rbp,8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2

    xorl %eax, %eax           /* j */

.Lp1_j_vector:
    cmpq %r9, %rax
    jge .Lp1_j_tail
    vmovupd (%r13,%rax,8), %ymm4
    vmovupd (%r15,%rax,8), %ymm5
    vmulpd %ymm2, %ymm5, %ymm5
    vaddpd %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%rax,8)
    addq $4, %rax
    jmp .Lp1_j_vector

.Lp1_j_tail:
    cmpq %rsi, %rax
    jge .Lp1_j_done
    vmovsd (%r13,%rax,8), %xmm4
    vmovsd (%r15,%rax,8), %xmm5
    vmulsd %xmm2, %xmm5, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%r13,%rax,8)
    incq %rax
    jmp .Lp1_j_tail

.Lp1_j_done:
    incq %rbp
    leaq (%r15,%rsi,8), %r15  /* next row of B */
    jmp .Lp1_k

.Lp1_k_done:
    leaq (%r14,%rdx,8), %r14  /* next row of A */
    leaq (%r13,%rsi,8), %r13  /* next row of tmp */
    incq %rbx
    jmp .Lp1_row

.Lp1_done:
    /* Phase 2: D = beta * D + tmp * C. */
    movq %r8, %r13            /* current row of tmp */
    movq %r12, %r14           /* current row of D */
    movq %rcx, %r9
    andq $-4, %r9             /* nl rounded down to a multiple of 4 */
    vbroadcastsd %xmm1, %ymm3 /* beta */
    xorl %ebx, %ebx           /* i */

.Lp2_row:
    cmpq %rdi, %rbx
    jge .Lall_done

    /* Scale the current D row by beta. */
    xorl %eax, %eax           /* column index */

.Lp2_scale_vector:
    cmpq %r9, %rax
    jge .Lp2_scale_tail
    vmovupd (%r14,%rax,8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq $4, %rax
    jmp .Lp2_scale_vector

.Lp2_scale_tail:
    cmpq %rcx, %rax
    jge .Lp2_scale_done
    vmovsd (%r14,%rax,8), %xmm4
    vmulsd %xmm1, %xmm4, %xmm4
    vmovsd %xmm4, (%r14,%rax,8)
    incq %rax
    jmp .Lp2_scale_tail

.Lp2_scale_done:
    xorl %ebp, %ebp           /* j */
    movq %r11, %r15           /* current row of C */

.Lp2_j:
    cmpq %rsi, %rbp
    jge .Lp2_j_done

    /* Broadcast tmp[i][j]. */
    vbroadcastsd (%r13,%rbp,8), %ymm2
    xorl %eax, %eax           /* l */

.Lp2_l_vector:
    cmpq %r9, %rax
    jge .Lp2_l_tail
    vmovupd (%r14,%rax,8), %ymm4
    vmovupd (%r15,%rax,8), %ymm5
    vmulpd %ymm2, %ymm5, %ymm5
    vaddpd %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq $4, %rax
    jmp .Lp2_l_vector

.Lp2_l_tail:
    cmpq %rcx, %rax
    jge .Lp2_l_done
    vmovsd (%r14,%rax,8), %xmm4
    vmovsd (%r15,%rax,8), %xmm5
    vmulsd %xmm2, %xmm5, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%r14,%rax,8)
    incq %rax
    jmp .Lp2_l_tail

.Lp2_l_done:
    incq %rbp
    leaq (%r15,%rcx,8), %r15  /* next row of C */
    jmp .Lp2_j

.Lp2_j_done:
    leaq (%r14,%rcx,8), %r14  /* next row of D */
    leaq (%r13,%rsi,8), %r13  /* next row of tmp */
    incq %rbx
    jmp .Lp2_row

.Lall_done:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .size mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
