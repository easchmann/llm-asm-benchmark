/* mm2: D = beta*D + alpha*(A*B)*C, using scalar double-precision loops */
.text
.globl mm2
.type mm2, @function

mm2:
    /* Save callee-saved registers and set up frame */
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $32, %rsp

    /* Save alpha and beta on stack */
    movsd %xmm0, -8(%rbp)
    movsd %xmm1, -16(%rbp)

    /* Move arguments to safe registers */
    movq %rdi, %rbx          /* ni */
    movq %rsi, %r12          /* nj */
    movq %rdx, %r13          /* nk */
    movq %rcx, %r14          /* nl */
    /* r8 = tmp (already in r8) */
    /* r9 = A  (already in r9) */
    movq 16(%rbp), %r10      /* B */
    movq 24(%rbp), %r11      /* C */
    movq 32(%rbp), %r15      /* D */

    /* ============ First block: tmp = alpha * A * B ============ */
    xorl %eax, %eax          /* i = 0 */
.L1_i:
    cmpq %rbx, %rax
    jge .L1_i_end

    /* rowTmp = tmp + i*nj */
    movq %rax, %rcx
    imulq %r12, %rcx
    leaq (%r8,%rcx,8), %rdi

    /* zero rowTmp (j loop) */
    xorl %r11d, %r11d        /* j = 0 */
.L1_zero_j:
    cmpq %r12, %r11
    jge .L1_zero_end
    movq $0, (%rdi,%r11,8)
    incq %r11
    jmp .L1_zero_j
.L1_zero_end:

    /* rowA = A + i*nk */
    movq %rax, %rcx
    imulq %r13, %rcx
    leaq (%r9,%rcx,8), %rsi

    /* k loop */
    xorl %edx, %edx          /* k = 0 */
.L1_k:
    cmpq %r13, %rdx
    jge .L1_k_end

    /* a = alpha * A[i,k] */
    movsd (%rsi,%rdx,8), %xmm0
    mulsd -8(%rbp), %xmm0

    /* rowB = B + k*nj */
    movq %rdx, %rcx
    imulq %r12, %rcx
    leaq (%r10,%rcx,8), %rcx

    /* j loop: tmp[i,j] += a * B[k,j] */
    xorl %r11d, %r11d        /* j = 0 */
.L1_j:
    cmpq %r12, %r11
    jge .L1_j_end
    movsd (%rcx,%r11,8), %xmm1   /* B[k,j] */
    mulsd %xmm0, %xmm1
    movsd (%rdi,%r11,8), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rdi,%r11,8)
    incq %r11
    jmp .L1_j
.L1_j_end:

    incq %rdx
    jmp .L1_k
.L1_k_end:

    incq %rax
    jmp .L1_i
.L1_i_end:

    /* Reload C base (r11 was used as j counter above) */
    movq 24(%rbp), %r11

    /* ============ Second block: D = beta*D + tmp * C ============ */
    xorl %eax, %eax          /* i = 0 */
.L2_i:
    cmpq %rbx, %rax
    jge .L2_i_end

    /* Drow = D + i*nl */
    movq %rax, %rcx
    imulq %r14, %rcx
    leaq (%r15,%rcx,8), %rdi

    /* scale Drow by beta */
    movsd -16(%rbp), %xmm3   /* beta */
    xorl %r9d, %r9d          /* l = 0 */
.L2_scale:
    cmpq %r14, %r9
    jge .L2_scale_end
    movsd (%rdi,%r9,8), %xmm0
    mulsd %xmm3, %xmm0
    movsd %xmm0, (%rdi,%r9,8)
    incq %r9
    jmp .L2_scale
.L2_scale_end:

    /* Trow = tmp + i*nj */
    movq %rax, %rcx
    imulq %r12, %rcx
    leaq (%r8,%rcx,8), %rsi

    /* k loop over nj */
    xorl %edx, %edx          /* k = 0 */
.L2_k:
    cmpq %r12, %rdx
    jge .L2_k_end

    /* t = tmp[i,k] */
    movsd (%rsi,%rdx,8), %xmm0

    /* Crow = C + k*nl */
    movq %rdx, %rcx
    imulq %r14, %rcx
    leaq (%r11,%rcx,8), %rcx

    /* l loop: D[i,l] += t * C[k,l] */
    xorl %r9d, %r9d          /* l = 0 */
.L2_l:
    cmpq %r14, %r9
    jge .L2_l_end
    movsd (%rcx,%r9,8), %xmm1 /* C[k,l] */
    mulsd %xmm0, %xmm1
    movsd (%rdi,%r9,8), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rdi,%r9,8)
    incq %r9
    jmp .L2_l
.L2_l_end:

    incq %rdx
    jmp .L2_k
.L2_k_end:

    incq %rax
    jmp .L2_i
.L2_i_end:

    /* Epilogue */
    addq $32, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size mm2, .-mm2
