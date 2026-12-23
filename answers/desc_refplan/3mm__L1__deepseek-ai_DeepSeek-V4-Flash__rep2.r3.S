.globl mm3
.text

mm3:
    /* Save callee-saved registers */
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    /* Save original arguments we need */
    movq %rdi, %r10    /* ni */
    movq %rsi, %r11    /* nj */
    movq %rdx, %r12    /* nk */
    movq %rcx, %r13    /* nl */
    movq %r8, %rbp     /* nm */
    
    /* Load stack args: after 6 pushes, stack args are at 48,56,64,72,80,88(%rsp) */
    movq 48(%rsp), %rax    /* A */
    movq %rax, %r14        /* keep A in r14 */
    movq 56(%rsp), %rax    /* B */
    movq %rax, %r15        /* keep B in r15 */
    movq 64(%rsp), %rax    /* F */
    movq %rax, %rbx        /* keep F in rbx */
    movq 72(%rsp), %rax    /* C */
    movq %rax, %r8         /* keep C in r8 */
    movq 80(%rsp), %rax    /* D */
    movq %rax, %r9         /* keep D in r9 */
    movq 88(%rsp), %rax    /* G */
    pushq %rax             /* save G on stack */
    
    /* --- Product 1: E = A * B, ni x nj = ni x nk * nk x nj --- */
    /* r10=ni, r11=nj, r12=nk, E=rsi? No, E is on stack at 40(%rsp) */
    /* Actually E is at 40(%rsp), but we can find it */
    movq 40(%rsp), %rax    /* E */
    pushq %r10             /* save ni for later */
    pushq %r11             /* save nj for later */
    pushq %r12             /* save nk for later */
    pushq %r13             /* save nl for later */
    pushq %rbp             /* save nm for later */
    
    /* Product 1: E[i][j] = sum_k A[i][k]*B[k][j] */
    /* r10=ni, r11=nj, r12=nk, r14=A, r15=B, E is at offset 40+40=80? */
    /* Let's use proper offsets: after 6 pushes + 1 push for G = 7 pushes, 
       stack has G at 0(%rsp), then saved dims... */
    
    /* Recompute: after 6 callee-saved pushes, original args at 48-88(%rsp)
       Then we pushed G (1 more), then 5 more pushes (ni,nj,nk,nl,nm) 
       Total 12 pushes after entry. 
       Original args now at: 48+56=104,112,120,128,136,144 */
    
    /* Actually let's simplify by saving G in a register we can spare later */
    popq %r13             /* restore nl before we mess up */
    movq %r9, %r12        /* keep D in r12 */
    
    /* E is at 40(%rsp) originally, but after 6 pushes it's at 88(%rsp) */
    movq 88(%rsp), %rax   /* E */
    pushq %rax            /* save E */
    
    /* Now stack: E at 0, G at 8, then saved ni,nj,nk,nl,nm at 16-48 */
    /* Original args now at: 48+48=96,104,112,120,128,136 */
    
    /* Product 1: E = A*B, ni x nj */
    movq 16(%rsp), %rax   /* ni */
    movq %rax, %rdi
    movq 24(%rsp), %rax   /* nj */
    movq %rax, %rsi
    movq 32(%rsp), %rax   /* nk */
    movq %rax, %rdx
    
    movq %r14, %rax       /* A */
    movq %r15, %rcx       /* B */
    movq 0(%rsp), %r8     /* E */
    
    /* Loop: for i in 0..ni-1 */
    xorl %r9d, %r9d       /* i = 0 */
.L1_i:
    cmpq %rdi, %r9        /* i < ni? */
    jge .L1_done
    
    /* zero row i of E: E + i*nj*8 */
    movq %rsi, %r10       /* nj */
    movq %r9, %rax
    imulq %r10, %rax
    leaq (%r8,%rax,8), %r11  /* row i of E */
    
    xorl %r12d, %r12d     /* j = 0 */
.L1_zero:
    cmpq %r10, %r12
    jge .L1_zero_done
    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r12,8)
    addq $4, %r12
    jmp .L1_zero
.L1_zero_done:
    /* handle tail if nj not multiple of 4 */
    movq %r10, %r13
    andq $-4, %r13        /* r13 = nj & ~3 */
.L1_zero_tail:
    cmpq %r10, %r13
    jge .L1_zero_tail_done
    vxorpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%r11,%r13,8)
    incq %r13
    jmp .L1_zero_tail
.L1_zero_tail_done:
    
    /* k loop */
    xorl %r13d, %r13d     /* k = 0 */
.L1_k:
    cmpq %rdx, %r13       /* k < nk? */
    jge .L1_k_done
    
    /* a_ik = A[i*nk + k] */
    movq %r9, %rax
    imulq %rdx, %rax
    addq %r13, %rax
    leaq (%rax,%rax,8), %rax   /* *8 */
    movq %rax, %r12
    movq %r14, %rax
    addq %r12, %rax
    vbroadcastsd (%rax), %ymm0  /* broadcast A[i][k] */
    
    /* b_row = B + k*nj */
    movq %r13, %rax
    imulq %r10, %rax
    leaq (%r15,%rax,8), %r12    /* row k of B */
    
    /* update E[i][j] += a_ik * B[k][j] */
    xorl %ebp, %ebp       /* j = 0 */
.L1_jvec:
    cmpq %r10, %rbp
    jge .L1_jvec_done
    vmovupd (%r12,%rbp,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%r11,%rbp,8), %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r11,%rbp,8)
    addq $4, %rbp
    jmp .L1_jvec
.L1_jvec_done:
.L1_jsc:
    cmpq %r10, %rbp
    jge .L1_jsc_done
    movsd (%r12,%rbp,8), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%r11,%rbp,8), %xmm1
    movsd %xmm1, (%r11,%rbp,8)
    incq %rbp
    jmp .L1_jsc
