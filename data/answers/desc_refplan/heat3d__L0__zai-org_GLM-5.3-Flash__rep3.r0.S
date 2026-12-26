/*
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * 5-point (7-point stencil) 3D heat equation, tsteps full time steps,
 * each full step consisting of two half-steps: A -> B, then B -> A.
 *
 * GNU assembler, AT&T syntax, System V AMD64 ABI.
 * Uses AVX (256-bit) for the vector part and SSE/AVX scalar ops
 * for the k-tail.
 */

    .text
    .globl  heat3d
    .type   heat3d, @function

heat3d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* rdi = 2 * tsteps half-steps */
    add     %rdi, %rdi

    /* r15 = 8 * n * n : byte size of one i-plane */
    mov     %rsi, %rax
    imul    %rsi, %rax
    shl     $3, %rax
    mov     %rax, %r15

    /* ymm15 = 0.125 broadcast */
    vbroadcastsd const_eighth(%rip), %ymm15

    /*
     * Register map inside the loops:
     *   rsi = n, rdx = source base, rcx = destination base
     *   rdi = remaining half-steps
     *   r8  = i, r9 = j, r10 = 8-byte element index k
     *   r11 = source line (i, j, 0)      r14 = destination line (i, j, 0)
     *   rbx = source line (i-1, j)       rbp = source line (i+1, j)
     *   r12 = source line (i, j-1)       r13 = source line (i, j+1)
     *   rax = scratch
     */
half_loop:
    mov     $1, %r8
i_loop:
    lea     -1(%rsi), %rax             /* i < n-1 ? */
    cmp     %rax, %r8
    jge     i_end
    mov     $1, %r9
j_loop:
    lea     -1(%rsi), %rax             /* j < n-1 ? */
    cmp     %rax, %r9
    jge     j_end

    /* compute the six line pointers for (i, j) */
    mov     %r8, %rax
    imul    %rsi, %rax                 /* i * n */
    add     %r9, %rax                  /* i*n + j */
    imul    %rsi, %rax                 /* (i*n + j) * n : element offset of line start */
    mov     %rax, %r11
    shl     $3, %r11
    add     %rdx, %r11                 /* src (i, j, 0) */
    mov     %rax, %r14
    shl     $3, %r14
    add     %rcx, %r14                 /* dst (i, j, 0) */
    mov     %r11, %rbx
    sub     %r15, %rbx                 /* src (i-1, j) */
    mov     %r11, %rbp
    add     %r15, %rbp                 /* src (i+1, j) */
    mov     %rsi, %rax
    shl     $3, %rax                   /* 8 * n */
    mov     %r11, %r12
    sub     %rax, %r12                 /* src (i, j-1) */
    mov     %r11, %r13
    add     %rax, %r13                 /* src (i, j+1) */

    /* vector limit: 1 + ((n-2) & ~3) */
    mov     %rsi, %rax
    sub     $2, %rax
    and     $-4, %rax
    inc     %rax
    mov     $1, %r10
