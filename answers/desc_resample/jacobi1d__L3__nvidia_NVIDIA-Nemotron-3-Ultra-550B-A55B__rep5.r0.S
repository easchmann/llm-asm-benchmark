.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    /* Prologue: save callee-saved registers (6 pushes = 48 bytes, 16-byte aligned) */
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* Arguments (System V AMD64 ABI):
     *   RDI = tsteps
     *   RSI = n
     *   RDX = A
     *   RCX = B
     */
    mov     %rdi, %rbx        /* RBX = tsteps (loop counter) */
    mov     %rsi, %r12        /* R12 = n */
    mov     %rdx, %r13        /* R13 = A base pointer */
    mov     %rcx, %r14        /* R14 = B base pointer */

    /* Broadcast 1.0/3.0 to YMM15 (all 4 lanes) */
    vbroadcastsd .LC_one_third(%rip), %ymm15

    /* Precompute loop limits (byte offsets) */
    /* Vector limit: (n - 5) * 8. If n <= 5, set to -1 to skip vector loop. */
    mov     %r12, %rax
    sub     $5, %rax
    jle     .L_no_vec_limit
    shl     $3, %rax          /* * 8 */
    mov     %rax, %r15        /* R15 = vector loop limit offset */
    jmp     .L_vec_limit_done
.L_no_vec_limit:
    mov     $-1, %r15         /* Signed compare will skip vector loop */
.L_vec_limit_done:

    /* Scalar limit: (n - 2) * 8 (always >= 8 since n >= 3) */
    mov     %r12, %rax
    sub     $2, %rax
    shl     $3, %rax
    mov     %rax, %r10        /* R10 = scalar loop limit offset */

.L_outer_loop:
    /* ------------------------------------------------------------
     * Step 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3  for i = 1..n-2
     * Src = R13 (A), Dst = R14 (B)
     * ------------------------------------------------------------ */
    mov     $8, %rsi          /* Start offset = 8 (index 1) */
    cmp     %r15, %rsi
    jg      .L_step1_scalar   /* Skip vector loop if limit < 8 */

.L_step1_vec:
    vmovupd (%r13,%rsi,-8), %ymm0   /* A[i-1 .. i+2] */
    vmovupd (%r13,%rsi), %ymm1      /* A[i   .. i+3] */
    vmovupd (%r13,%rsi,8), %ymm2    /* A[i+1 .. i+4] */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r14,%rsi)      /* Store B[i .. i+3] */
    add     $32, %rsi               /* Advance by 4 elements (32 bytes) */
    cmp     %r15, %rsi
    jle     .L_step1_vec

.L_step1_scalar:
    cmp     %r10, %rsi
    jg      .L_step1_done
.L_step1_scalar_loop:
    vmovsd  (%r13,%rsi,-8), %xmm0   /* A[i-1] */
    vaddsd  (%r13,%rsi), %xmm0, %xmm0  /* + A[i] */
    vaddsd  (%r13,%rsi,8), %xmm0, %xmm0 /* + A[i+1] */
    vmulsd  %xmm15, %xmm0, %xmm0    /* * 1/3 */
    vmovsd  %xmm0, (%r14,%rsi)      /* B[i] */
    add     $8, %rsi
    cmp     %r10, %rsi
    jle     .L_step1_scalar_loop
.L_step1_done:

    /* ------------------------------------------------------------
     * Step 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3  for i = 1..n-2
     * Src = R14 (B), Dst = R13 (A)
     * ------------------------------------------------------------ */
    mov     $8, %rsi
    cmp     %r15, %rsi
    jg      .L_step2_scalar

.L_step2_vec:
    vmovupd (%r14,%rsi,-8), %ymm0   /* B[i-1 .. i+2] */
    vmovupd (%r14,%rsi), %ymm1      /* B[i   .. i+3] */
    vmovupd (%r14,%rsi,8), %ymm2    /* B[i+1 .. i+4] */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%rsi)      /* Store A[i .. i+3] */
    add     $32, %rsi
    cmp     %r15, %rsi
    jle     .L_step2_vec

.L_step2_scalar:
    cmp     %r10, %rsi
    jg      .L_step2_done
.L_step2_scalar_loop:
    vmovsd  (%r14,%rsi,-8), %xmm0   /* B[i-1] */
    vaddsd  (%r14,%rsi), %xmm0, %xmm0  /* + B[i] */
    vaddsd  (%r14,%rsi,8), %xmm0, %xmm0 /* + B[i+1] */
    vmulsd  %xmm15, %xmm0, %xmm0    /* * 1/3 */
    vmovsd  %xmm0, (%r13,%rsi)      /* A[i] */
    add     $8, %rsi
    cmp     %r10, %rsi
    jle     .L_step2_scalar_loop
.L_step2_done:

    /* Decrement tsteps and loop */
    dec     %rbx
    jnz     .L_outer_loop

    /* Epilogue: restore registers */
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.size jacobi1d, .-jacobi1d

.section .rodata
.align 8
.LC_one_third:
    .double 0.33333333333333331   /* 1.0/3.0 */
