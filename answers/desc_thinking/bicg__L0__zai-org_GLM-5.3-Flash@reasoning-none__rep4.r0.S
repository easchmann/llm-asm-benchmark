/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 *
 * System V AMD64 args:  m=%rdi  n=%rsi  A=%rdx  s=%rcx  q=%r8  p=%r9  r=8(%rsp)
 *
 * Computes:
 *   s[j] = 0.0                          for j = 0..m-1
 *   for i = 0..n-1:
 *     q[i] = 0.0
 *     for j = 0..m-1:
 *       s[j] += r[i] * A[i*m + j]
 *       q[i] += A[i*m + j] * p[j]
 *
 * Strategy: A row pointer walks through A row by row.  r[i] is broadcast,
 * s is updated in place with vector ops (exact same per-element op order as
 * the C code), and q[i] is accumulated in registers (two independent vector
 * accumulators) plus a scalar accumulator for the tail elements.
 *
 * Only SSE2 scalar loads/stores and VEX (AVX/AVX2) instructions are used.
 */
    .text
    .globl  bicg
    .type   bicg, @function
    .p2align 4
bicg:
    mov     8(%rsp), %r14           /* %r14 = r (7th argument, on the stack) */

    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r15              /* %r15 = m                              */
    mov     %rdi, %rbp
    and     $-4, %rbp               /* %rbp = mv4 = m & ~3                   */
    mov     %rdi, %r10
    and     $-8, %r10               /* %r10 = mv8 = m & ~7                   */
    mov     %rcx, %rbx              /* %rbx = s                              */
    mov     %r8,  %r12              /* %r12 = q write cursor                 */
    mov     %r9,  %r13              /* %r13 = p                              */
    /* %rsi = n (remaining rows), %rdx = A (current row pointer)             */

    /* ------------------------- s[0..m-1] = 0.0 ------------------------- */
    vxorpd  %ymm4, %ymm4, %ymm4
    test    %rbp, %rbp
    je      .Lzero_tail
    xor     %eax, %eax
.Lzero_vec:
    vmovupd %ymm4, (%rbx,%rax,8)
    add     $4, %rax
    cmp     %rbp, %rax
    jb      .Lzero_vec
.Lzero_tail:
    mov     %rbp, %rax
.Lzero_loop:
    cmp     %r15, %rax
    jae     .Lzero_done
    vmovsd  %xmm4, (%rbx,%rax,8)
    inc     %rax
    jmp     .Lzero_loop
.Lzero_done:

    /* ------------------------- main loop over rows ---------------------- */
    .p2align 4
.Lrow_loop:
    vmovsd  (%r14), %xmm1           /* r[i]                                  */
    add     $8, %r14
    vbroadcastsd %xmm1, %ymm1       /* ymm1 = { r[i], r[i], r[i], r[i] }     */

    vxorpd  %ymm0, %ymm0, %ymm0     /* q[i] accumulator (even blocks)        */
    vxorpd  %ymm9, %ymm9, %ymm9     /* q[i] accumulator (odd blocks)         */
    vxorpd  %xmm3, %xmm3, %xmm3     /* scalar accumulator for the tail       */

    xor     %eax, %eax              /* j = 0                                 */
    cmp     %r10, %rax
    jae     .Lvec_rest

    .p2align 4
.Lvec_loop:                         /* two 4-lane blocks (8 doubles)         */
    vmovupd (%rdx,%rax,8), %ymm2    /* A[i*m + j .. j+3]                     */
    vmulpd  %ymm1, %ymm2, %ymm4     /* r[i] * A[j..]                         */
    vmovupd (%rbx,%rax,8), %ymm5    /* s[j..]                                */
    vaddpd  %ymm4, %ymm5, %ymm5     /* s[j..] += r[i]*A[j..]                 */
    vmovupd %ymm5,  (%rbx,%rax,8)
    vmovupd (%r13,%rax,8), %ymm6    /* p[j..]                                */
    vmulpd  %ymm6, %ymm2, %ymm6     /* A[j..] * p[j..]                       */
    vaddpd  %ymm6, %ymm0, %ymm0     /* q acc even +=                         */

    vmovupd 32(%rdx,%rax,8), %ymm2  /* A[i*m + j+4 .. j+7]                   */
    vmulpd  %ymm1, %ymm2, %ymm4
    vmovupd 32(%rbx,%rax,8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5,  32(%rbx,%rax,8)
    vmovupd 32(%r13,%rax,8), %ymm6
    vmulpd  %ymm6, %ymm2, %ymm6
    vaddpd  %ymm6, %ymm9, %ymm9     /* q acc odd +=                          */

    add     $8, %rax
    cmp     %r10, %rax
    jb      .Lvec_loop

.Lvec_rest:                         /* one possible leftover 4-lane block    */
    mov     %r10, %rax
    cmp     %rbp, %rax
    jae     .Lscalar_tail
.Lvec4_loop:
    vmovupd (%rdx,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm4
    vmovupd (%rbx,%rax,8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5,  (%rbx,%rax,8)
    vmovupd (%r13,%rax,8), %ymm6
    vmulpd  %ymm6, %ymm2, %ymm6
    vaddpd  %ymm6, %ymm0, %ymm0
    add     $4, %rax
    cmp     %rbp, %rax
    jb      .Lvec4_loop

.Lscalar_tail:                      /* j in [m & ~3, m), scalar              */
    mov     %rbp, %rax
.Ltail_loop:
    cmp     %r15, %rax
    jae     .Lsum_q
    vmovsd  (%rdx,%rax,8), %xmm2    /* A[i*m + j]                            */
    vmulsd  %xmm2, %xmm1, %xmm4     /* r[i] * A[..]                          */
    vmovsd  (%rbx,%rax,8), %xmm5    /* s[j]                                  */
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5,  (%rbx,%rax,8)
    vmovsd  (%r13,%rax,8), %xmm6    /* p[j]                                  */
    vmulsd  %xmm6, %xmm2, %xmm6     /* A[..] * p[j]                          */
    vaddsd  %xmm6, %xmm3, %xmm3
    inc     %rax
    jmp     .Ltail_loop

    .p2align 4
.Lsum_q:
    /* q[i] = hsum(acc0) + hsum(acc1) + tail                                */
    vextractf128 $1, %ymm0, %xmm7
    vextractf128 $1, %ymm9, %xmm8
    vaddpd     %xmm7, %xmm0, %xmm0  /* [a0, a1]                              */
    vaddpd     %xmm8, %xmm9, %xmm9  /* [b0, b1]                              */
    vaddpd     %xmm0, %xmm9, %xmm9  /* [a0+b0, a1+b1]                        */
    vpermilpd  $1, %xmm9, %xmm8     /* swap lanes                            */
    vaddpd     %xmm8, %xmm9, %xmm9  /* lane0 = total                         */
    vaddsd     %xmm3, %xmm9, %xmm9  /* add scalar tail part                  */
    vmovsd     %xmm9, (%r12)        /* q[i]                                  */
    add        $8, %r12

    lea     (%rdx,%r15,8), %rdx     /* advance A to the next row             */
    dec     %rsi
    jnz     .Lrow_loop

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   bicg, .-bicg

    .section .note.GNU-stack,"",@progbits
