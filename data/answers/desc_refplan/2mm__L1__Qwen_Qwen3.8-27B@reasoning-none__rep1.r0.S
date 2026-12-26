    .text
    .globl mm2
    .type  mm2, @function

mm2:
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx
    subq    $16, %rsp

    movsd   %xmm0, 96(%rsp)
    movsd   %xmm1, 104(%rsp)
    movq    64(%rsp), %r10
    movq    72(%rsp), %r11
    movq    80(%rsp), %r12

    movq    %rdi, %r13
    movq    %rsi, %r14
    movq    %rdx, %r15
    movq    %rcx, %r11     /* r11 = nl (was C, now nl; C saved separately) */
    /* Wait, r11 = C and nl. Conflict. Let me save C elsewhere. */
    movq    %rcx, %r11     /* r11 = nl */
    /* C pointer: save to stack */
    movq    72(%rsp), %rax
    movq    %rax, 112(%rsp)   /* save C ptr */
    /* r11 = nl, but we lost C. Reload when needed. */
    
    /* Strides */
    movq    %r15, %rax
    shlq    $3, %rax
    movq    %rax, 120(%rsp)   /* stride_A */
    movq    %r14, %rax
    shlq    $3, %rax
    movq    %rax, 128(%rsp)   /* stride_tmp_B */
    movq    %r11, %rax
    shlq    $3, %rax
    movq    %rax, 136(%rsp)   /* stride_C_D */

    vpxor   %ymm4, %ymm4

    /* Phase 1 */
    movsd   96(%rsp), %xmm0
    vmovddup %xmm0, %ymm0

    movq    $0, %rax
.Lp1_i:
    cmpq    %r13, %rax
    jge     .Lp1_end
    /* i = rax */
    movq    120(%rsp), %rcx
    imulq   %rax, %rcx
    addq    %r9, %rcx           /* A_row */
    movq    128(%rsp), %rdx
    imulq   %rax, %rdx
    addq    %r8, %rdx           /* tmp_row */
    
    /* Zero tmp row */
    movq    %rdx, %rsi
    movq    %r14, %rbp
    andq    $-4, %rbp
    shrq    $2, %rbp
.Lz1:
    testq   %rbp, %rbp
    jle     .Lz1d
    vmovdqa %ymm4, 0(%rsi)
    addq    $32, %rsi
    decq    %rbp
    jmp     .Lz1
.Lz1d:
    movq    %r14, %rbp
    andq    $3, %rbp
.Lz2:
    testq   %rbp, %rbp
    jle     .Lz2d
    movq    $0, 0(%rsi)
    addq    $8, %rsi
    decq    %rbp
    jmp     .Lz2
.Lz2d:

    /* K loop */
    movq    $0, %rbp
.Lp1_k:
    cmpq    %r15, %rbp
    jge     .Lp1_i_next
    movsd   0(%rcx), %xmm1
    vmulpd  %xmm1, %ymm0, %ymm1
    movq    128(%rsp), %rax
    imulq   %rbp, %rax
    addq    %r10, %rax          /* B_row */
    movq    %rax, %rsi
    movq    %rdx, %rbx
    movq    %r14, %rax
    andq    $-4, %rax
    shrq    $2, %rax
.La1:
    testq   %rax, %rax
    jle     .La1d
    vmulpd  (%rsi), %ymm1, %ymm2
    vaddpd  %ymm2, 0(%rbx), 0(%rbx)
    addq    $32, %rsi
    addq    $32, %rbx
    decq    %rax
    jmp     .La1
.La1d:
    movq    %r14, %rax
    andq    $3, %rax
.La2:
    testq   %rax, %rax
    jle     .La2d
    movsd   (%rsi), %xmm2
    vmulpd  %xmm2, %ymm1, %xmm2
    vaddsd  %xmm2, 0(%rbx), 0(%rbx)
    addq    $8, %rsi
    addq    $8, %rbx
    decq    %rax
    jmp     .La2
.La2d:
    addq    $8, %rcx
    incq    %rbp
    jmp     .Lp1_k
.Lp1_i_next:
    incq    %rax
    jmp     .Lp1_i
.Lp1_end:

    /* Phase 2 */
    movsd   104(%rsp), %xmm1
    vmovddup %xmm1, %ymm1
    movq    112(%rsp), %r11    /* C ptr */

    movq    $0, %rax
.Lp2_i:
    cmpq    %r13, %rax
    jge     .Lp2_end
    movq    128(%rsp), %rcx
    imulq   %rax, %rcx
    addq    %r8, %rcx           /* tmp_row */
    movq    136(%rsp), %rdx
    imulq   %rax, %rdx
    addq    %r12, %rdx          /* D_row */

    /* Scale D by beta */
    movq    %rdx, %rsi
    movq    %r11, %rbp
    andq    $-4, %rbp
    shrq    $2, %rbp
.Ls1:
    testq   %rbp, %rbp
    jle     .Ls1d
    vmulpd  0(%rsi), %ymm1, 0(%rsi)
    addq    $32, %rsi
    decq    %rbp
    jmp     .Ls1
.Ls1d:
    movq    %r11, %rbp
    andq    $3, %rbp
.Ls2:
    testq   %rbp, %rbp
    jle     .Ls2d
    vmulpd  0(%rsi), %ymm1, 0(%rsi)
    addq    $8, %rsi
    decq    %rbp
    jmp     .Ls2
.Ls2d:

    /* J loop: for j = 0..nj-1 */
    movq    $0, %rbp
.Lp2_j:
    cmpq    %r14, %rbp
    jge     .Lp2_i_next
    /* j = rbp */
    /* s = tmp[i][j] */
    /* tmp[i][j] = rcx + j*8 */
    leaq    (%rcx, %rbp, 8), %rsi
    movsd   0(%rsi), %xmm2
    vmovddup %xmm2, %ymm2

    /* C_row = C + j * stride_C */
    movq    136(%rsp), %rax
    imulq   %rbp, %rax
    addq    %r11, %rax          /* C_row, r11 = C ptr? No, r11 = nl. C ptr was saved to 112(%rsp) */
    movq    112(%rsp), %r11
    addq    %rax, %r11          /* r11 = C_row */
    movq    %r11, %rsi
    movq    %rdx, %rbx
    movq    %r11, %rax         /* nl in r11? No. nl was saved where? */
    /* nl = r11 originally but I overwrote. Let me use 136(%rsp)/8 = nl */
    movq    136(%rsp), %rax
    shrq    $3, %rax            /* rax = nl */
    andq    $-4, %rax
    shrq    $2, %rax
.Lb1:
    testq   %rax, %rax
    jle     .Lb1d
    vmulpd  (%rsi), %ymm2, %ymm3
    vaddpd  %ymm3, 0(%rbx), 0(%rbx)
    addq    $32, %rsi
    addq    $32, %rbx
    decq    %rax
    jmp     .Lb1
.Lb1d:
    movq    136(%rsp), %rax
    shrq    $3, %rax
    andq    $3, %rax
.Lb2:
    testq   %rax, %rax
    jle     .Lb2d
    movsd   (%rsi), %xmm3
    vmulpd  %xmm3, %ymm2, %xmm3
    vaddsd  %xmm3, 0(%rbx), 0(%rbx)
    addq    $8, %rsi
    addq    $8, %rbx
    decq    %rax
    jmp     .Lb2
.Lb2d:
    incq    %rbp
    jmp     .Lp2_j
.Lp2_i_next:
    incq    %rax
    jmp     .Lp2_i
.Lp2_end:

    vzeroupper
    addq    $16, %rsp
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .size  mm2, .-mm2