.L1_jsc_done:
    
    incq %r13
    jmp .L1_k
.L1_k_done:
    incq %r9
    jmp .L1_i
.L1_done:
    
    /* --- Product 2: F = C * D, nj x nl = nj x nm * nm x nl --- */
    movq 48(%rsp), %rax   /* nm */
    movq %rax, %rdx
    movq 40(%rsp), %rax   /* nl */
    movq %rax, %rsi
    movq 24(%rsp), %rax   /* nj */
    movq %rax, %rdi
    
    movq %r8, %r14        /* C */
    movq %r12, %r15       /* D */
    movq %rbx, %r8        /* F */
    
    /* Loop: for i in 0..nj-1 */
    xorl %r9d, %r9d
.L2_i:
    cmpq %rdi, %r9
    jge .L2_done
    
    movq %rsi, %r10       /* nl */
    movq %r9, %rax
    imulq %r10, %rax
    leaq (%r8,%rax,8), %r11  /* row i of F */
    
    /* zero row */
    xorl %r12d, %r12d
.L2_zero:
    cmpq %r10, %r12
    jge .L2_zero_done
    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r12,8)
    addq $4, %r12
    jmp .L2_zero
.L2_zero_done:
    movq %r10, %r13
    andq $-4, %r13
.L2_zero_tail:
    cmpq %r10, %r13
    jge .L2_zero_tail_done
    vxorpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%r11,%r13,8)
    incq %r13
    jmp .L2_zero_tail
.L2_zero_tail_done:
    
    /* k loop */
    xorl %r13d, %r13d
.L2_k:
    cmpq %rdx, %r13
    jge .L2_k_done
    
    /* c_ik = C[i*nm + k] */
    movq %r9, %rax
    imulq %rdx, %rax
    addq %r13, %rax
    leaq (%rax,%rax,8), %rax
    movq %rax, %r12
    movq %r14, %rax
    addq %r12, %rax
    vbroadcastsd (%rax), %ymm0
    
    /* d_row = D + k*nl */
    movq %r13, %rax
    imulq %r10, %rax
    leaq (%r15,%rax,8), %r12
    
    xorl %ebp, %ebp
.L2_jvec:
    cmpq %r10, %rbp
    jge .L2_jvec_done
    vmovupd (%r12,%rbp,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%r11,%rbp,8), %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r11,%rbp,8)
    addq $4, %rbp
    jmp .L2_jvec
.L2_jvec_done:
.L2_jsc:
    cmpq %r10, %rbp
    jge .L2_jsc_done
    movsd (%r12,%rbp,8), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%r11,%rbp,8), %xmm1
    movsd %xmm1, (%r11,%rbp,8)
    incq %rbp
    jmp .L2_jsc
.L2_jsc_done:
    
    incq %r13
    jmp .L2_k
.L2_k_done:
    incq %r9
    jmp .L2_i
.L2_done:
    
    /* --- Product 3: G = E * F, ni x nl = ni x nj * nj x nl --- */
    /* Restore pointers */
    movq 0(%rsp), %rax    /* E */
    movq %rax, %r14
    movq %rbx, %r15       /* F */
    movq 8(%rsp), %rax    /* G */
    movq %rax, %r8
    
    movq 16(%rsp), %rdi   /* ni */
    movq 24(%rsp), %rsi   /* nj */
    movq 40(%rsp), %rdx   /* nl */
    
    xorl %r9d, %r9d
.L3_i:
    cmpq %rdi, %r9
    jge .L3_done
    
    movq %rdx, %r10       /* nl */
    movq %r9, %rax
    imulq %r10, %rax
    leaq (%r8,%rax,8), %r11  /* row i of G */
    
    /* zero */
    xorl %r12d, %r12d
.L3_zero:
    cmpq %r10, %r12
    jge .L3_zero_done
    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r12,8)
    addq $4, %r12
    jmp .L3_zero
.L3_zero_done:
    movq %r10, %r13
    andq $-4, %r13
.L3_zero_tail:
    cmpq %r10, %r13
    jge .L3_zero_tail_done
    vxorpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%r11,%r13,8)
    incq %r13
    jmp .L3_zero_tail
.L3_zero_tail_done:
    
    /* k loop over nj */
    xorl %r13d, %r13d
.L3_k:
    cmpq %rsi, %r13
    jge .L3_k_done
    
    /* e_ik = E[i*nj + k] */
    movq %r9, %rax
    imulq %rsi, %rax
    addq %r13, %rax
    leaq (%rax,%rax,8), %rax
    movq %rax, %r12
    movq %r14, %rax
    addq %r12, %rax
    vbroadcastsd (%rax), %ymm0
    
    /* f_row = F + k*nl */
    movq %r13, %rax
    imulq %r10, %rax
    leaq (%r15,%rax,8), %r12
    
    xorl %ebp, %ebp
.L3_jvec:
    cmpq %r10, %rbp
    jge .L3_jvec_done
    vmovupd (%r12,%rbp,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%r11,%rbp,8), %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r11,%rbp,8)
    addq $4, %rbp
    jmp .L3_jvec
.L3_jvec_done:
.L3_jsc:
    cmpq %r10, %rbp
    jge .L3_jsc_done
    movsd (%r12,%rbp,8), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%r11,%rbp,8), %xmm1
    movsd %xmm1, (%r11,%rbp,8)
    incq %rbp
    jmp .L3_jsc
.L3_jsc_done:
    
    incq %r13
    jmp .L3_k
.L3_k_done:
    incq %r9
    jmp .L3_i
.L3_done:
    
    /* cleanup */
    addq $48, %rsp   /* remove saved dims and E/G */
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
