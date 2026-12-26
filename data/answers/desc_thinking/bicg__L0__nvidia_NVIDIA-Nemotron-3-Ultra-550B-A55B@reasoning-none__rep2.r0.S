.section .rodata
.align 32
zero_vec:
    .double 0.0, 0.0, 0.0, 0.0

.section .text
.global bicg
.type bicg, @function

bicg:
    /* Register mapping:
     * rdi = m
     * rsi = n
     * rdx = A
     * rcx = s
     * r8  = q
     * r9  = p
     * [rsp+8] = r
     */

    /* Prologue: save callee-saved registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r14        /* m */
    movq    %rsi, %r15        /* n */
    movq    %rdx, %r12        /* A */
    movq    %rcx, %r13        /* s */
    movq    %r8,  %rbx        /* q */
    movq    %r9,  %rbp        /* p */
    movq    56(%rsp), %rsi    /* r (after 6 pushes: 6*8=48, return addr 8 -> 56) */

    /* Broadcast zero to YMM registers */
    vmovapd zero_vec(%rip), %ymm8   /* zero vector for s initialization */
    vmovapd zero_vec(%rip), %ymm9   /* zero vector for q initialization */
    vmovapd zero_vec(%rip), %ymm10  /* accumulator for s[j:j+3] */
    vmovapd zero_vec(%rip), %ymm11  /* accumulator for q[i] */

    testq   %r14, %r14
    jle     .L_end_s_init

    /* Initialize s[0:m] = 0.0 */
    movq    %r13, %rdi        /* s */
    xorl    %eax, %eax
.L_s_init_loop:
    vmovapd %ymm8, (%rdi,%rax,8)
    addq    $4, %rax
    cmpq    %r14, %rax
    jl      .L_s_init_loop

.L_end_s_init:
    testq   %r15, %r15
    jle     .L_done

    xorq    %rdi, %rdi        /* i = 0 */

.L_outer_loop:
    /* Initialize q[i] = 0.0 (will store at end of inner loop) */
    vmovapd %ymm9, %ymm11

    /* Inner loop over j */
    movq    %r12, %rax        /* A base */
    leaq    (%rax,%rdi,8), %rax   /* A + i*m (but need *m) */
    /* Compute A_row = A + i*m*8 */
    imulq   %r14, %rdi, %rdx  /* i * m */
    leaq    (%r12,%rdx,8), %r8  /* A_row = A + i*m*8 */

    /* Load r[i] */
    vmovsd  (%rsi,%rdi,8), %xmm12
    vbroadcastsd %xmm12, %ymm12  /* Broadcast r[i] to all 4 lanes */

    xorq    %rcx, %rcx        /* j = 0 */
    testq   %r14, %r14
    jle     .L_store_q

.L_inner_loop:
    /* Prefetch next cache lines */
    prefetcht0 64(%r8,%rcx,8)
    prefetcht0 64(%rbp,%rcx,8)
    prefetcht0 64(%r13,%rcx,8)

    /* Load A[i,j:j+3] */
    vmovapd (%r8,%rcx,8), %ymm0

    /* Load p[j:j+3] */
    vmovapd (%rbp,%rcx,8), %ymm1

    /* Load s[j:j+3] */
    vmovapd (%r13,%rcx,8), %ymm2

    /* s[j:j+3] += r[i] * A[i,j:j+3] */
    vmulpd  %ymm0, %ymm12, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovapd %ymm2, (%r13,%rcx,8)

    /* q[i] += A[i,j:j+3] * p[j:j+3] */
    vmulpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm11, %ymm11

    addq    $4, %rcx
    cmpq    %r14, %rcx
    jl      .L_inner_loop

    /* Horizontal sum of ymm11 for q[i] */
    vhaddpd %ymm11, %ymm11, %ymm11
    vhaddpd %ymm11, %ymm11, %ymm11
    vmovsd  %xmm11, (%rbx,%rdi,8)

.L_store_q:
    incq    %rdi
    cmpq    %r15, %rdi
    jl      .L_outer_loop

.L_done:
    /* Epilogue: restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size bicg, .-bicg
