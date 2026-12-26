    .text
    .globl  bicg
    .type   bicg, @function

bicg:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    movq    %rdi, %r12        /* m */
    movq    %rsi, %r13        /* n */
    movq    %rdx, %rbx        /* A */
    movq    %rcx, %r14        /* s */
    movq    %r8,  %r15        /* q */
    movq    %r9,  %r9         /* p - keep in r9 */
    movq    40(%rsp), %rdi    /* r - stack offset for 6th arg */
    
    /* --- s = A^T * r --- */
    xorq    %r10, %r10        /* j = 0 */
.L_s_outer:
    cmpq    %r12, %r10
    jge     .L_s_done
    
    xorpd   %xmm0, %xmm0     /* sum = 0.0 */
    
    /* compute address of A[0][j] = A + j*8 */
    movq    %rbx, %rax
    movq    %r10, %rcx
    shlq    $3, %rcx
    addq    %rcx, %rax        /* rax = A + j*8 */
    
    /* compute address of r */
    movq    %rdi, %r11        /* r base */
    
    xorq    %rcx, %rcx        /* i = 0 */
.L_s_inner:
    cmpq    %r13, %rcx
    jge     .L_s_inner_done
    
    movsd   (%rax), %xmm1     /* A[i*m + j] */
    movsd   (%r11), %xmm2     /* r[i] */
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    
    /* advance to next row: add m*8 to A pointer */
    movq    %r12, %rdx
    shlq    $3, %rdx
    addq    %rdx, %rax
    addq    $8, %r11          /* advance r to next element */
    
    incq    %rcx
    jmp     .L_s_inner
.L_s_inner_done:
    
    /* store s[j] */
    movq    %r14, %rax
    movq    %r10, %rcx
    shlq    $3, %rcx
    addq    %rcx, %rax
    movsd   %xmm0, (%rax)
    
    incq    %r10
    jmp     .L_s_outer
.L_s_done:

    /* --- q = A * p --- */
    xorq    %rcx, %rcx        /* i = 0 */
.L_q_outer:
    cmpq    %r13, %rcx
    jge     .L_q_done
    
    /* compute address of A[i*m] = A + i*m*8 */
    movq    %rbx, %rax
    movq    %rcx, %rdx
    imulq   %r12, %rdx
    shlq    $3, %rdx
    addq    %rdx, %rax        /* rax = A + i*m*8 */
    
    vxorpd  %ymm0, %ymm0, %ymm0  /* accumulate in YMM0 */
    
    xorq    %rdx, %rdx        /* j = 0 */
    movq    %r12, %r8
    andq    $-4, %r8          /* vector count = m & ~3 */
    
.L_q_vec:
    cmpq    %r8, %rdx
    jge     .L_q_vec_done
    
    vmovupd (%rax,%rdx,8), %ymm1   /* A[i*m + j..j+3] */
    vmovupd (%r9,%rdx,8), %ymm2    /* p[j..j+3] */
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    
    addq    $4, %rdx
    jmp     .L_q_vec
.L_q_vec_done:
    
    /* scalar tail for remaining m % 4 elements */
    movq    %rdx, %r8
.L_q_tail:
    cmpq    %r12, %r8
    jge     .L_q_tail_done
    
    movsd   (%rax,%r8,8), %xmm1
    movsd   (%r9,%r8,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    
    incq    %r8
    jmp     .L_q_tail
.L_q_tail_done:
    
    /* horizontal add of YMM0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    /* now xmm0[0] = sum of all 4 lanes */
    
    /* store q[i] */
    movq    %r15, %rax
    movq    %rcx, %rdx
    shlq    $3, %rdx
    addq    %rdx, %rax
    movsd   %xmm0, (%rax)
    
    incq    %rcx
    jmp     .L_q_outer
.L_q_done:

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   bicg, .-bicg
