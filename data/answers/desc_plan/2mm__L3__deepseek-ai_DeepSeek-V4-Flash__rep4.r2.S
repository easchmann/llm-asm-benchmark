    .text
    .globl mm2

/* void mm2(long ni, long nj, long nk, long nl,
            double alpha, double beta, double *tmp,
            const double *A, const double *B, const double *C, double *D) */

mm2:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save arguments */
    movq    %rdi, %r12          /* ni */
    movq    %rsi, %r13          /* nj */
    movq    %rdx, %r14          /* nk */
    movq    %rcx, %r15          /* nl */
    /* r8 = tmp (already in r8) */
    /* r9 = A (already in r9) */
    
    /* Load B, C, D from stack (after 6 pushes, offsets are 48+8, 48+16, 48+24) */
    movq    56(%rsp), %r10      /* B */
    movq    64(%rsp), %rbp      /* C */
    movq    72(%rsp), %rbx      /* D */

    /* Step 1: Zero tmp (size ni*nj doubles) */
    movq    %r12, %rax
    imulq   %r13, %rax          /* rax = ni*nj */
    movq    %rax, %rcx          /* counter */
    movq    %r8, %rdi           /* tmp pointer */
    xorl    %eax, %eax
.Lzero_loop:
    testq   %rcx, %rcx
    jle     .Lzero_done
    movq    $0, (%rdi)
    addq    $8, %rdi
    decq    %rcx
    jmp     .Lzero_loop
.Lzero_done:

    /* Step 2: tmp = alpha * A * B */
    /* Register usage:
       r12 = ni, r13 = nj, r14 = nk
       r8 = tmp, r9 = A, r10 = B
    */

    /* for i = 0 to ni-1 */
    xorl    %eax, %eax          /* i = 0 */
.L_outer_i:
    cmpq    %r12, %rax
    jge     .L_outer_i_done

    /* for k = 0 to nk-1 */
    xorl    %ecx, %ecx          /* k = 0 */
.L_middle_k:
    cmpq    %r14, %rcx
    jge     .L_middle_k_done

    /* a_val = alpha * A[i][k] */
    movq    %rax, %rdx
    imulq   %r14, %rdx          /* i*nk */
    addq    %rcx, %rdx
    movq    %r9, %rsi           /* A base */
    movsd   (%rsi,%rdx,8), %xmm2
    mulsd   %xmm0, %xmm2        /* * alpha */
    vbroadcastsd %xmm2, %ymm2

    /* B_row = B + k*nj */
    movq    %rcx, %rdx
    imulq   %r13, %rdx          /* k*nj */
    movq    %r10, %rsi          /* B base */
    movq    %rdx, %r11          /* save offset k*nj */
    leaq    (%rsi,%rdx,8), %rsi /* rsi = B_row */

    /* tmp_row = tmp + i*nj */
    movq    %rax, %rdx
    imulq   %r13, %rdx          /* i*nj */
    movq    %r8, %rdi           /* tmp base */
    leaq    (%rdi,%rdx,8), %rdi /* rdi = tmp_row */

    /* inner j loop */
    xorl    %edx, %edx          /* j = 0 */
.L_inner_j:
    /* vector part if j+4 <= nj */
    leaq    4(%rdx), %r11
    cmpq    %r13, %r11
    jg      .L_inner_tail
    vmovupd (%rsi,%rdx,8), %ymm3
    vmovupd (%rdi,%rdx,8), %ymm4
    vfmadd231pd %ymm2, %ymm3, %ymm4
    vmovupd %ymm4, (%rdi,%rdx,8)
    addq    $4, %rdx
    jmp     .L_inner_j
.L_inner_tail:
    cmpq    %r13, %rdx
    jge     .L_inner_j_done
    vmovsd  (%rsi,%rdx,8), %xmm3
    vmovsd  (%rdi,%rdx,8), %xmm4
    vfmadd231sd %xmm2, %xmm3, %xmm4
    vmovsd  %xmm4, (%rdi,%rdx,8)
    incq    %rdx
    jmp     .L_inner_tail
.L_inner_j_done:

    incq    %rcx
    jmp     .L_middle_k
.L_middle_k_done:

    incq    %rax
    jmp     .L_outer_i
.L_outer_i_done:

    /* Step 3: D = beta*D + tmp * C */
    /* Register usage:
       r12 = ni, r13 = nj, r15 = nl
       r8 = tmp, rbp = C, rbx = D
    */

    /* broadcast beta to ymm1 */
    vbroadcastsd %xmm1, %ymm1

    /* for i = 0 to ni-1 */
    xorl    %eax, %eax          /* i = 0 */
.L_d_outer:
    cmpq    %r12, %rax
    jge     .L_d_outer_done

    /* for j = 0 to nj-1 */
    xorl    %ecx, %ecx          /* j = 0 */
.L_d_middle:
    cmpq    %r13, %rcx
    jge     .L_d_middle_done

    /* t = tmp[i][j] */
    movq    %rax, %rdx
    imulq   %r13, %rdx          /* i*nj */
    addq    %rcx, %rdx
    movq    %r8, %rsi           /* tmp base */
    movsd   (%rsi,%rdx,8), %xmm2 /* t */
    vbroadcastsd %xmm2, %ymm2   /* broadcast t */

    /* C_row = C + j*nl */
    movq    %rcx, %rdx
    imulq   %r15, %rdx          /* j*nl */
    movq    %rbp, %rsi          /* C base */
    leaq    (%rsi,%rdx,8), %rsi /* rsi = C_row */

    /* D_row = D + i*nl */
    movq    %rax, %rdx
    imulq   %r15, %rdx          /* i*nl */
    movq    %rbx, %rdi          /* D base */
    leaq    (%rdi,%rdx,8), %rdi /* rdi = D_row */

    /* inner l loop */
    xorl    %edx, %edx          /* l = 0 */
.L_d_inner:
    /* vector part if l+4 <= nl */
    leaq    4(%rdx), %r11
    cmpq    %r15, %r11
    jg      .L_d_tail
    vmovupd (%rsi,%rdx,8), %ymm3      /* C[j][l..l+3] */
    vmovupd (%rdi,%rdx,8), %ymm4      /* D[i][l..l+3] */
    /* D = beta*D + t*C */
    vmulpd  %ymm1, %ymm4, %ymm4       /* beta * D */
    vfmadd231pd %ymm2, %ymm3, %ymm4   /* ymm4 = ymm4 + ymm2*ymm3 */
    vmovupd %ymm4, (%rdi,%rdx,8)
    addq    $4, %rdx
    jmp     .L_d_inner
.L_d_tail:
    cmpq    %r15, %rdx
    jge     .L_d_inner_done
    vmovsd  (%rsi,%rdx,8), %xmm3      /* C[j][l] */
    vmovsd  (%rdi,%rdx,8), %xmm4      /* D[i][l] */
    vmulsd  %xmm1, %xmm4, %xmm4       /* beta * D */
    vfmadd231sd %xmm2, %xmm3, %xmm4   /* xmm4 += t*C */
    vmovsd  %xmm4, (%rdi,%rdx,8)
    incq    %rdx
    jmp     .L_d_tail
.L_d_inner_done:

    incq    %rcx
    jmp     .L_d_middle
.L_d_middle_done:

    incq    %rax
    jmp     .L_d_outer
.L_d_outer_done:

    /* Epilogue */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .section .note.GNU-stack,"",@progbits
