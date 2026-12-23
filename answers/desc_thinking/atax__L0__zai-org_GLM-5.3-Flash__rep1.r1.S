/* atax.S — atax kernel: y = A^T (A x), using ymm vectors with scalar tails.
   Previous version crashed because the vector-loop threshold (n-4) was
   compared unsigned and wrapped around to a huge value when n < 4,
   causing the "vector" loop to run on tiny n and read/write out of bounds.
   Fixed by computing a proper vector-element count (n & ~3). */

    .text
    .globl atax
    .type atax, @function

/* void atax(long m, long n, const double *A, const double *x,
             double *y, double *tmp)
   rdi=m  rsi=n  rdx=A  rcx=x  r8=y  r9=tmp */

atax:
    push    %rbx
    push    %r12

/* ---------- Step 0: zero y[0..n) ---------- */
    vpxor   %ymm0, %ymm0, %ymm0
    mov     %rsi, %r10
    and     $-4, %r10               /* r10 = n rounded down to multiple of 4 */
    xor     %eax, %eax
.Lzero_vec:
    cmp     %r10, %rax
    jae     .Lzero_tail
    vmovupd %ymm0, (%r8,%rax,8)
    add     $4, %rax
    jmp     .Lzero_vec
.Lzero_tail:
    cmp     %rsi, %rax
    jae     .Lzero_done
    vmovsd  %xmm0, (%r8,%rax,8)
    inc     %rax
    jmp     .Lzero_tail
.Lzero_done:

/* ---------- Step 1: tmp[i] = dot(A row i, x) ---------- */
    xor     %ebx, %ebx
.Lp1_row:
    cmp     %rdi, %rbx
    jae     .Lp1_done
    mov     %rbx, %rax
    imul    %rsi, %rax              /* element offset i*n */
    lea     (%rdx,%rax,8), %r12     /* r12 = &A[i*n] */
    vpxor   %ymm1, %ymm1, %ymm1     /* vector accumulator */
    vxorpd  %xmm2, %xmm2, %xmm2     /* scalar accumulator (tail) */
    xor     %eax, %eax              /* j = 0 */
    mov     %rsi, %r10
    and     $-4, %r10               /* vector element bound */
.Lp1_vec:
    cmp     %r10, %rax
    jae     .Lp1_tail_pre
    vmovupd (%r12,%rax,8), %ymm3
    vmovupd (%rcx,%rax,8), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    add     $4, %rax
    jmp     .Lp1_vec
.Lp1_tail_pre:
    mov     %rsi, %r10
    sub     %rax, %r10              /* remaining = n - j */
.Lp1_tail:
    test    %r10, %r10
    jz      .Lp1_reduce
    vmovsd  (%r12,%rax,8), %xmm3
    vmulsd  (%rcx,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    inc     %rax
    dec     %r10
    jmp     .Lp1_tail
.Lp1_reduce:
    vextractf128 $1, %ymm1, %xmm3
    vaddpd  %xmm3, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1     /* both lanes = total */
    vaddsd  %xmm2, %xmm1, %xmm1     /* add tail sum */
    vmovsd  %xmm1, (%r9,%rbx,8)     /* tmp[i] */
    inc     %rbx
    jmp     .Lp1_row
.Lp1_done:

/* ---------- Step 2: y[j] += A[i][j] * tmp[i] for each row ---------- */
    xor     %ebx, %ebx
.Lp2_row:
    cmp     %rdi, %rbx
    jae     .Lp2_done
    vbroadcastsd (%r9,%rbx,8), %ymm0    /* broadcast tmp[i] */
    mov     %rbx, %rax
    imul    %rsi, %rax
    lea     (%rdx,%rax,8), %r12         /* r12 = &A[i*n] */
    xor     %eax, %eax                  /* j = 0 */
    mov     %rsi, %r10
    and     $-4, %r10                   /* vector element bound */
.Lp2_vec:
    cmp     %r10, %rax
    jae     .Lp2_pre_tail
    vmovupd (%r12,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1         /* A row * tmp[i] */
    vaddpd  (%r8,%rax,8), %ymm1, %ymm2  /* + y */
    vmovupd %ymm2, (%r8,%rax,8)
    add     $4, %rax
    jmp     .Lp2_vec
.Lp2_pre_tail:
    mov     %rsi, %r10
    sub     %rax, %r10                  /* remaining = n - j */
.Lp2_tail:
    test    %r10, %r10
    jz      .Lp2_next
    vmovsd  (%r12,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r8,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%rax,8)
    inc     %rax
    dec     %r10
    jmp     .Lp2_tail
.Lp2_next:
    inc     %rbx
    jmp     .Lp2_row
.Lp2_done:
    vzeroupper
    pop     %r12
    pop     %rbx
    ret

    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
