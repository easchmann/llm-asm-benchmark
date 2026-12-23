    .text
    .globl  bicg
    .type   bicg, @function

/* void bicg(long m, long n, const double *A, double *s,
             double *q, const double *p, const double *r)

   rdi = m
   rsi = n
   rdx = A        (n x m, row-major)
   rcx = s        (m elements, output)
   r8  = q        (n elements, output)
   r9  = p        (m elements)
   16(%rbp) = r   (n elements)
*/

bicg:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     16(%rbp), %r10              /* r pointer */

    test    %rdi, %rdi
    jle     .Ldone
    test    %rsi, %rsi
    jle     .Ldone

/* ---------------- zero s[0..m-1] ---------------- */
    vxorpd  %xmm0, %xmm0, %xmm0
    xor     %rax, %rax
    mov     %rdi, %r11
    and     $-4, %r11
    je      .Lzero_tail
.Lzero_vec:
    vmovupd %ymm0, (%rcx,%rax,8)
    add     $4, %rax
    cmp     %r11, %rax
    jb      .Lzero_vec
.Lzero_tail:
    cmp     %rdi, %rax
    jae     .Lzero_done
.Lzero_one:
    vmovsd  %xmm0, (%rcx,%rax,8)
    add     $1, %rax
    cmp     %rdi, %rax
    jb      .Lzero_one
.Lzero_done:

/* ---------------- loop over rows ---------------- */
    mov     %rdi, %r11
    and     $-4, %r11                   /* m4  = m & ~3  */
    mov     %rdi, %rbx
    and     $-8, %rbx                   /* m8  = m & ~7  */

    xor     %r12, %r12                  /* i = 0                  */
    mov     %rdx, %r13                  /* rowp = A               */
    lea     0(,%rdi,8), %r14            /* stride = m*8 bytes     */

.Lrow_loop:
    vbroadcastsd (%r10,%r12,8), %ymm3   /* ymm3 = r[i] x4         */
    vxorpd  %ymm0, %ymm0, %ymm0         /* dot acc 0              */
    vxorpd  %ymm1, %ymm1, %ymm1         /* dot acc 1              */
    xor     %rax, %rax                  /* j = 0                  */

    test    %rbx, %rbx
    je      .Lj4_check

.Lj8:
    vmovupd (%r13,%rax,8), %ymm4        /* A[i][j..j+3]           */
    vmovupd 32(%r13,%rax,8), %ymm5      /* A[i][j+4..j+7]         */

    vmulpd  (%r9,%rax,8), %ymm4, %ymm6  /* A * p                  */
    vmulpd  32(%r9,%rax,8), %ymm5, %ymm7
    vaddpd  %ymm6, %ymm0, %ymm0
    vaddpd  %ymm7, %ymm1, %ymm1

    vmulpd  %ymm3, %ymm4, %ymm6         /* r[i] * A               */
    vmulpd  %ymm3, %ymm5, %ymm7
    vaddpd  (%rcx,%rax,8), %ymm6, %ymm6
    vaddpd  32(%rcx,%rax,8), %ymm7, %ymm7
    vmovupd %ymm6, (%rcx,%rax,8)
    vmovupd %ymm7, 32(%rcx,%rax,8)

    add     $8, %rax
    cmp     %rbx, %rax
    jb      .Lj8

.Lj4_check:
    cmp     %r11, %rax
    jae     .Lhsum
.Lj4:
    vmovupd (%r13,%rax,8), %ymm4
    vmulpd  (%r9,%rax,8), %ymm4, %ymm6
    vaddpd  %ymm6, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm4, %ymm7
    vaddpd  (%rcx,%rax,8), %ymm7, %ymm7
    vmovupd %ymm7, (%rcx,%rax,8)
    add     $4, %rax
    cmp     %r11, %rax
    jb      .Lj4

.Lhsum:
    vaddpd       %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd       %xmm1, %xmm0, %xmm0
    vunpckhpd    %xmm0, %xmm0, %xmm1
    vaddsd       %xmm1, %xmm0, %xmm0    /* xmm0 = partial dot     */

    cmp     %rdi, %rax
    jae     .Lstore_q
.Lj1:
    vmovsd  (%r13,%rax,8), %xmm4
    vmulsd  (%r9,%rax,8), %xmm4, %xmm6
    vaddsd  %xmm6, %xmm0, %xmm0
    vmulsd  %xmm3, %xmm4, %xmm7
    vaddsd  (%rcx,%rax,8), %xmm7, %xmm7
    vmovsd  %xmm7, (%rcx,%rax,8)
    add     $1, %rax
    cmp     %rdi, %rax
    jb      .Lj1

.Lstore_q:
    vmovsd  %xmm0, (%r8,%r12,8)

    add     %r14, %r13
    add     $1, %r12
    cmp     %rsi, %r12
    jb      .Lrow_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
