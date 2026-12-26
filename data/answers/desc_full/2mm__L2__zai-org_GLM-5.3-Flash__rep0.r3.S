/*
 * mm2.S — D = alpha*A*B*C + beta*D
 *
 * Signature:
 *   void mm2(long ni, long nj, long nk, long nl,
 *            double alpha, double beta,
 *            double *tmp, const double *A, const double *B,
 *            const double *C, double *D)
 *
 * System V x86-64 register assignment:
 *   ni=rdi  nj=rsi  nk=rdx  nl=rcx  tmp=r8  A=r9
 *   alpha=xmm0  beta=xmm1
 *   Stack args (7th..9th): B, C, D.
 *
 * Stack frame:
 *   6 pushed regs (48 bytes) + 96 bytes locals = 144 bytes below entry rsp.
 *   At entry, %rsp points at the return address, so stack args start at
 *   entry_rsp + 8 = current_rsp + 152:
 *     B at 152(%rsp),  C at 160(%rsp),  D at 168(%rsp).
 *
 * Locals (offsets from current %rsp):
 *   0(%rsp)=B   8(%rsp)=C   16(%rsp)=D   24(%rsp)=tmp  32(%rsp)=A
 *  40(%rsp)=nj 48(%rsp)=nk 56(%rsp)=ni  64(%rsp)=nl
 *
 * Phase 1: tmp = alpha * A*B
 * Phase 2: D   = tmp*C + beta*D
 *
 * Uses AVX (no AVX-512). No calls.
 */

    .text
    .globl  mm2
    .p2align 5
mm2:
    push    %rbp
    push    %rbx
    push    %r15
    push    %r14
    push    %r13
    push    %r12
    sub     $96, %rsp

    /* Save stack-passed pointers and scalars into locals. */
    mov     152(%rsp), %rax          /* B   (first stack arg) */
    mov     %rax, 0(%rsp)
    mov     160(%rsp), %rax          /* C */
    mov     %rax, 8(%rsp)
    mov     168(%rsp), %rax          /* D */
    mov     %rax, 16(%rsp)
    mov     %r8, 24(%rsp)            /* tmp */
    mov     %r9, 32(%rsp)            /* A */
    mov     %rsi, 40(%rsp)           /* nj */
    mov     %rdx, 48(%rsp)           /* nk */
    mov     %rdi, 56(%rsp)           /* ni */
    mov     %rcx, 64(%rsp)           /* nl */

    vbroadcastsd %xmm0, %ymm4        /* ymm4 = alpha (all lanes) */
    vbroadcastsd %xmm1, %ymm5        /* ymm5 = beta  (all lanes) */

/* ------------------------------------------------------------------ */
/* Phase 1 : tmp = alpha * A * B                                       */
/* ------------------------------------------------------------------ */
    mov     24(%rsp), %rbx           /* rbx = tmp base (running row ptr) */
    mov     32(%rsp), %r12           /* r12 = A base */
    mov     0(%rsp), %r8             /* r8  = B base */
    mov     40(%rsp), %r13           /* r13 = nj */
    xor     %r14d, %r14d             /* r14 = i = 0 */
.Li1:
    cmp     56(%rsp), %r14
    jae     .Lph2                    /* i >= ni -> phase 2 */

    /* rdx = tmp + i*nj*8  (row i of tmp) */
    mov     %r14, %rax
    imul    %r13, %rax
    shl     $3, %rax
    lea     (%rbx,%rax), %rdx

    /* zero tmp row (nj doubles) */
    mov     %rdx, %rdi
    mov     %r13, %rcx
    xor     %eax, %eax
    rep stosq

    /* r10 = &A[i][0] */
    mov     48(%rsp), %rax
    imul    %r14, %rax
    shl     $3, %rax
    lea     (%r12,%rax), %r10

    mov     %r8, %r11                /* r11 = &B[0][0] */
    mov     48(%rsp), %rbp           /* rbp = k = nk */
.Lk:
    vbroadcastsd (%r10), %ymm3       /* ymm3 = A[i][k] */
    mov     %r11, %rsi               /* rsi = B row k */
    mov     %rdx, %rdi               /* rdi = tmp row i */
    mov     %r13, %rcx
    shr     $2, %rcx
    jz      .Lkrem
.Lkvec:                              /* 4 doubles at a time */
    vmulpd  (%rsi), %ymm3, %ymm1
    vaddpd  (%rdi), %ymm1, %ymm1
    vmovupd %ymm1, (%rdi)
    add     $32, %rsi
    add     $32, %rdi
    dec     %rcx
    jnz     .Lkvec
