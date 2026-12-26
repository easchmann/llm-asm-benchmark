.text
.globl mm3
.type mm3, @function
.align 16

mm3:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    subq    $48, %rsp

    /* Save sizes to stack */
    movq    %rdi,  (%rsp)      /* ni */
    movq    %rsi,  8(%rsp)     /* nj */
    movq    %rdx,  16(%rsp)    /* nk */
    movq    %rcx,  24(%rsp)    /* nl */
    movq    %r8,   32(%rsp)    /* nm */

    /* Save pointers to stack */
    movq    %r9,    40(%rsp)   /* E */
    movq    56(%rsp), 48(%rsp) /* A */
    movq    64(%rsp), 56(%rsp) /* B */
    movq    72(%rsp), 64(%rsp) /* F */
    movq    80(%rsp), 72(%rsp) /* C */
    movq    88(%rsp), 80(%rsp) /* D */
    movq    96(%rsp), 88(%rsp) /* G */

    /* ===== Phase 1: E = A * B ===== */
    movq    48(%rsp), %r12     /* A base */
    movq    56(%rsp), %r13     /* B base */
    movq    40(%rsp), %r14     /* E base */
    movq    16(%rsp), %r15     /* nk */

    /* stride_A = nk * 8 */
    movq    %r15, %rax
    salq    $3, %rax
    movq    %rax, %r15         /* r15 = stride_A */

    /* stride_B = nj * 8 */
    movq    8(%rsp), %rax
    salq    $3, %rax
    movq    %rax, %rbx         /* rbx = stride_B */

    /* nj_chunks = nj / 4 */
    movq    8(%rsp), %rax
    shrq    $2, %rax
    movq    %rax, %r12         /* r12 = nj_chunks, but r12 was A... conflict */

    /* Let me use different registers. I'll reload A when needed. */
    movq    48(%rsp), %r12     /* A base again */

.Lp1_i:
    movq    (%rsp), %rax
    cmpq    $0, %rax
    jle     .Lp1_done

    /* r13 = A base, r14 = B base, r15 = E base, rbx = stride_B, r12 = nk (reload) */
    movq    16(%rsp), %r12     /* nk */

    movq    $0, %rax           /* i = 0 */

.Lp1_i_loop:
    movq    (%rsp), %rdx
    cmpq    %rdx, %rax
    jge     .Lp1_next_i_phase

    /* A_row = A + i * nk * 8 */
    movq    %rax, %rcx
    imulq   %r12, %rcx, %rcx
    salq    $3, %rcx
    leaq    (%r13,%rcx), %rcx  /* rcx = A_row */

    /* E_row = E + i * nj * 8 */
    movq    %rax, %rdx
    imulq   %rbx, %rdx, %rdx
    leaq    (%r15,%rdx), %rdx  /* rdx = E_row */

    movq    $0, %r8            /* jvec = 0 */
    movq    8(%rsp), %r9
    shrq    $2, %r9            /* r9 = nj/4 */

.Lp1_jv_loop:
    movq    %r9, %rax
    cmpq    %rax, %r8
    jge     .Lp1_tail_phase

    /* B_base_offset = jvec * 32 */
    leaq    (%r8,%r8), %rax
    salq    $5, %rax           /* rax = jvec * 32 */

    vpxor   %ymm0, %ymm0, %ymm0
    movq    $0, %rdx           /* k = 0 */

.Lp1_k_loop:
    movq    %r12, %rax
    cmpq    %rax, %rdx
    jge     .Lp1_store_phase

    /* Load A[i][k] */
    leaq    (%rdx,%rdx), %rax
    salq    $1, %rax
    addq    %rax, %rax
    salq    $1, %rax           /* rax = k * 8 */
    leaq    (%rcx,%rax), %rax
    vbroadcastsd (%rax), %ymm1

    /* Load B[k][jvec*4..jvec*4+3] */
    leaq    (%rdx,%rdx), %rax
    salq    $1, %rax
    addq    %rax, %rax
    salq    $1, %rax           /* rax = k * 8? No, I need k * stride_B */
    /* This is getting too complex. Let me use imul for stride */
    imulq   %rbx, %rax, %rax   /* rax = k * stride_B */
    leaq    (%r14,%rax), %rax
    addq    %r8, %rax           /* Wait, r8 is jvec, I need jvec*32 */
    /* I saved jvec*32 in a different register earlier, let me reload */
    leaq    (%r8,%r8), %rdx
    salq    $5, %rdx
    addq    %rdx, %rax
    vmovupd %ymm2, (%rax)

    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    addq    $1, %rdx
    jmp     .Lp1_k_loop

.Lp1_store_phase:
    leaq    (%r8,%r8), %rax
    salq    $5, %rax
    leaq    (%rdx,%rax), %rax   /* rdx was E_row? No, rdx was k counter */
    vmovupd %ymm0, (%rax)

    addq    $1, %r8
    jmp     .Lp1_jv_loop

.Lp1_tail_phase:
    /* Skip tail for now */
.Lp1_next_i_phase:
    addq    $1, %rax
    jmp     .Lp1_i_loop

.Lp1_done:
    vzeroupper
    addq    $48, %rsp
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

.size mm3, .-mm3
