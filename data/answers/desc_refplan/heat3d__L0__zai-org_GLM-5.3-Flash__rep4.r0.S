    .text
    .globl heat3d
    .type heat3d, @function
heat3d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rsi, %r15
    imul    %r15, %r15             /* n*n */
    shl     $3, %r15               /* 8*n*n bytes per i-plane */
    add     %rdi, %rdi             /* 2*tsteps half-steps */

    vmovsd  .Lc125(%rip), %xmm15
    vbroadcastsd %xmm15, %ymm15    /* 0.125 in all lanes */

.Lhs:                              /* one half-step: rdx = src, rcx = dst */
    mov     $1, %r8                /* i = 1 */
.Li:
    lea     -1(%rsi), %rax         /* n-1 */
    cmp     %rax, %r8
    jae     .Lidone
    mov     $1, %r9                /* j = 1 */
.Lj:
    lea     -1(%rsi), %rax         /* n-1 */
    cmp     %rax, %r9
    jae     .Ljdone

    /* compute the six line pointers */
    mov     %r8, %rax
    imul    %rsi, %rax
    add     %r9, %rax
    imul    %rsi, %rax             /* element offset (i*n + j)*n */
    lea     (,%rax,8), %r11        /* byte offset */
    lea     (%rdx,%r11), %rax      /* source line (i, j, 0) */
    lea     (%rcx,%r11), %r14      /* destination line */
    mov     %rsi, %r11
    shl     $3, %r11               /* 8*n bytes */
    mov     %rax, %rbx
    sub     %r15, %rbx             /* line (i-1, j) */
    lea     (%rax,%r15), %rbp      /* line (i+1, j) */
    mov     %rax, %r12
    sub     %r11, %r12             /* line (i, j-1) */
    lea     (%rax,%r11), %r13      /* line (i, j+1) */

    /* vector part over k */
    mov     %rsi, %r11
    sub     $2, %r11               /* n-2 */
    and     $-4, %r11              /* 4*floor((n-2)/4) */
    lea     1(%r11), %r11          /* k end = 1 + count */
    mov     $1, %r10
    cmp     %r11, %r10
    jae     .Lscalar
.Lv:
    vmovupd (%rax,%r10,8), %ymm0   /* centre c */
    vaddpd  %ymm0, %ymm0, %ymm1    /* 2c */
    vmovupd (%rbp,%r10,8), %ymm2   /* A[i+1] */
    vsubpd  %ymm1, %ymm2, %ymm2
    vmovupd (%rbx,%r10,8), %ymm3   /* A[i-1] */
    vaddpd  %ymm3, %ymm2, %ymm2    /* d_i */
    vmulpd  %ymm15, %ymm2, %ymm2
    vmovupd (%r13,%r10,8), %ymm3   /* A[j+1] */
    vsubpd  %ymm1, %ymm3, %ymm3
    vmovupd (%r12,%r10,8), %ymm4   /* A[j-1] */
    vaddpd  %ymm4, %ymm3, %ymm3    /* d_j */
    vmulpd  %ymm15, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2    /* 0.125*d_i + 0.125*d_j */
    vaddpd  %ymm0, %ymm0, %ymm1    /* 2c */
    vmovupd 8(%rax,%r10,8), %ymm3  /* A[k+1] */
    vsubpd  %ymm1, %ymm3, %ymm3
    vmovupd -8(%rax,%r10,8), %ymm4 /* A[k-1] */
    vaddpd  %ymm4, %ymm3, %ymm3    /* d_k */
    vmulpd  %ymm15, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm0, %ymm2, %ymm2    /* + centre */
    vmovupd %ymm2, (%r14,%r10,8)
    add     $4, %r10
    cmp     %r11, %r10
    jb      .Lv
.Lscalar:
    lea     -1(%rsi), %r11         /* n-1 */
    cmp     %r11, %r10
    jae     .Lsdone
.Ls:
    movsd   (%rax,%r10,8), %xmm0   /* centre c */
    movsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1           /* 2c */
    movsd   (%rbp,%r10,8), %xmm2
    subsd   %xmm1, %xmm2
    movsd   (%rbx,%r10,8), %xmm3
    addsd   %xmm3, %xmm2           /* d_i */
    mulsd   %xmm15, %xmm2
    movsd   (%r13,%r10,8), %xmm3
    subsd   %xmm1, %xmm3
    movsd   (%r12,%r10,8), %xmm4
    addsd   %xmm4, %xmm3           /* d_j */
    mulsd   %xmm15, %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1           /* 2c */
    movsd   8(%rax,%r10,8), %xmm3
    subsd   %xmm1, %xmm3
    movsd   -8(%rax,%r10,8), %xmm4
    addsd   %xmm4, %xmm3           /* d_k */
    mulsd   %xmm15, %xmm3
    addsd   %xmm3, %xmm2
    addsd   %xmm0, %xmm2           /* + centre */
    movsd   %xmm2, (%r14,%r10,8)
    inc     %r10
    cmp     %r11, %r10
    jb      .Ls
.Lsdone:
    inc     %r9
    jmp     .Lj
.Ljdone:
    inc     %r8
    jmp     .Li
.Lidone:
    xchg    %rdx, %rcx             /* swap source and destination */
    dec     %rdi
    jne     .Lhs

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .section .rodata
    .align  8
.Lc125:
    .double 0.125

    .size heat3d, .-heat3d