.Lkrem:                              /* scalar remainder (pointers already
                                         advanced by the vector loop) */
    mov     %r13, %rcx
    and     $3, %rcx
    jz      .Lknext
.Lkremloop:
    vmulsd  (%rsi), %xmm3, %xmm1
    vaddsd  (%rdi), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi)
    add     $8, %rsi
    add     $8, %rdi
    dec     %rcx
    jnz     .Lkremloop
.Lknext:
    add     $8, %r10                 /* next A element */
    lea     (%r11,%r13,8), %r11      /* next B row */
    dec     %rbp
    jnz     .Lk
.Lkdone:
    /* tmp row *= alpha */
    mov     %rdx, %rdi
    mov     %r13, %rcx
    shr     $2, %rcx
    jz      .Lalrem
.Lalvec:
    vmulpd  (%rdi), %ymm4, %ymm1
    vmovupd %ymm1, (%rdi)
    add     $32, %rdi
    dec     %rcx
    jnz     .Lalvec
.Lalrem:
    mov     %r13, %rcx
    and     $3, %rcx
    jz      .Li1next
.Lalreml:
    vmulsd  (%rdi), %xmm4, %xmm1
    vmovsd  %xmm1, (%rdi)
    add     $8, %rdi
    dec     %rcx
    jnz     .Lalreml
.Li1next:
    inc     %r14
    jmp     .Li1

/* ------------------------------------------------------------------ */
/* Phase 2 : D = tmp*C + beta*D                                        */
/* ------------------------------------------------------------------ */
.Lph2:
    mov     16(%rsp), %rbx           /* rbx = D base (running row ptr) */
    mov     8(%rsp), %r8             /* r8  = C base (running row ptr) */
    mov     24(%rsp), %r12           /* r12 = tmp (running element ptr) */
    mov     40(%rsp), %r13           /* r13 = nj */
    mov     64(%rsp), %r15           /* r15 = nl */
    xor     %r14d, %r14d             /* r14 = i = 0 */
.Li2:
    cmp     56(%rsp), %r14
    jae     .Ldone                   /* i >= ni -> done */

    /* D row i *= beta */
    mov     %rbx, %rdi
    mov     %r15, %rcx
    shr     $2, %rcx
    jz      .Lberem
.Lbevec:
    vmulpd  (%rdi), %ymm5, %ymm1
    vmovupd %ymm1, (%rdi)
    add     $32, %rdi
    dec     %rcx
    jnz     .Lbevec
.Lberem:
    mov     %r15, %rcx
    and     $3, %rcx
    jz      .Laccz
.Lberml:
    vmulsd  (%rdi), %xmm5, %xmm1
    vmovsd  %xmm1, (%rdi)
    add     $8, %rdi
    dec     %rcx
    jnz     .Lberml
.Laccz:
    /* FIX: r8 has advanced through all of C in the previous row's j loop;
       reset it to the C base for this new row of D. */
    mov     8(%rsp), %r8
    mov     %r13, %rbp               /* rbp = j = nj */
.Lj2:
    vbroadcastsd (%r12), %ymm6       /* ymm6 = tmp[i][j] */
    mov     %r8, %rsi                /* rsi = C row j */
    mov     %rbx, %rdi               /* rdi = D row i */
    mov     %r15, %rcx
    shr     $2, %rcx
    jz      .Llrem
.Llvec:                              /* 4 doubles at a time */
    vmulpd  (%rsi), %ymm6, %ymm1
    vaddpd  (%rdi), %ymm1, %ymm1
    vmovupd %ymm1, (%rdi)
    add     $32, %rsi
    add     $32, %rdi
    dec     %rcx
    jnz     .Llvec
.Llrem:                              /* scalar remainder (pointers already
                                         advanced by the vector loop) */
    mov     %r15, %rcx
    and     $3, %rcx
    jz      .Ljnext
.Llreml:
    vmulsd  (%rsi), %xmm6, %xmm1
    vaddsd  (%rdi), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi)
    add     $8, %rsi
    add     $8, %rdi
    dec     %rcx
    jnz     .Llreml
.Ljnext:
    add     $8, %r12                 /* next tmp element */
    lea     (%r8,%r15,8), %r8        /* next C row */
    dec     %rbp
    jnz     .Lj2
.Li2next:
    lea     (%rbx,%r15,8), %rbx      /* next D row */
    inc     %r14
    jmp     .Li2

.Ldone:
    vzeroupper
    add     $96, %rsp
    pop     %r12
    pop     %r13
    pop     %r14
    pop     %r15
    pop     %rbx
    pop     %rbp
    ret

    .size mm2, .-mm2