kv_loop:
    cmp     %rax, %r10
    jge     kv_end
    /*
     * ymm0 = 0.125 * ((A[i+1] - 2c) + A[i-1])
     * ymm1 = 0.125 * ((A[j+1] - 2c) + A[j-1])
     * ymm2 = 0.125 * ((A[k+1] - 2c) + A[k-1])
     * out  = ((ymm0 + ymm1) + ymm2) + c
     */
    vmovupd (%rbp,%r10,8), %ymm0        /* A(i+1, j, k)   */
    vmovupd (%r11,%r10,8), %ymm4        /* c              */
    vmovupd (%rbx,%r10,8), %ymm2        /* A(i-1, j, k)   */
    vaddpd  %ymm4, %ymm4, %ymm3         /* 2c             */
    vsubpd  %ymm3, %ymm0, %ymm0         /* A(i+1) - 2c    */
    vaddpd  %ymm2, %ymm0, %ymm0         /* + A(i-1)       */
    vmulpd  %ymm15, %ymm0, %ymm0        /* 0.125 * d_i    */

    vmovupd (%r13,%r10,8), %ymm1        /* A(i, j+1, k)   */
    vmovupd (%r12,%r10,8), %ymm2        /* A(i, j-1, k)   */
    vsubpd  %ymm3, %ymm1, %ymm1         /* A(j+1) - 2c    */
    vaddpd  %ymm2, %ymm1, %ymm1         /* + A(j-1)       */
    vmulpd  %ymm15, %ymm1, %ymm1        /* 0.125 * d_j    */
    vaddpd  %ymm1, %ymm0, %ymm0         /* accumulate     */

    vmovupd 8(%r11,%r10,8), %ymm1       /* A(i, j, k+1)   */
    vmovupd -8(%r11,%r10,8), %ymm2      /* A(i, j, k-1)   */
    vsubpd  %ymm3, %ymm1, %ymm1         /* A(k+1) - 2c    */
    vaddpd  %ymm2, %ymm1, %ymm1         /* + A(k-1)       */
    vmulpd  %ymm15, %ymm1, %ymm1        /* 0.125 * d_k    */
    vaddpd  %ymm0, %ymm1, %ymm1         /* accumulate     */
    vaddpd  %ymm4, %ymm1, %ymm1         /* + c            */
    vmovupd %ymm1, (%r14,%r10,8)

    add     $4, %r10
    jmp     kv_loop
kv_end:
    /* scalar tail: k < n-1 */
    lea     -1(%rsi), %rax
ks_loop:
    cmp     %rax, %r10
    jge     ks_end
    vmovsd  (%rbp,%r10,8), %xmm0        /* A(i+1, j, k)   */
    vmovsd  (%r11,%r10,8), %xmm4        /* c              */
    vaddsd  %xmm4, %xmm4, %xmm3         /* 2c             */
    vsubsd  %xmm3, %xmm0, %xmm0         /* A(i+1) - 2c    */
    vaddsd  (%rbx,%r10,8), %xmm0, %xmm0 /* + A(i-1)       */
    vmulsd  %xmm15, %xmm0, %xmm0        /* 0.125 * d_i    */

    vmovsd  (%r13,%r10,8), %xmm1        /* A(i, j+1, k)   */
    vsubsd  %xmm3, %xmm1, %xmm1         /* A(j+1) - 2c    */
    vaddsd  (%r12,%r10,8), %xmm1, %xmm1 /* + A(j-1)       */
    vmulsd  %xmm15, %xmm1, %xmm1        /* 0.125 * d_j    */
    vaddsd  %xmm1, %xmm0, %xmm0         /* accumulate     */

    vmovsd  8(%r11,%r10,8), %xmm1       /* A(i, j, k+1)   */
    vsubsd  %xmm3, %xmm1, %xmm1         /* A(k+1) - 2c    */
    vaddsd  -8(%r11,%r10,8), %xmm1, %xmm1 /* + A(k-1)     */
    vmulsd  %xmm15, %xmm1, %xmm1        /* 0.125 * d_k    */
    vaddsd  %xmm0, %xmm1, %xmm1         /* accumulate     */
    vaddsd  %xmm4, %xmm1, %xmm1         /* + c            */
    vmovsd  %xmm1, (%r14,%r10,8)

    inc     %r10
    jmp     ks_loop
ks_end:
    inc     %r9
    jmp     j_loop
j_end:
    inc     %r8
    jmp     i_loop
i_end:
    /* swap source and destination for the next half-step */
    mov     %rdx, %rax
    mov     %rcx, %rdx
    mov     %rax, %rcx
    dec     %rdi
    jne     half_loop

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    vzeroupper
    ret

    .section .rodata
    .align 32
const_eighth:
    .double 0.125

    .size heat3d, . - heat3d
