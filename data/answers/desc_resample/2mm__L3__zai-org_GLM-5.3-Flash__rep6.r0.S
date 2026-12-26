/* mm2: tmp = alpha*(A*B); D = beta*D + tmp*C
 * A: ni x nk, B: nk x nj, C: nj x nl, D: ni x nl, tmp: ni x nj, row-major.
 * GNU assembler, AT&T syntax, System V AMD64 ABI.
 * Uses SSE2/AVX/AVX2 only (no AVX-512), no external calls.
 */

    .text
    .globl  mm2
    .type   mm2, @function
    .p2align 4
mm2:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $32, %rsp

    /* Spill alpha (xmm0), beta (xmm1) and nl (rcx) for later reload/broadcast. */
    vmovsd  %xmm0, (%rsp)          /* alpha */
    vmovsd  %xmm1, 8(%rsp)         /* beta  */
    mov     %rcx, 16(%rsp)         /* nl    */

    mov     16(%rbp), %rbx         /* rbx = B */
    mov     24(%rbp), %r12         /* r12 = C */
    mov     32(%rbp), %r13         /* r13 = D */
    /* rdi = ni, rsi = nj, rdx = nk, r8 = tmp, r9 = A */

/* ================= Phase 1: tmp = A * B =================
 * Row-update form: for each row i, zero tmp row, then for each k
 * add A[i][k] * (row k of B) into the tmp row (SIMD over j).
 */
    xor     %r11, %r11
.Li1:
    cmp     %rdi, %r11
    jge     .Lph1done

    mov     %r11, %rax
    imul    %rdx, %rax
    lea     (%r9,%rax,8), %rax     /* rax = &A[i*nk], advances per k */
    mov     %r11, %rcx
    imul    %rsi, %rcx
    lea     (%r8,%rcx,8), %r15     /* r15 = &tmp[i*nj] (row base)    */

    /* zero the tmp row */
    mov     %r15, %r10
    mov     %rsi, %rcx
.Lz1:
    cmp     $4, %rcx
    jl      .Lz1s
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r10)
    add     $32, %r10
    sub     $4, %rcx
    jmp     .Lz1
.Lz1s:
    test    %rcx, %rcx
    jz      .Lz1e
    vxorpd  %xmm0, %xmm0, %xmm0
.Lz1sl:
    vmovsd  %xmm0, (%r10)
    add     $8, %r10
    dec     %rcx
    jnz     .Lz1sl
.Lz1e:

    /* k loop */
    mov     %rbx, %r14             /* r14 = running pointer into B */
    mov     %rdx, %rbp             /* k = nk */
.Lk1:
    test    %rbp, %rbp
    jz      .Lr1
    vbroadcastsd (%rax), %ymm1     /* all lanes = A[i][k] */
    add     $8, %rax
    mov     %r15, %r10             /* r10 = restart of tmp row */
    mov     %rsi, %rcx             /* j = nj */
.Lj1:
    cmp     $4, %rcx
    jl      .Lj1s
    vmulpd  (%r14), %ymm1, %ymm2   /* A[i][k] * B[k][j..j+3] */
    vaddpd  (%r10), %ymm2, %ymm2
    vmovupd %ymm2, (%r10)
    add     $32, %r10
    add     $32, %r14
    sub     $4, %rcx
    jmp     .Lj1
.Lj1s:
    test    %rcx, %rcx
    jz      .Lj1e
.Lj1sl:
    vmovsd  (%r14), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r10), %xmm2, %xmm2
    vmovsd  %xmm2, (%r10)
    add     $8, %r10
    add     $8, %r14
    dec     %rcx
    jnz     .Lj1sl
.Lj1e:
    dec     %rbp
    jmp     .Lk1
.Lr1:
    inc     %r11
    jmp     .Li1
.Lph1done:

/* ================= tmp *= alpha ================= */
    mov     %rdi, %rax
    imul    %rsi, %rax             /* ni*nj elements */
    mov     %r8, %r10
    vbroadcastsd (%rsp), %ymm1     /* alpha */
.La1:
    cmp     $4, %rax
    jl      .La1s
    vmovupd (%r10), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r10)
    add     $32, %r10
    sub     $4, %rax
    jmp     .La1
.La1s:
    test    %rax, %rax
    jz      .La1e
.La1sl:
    vmovsd  (%r10), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r10)
    add     $8, %r10
    dec     %rax
    jnz     .La1sl
.La1e:

/* ================= D *= beta ================= */
    mov     %rdi, %rax
    imul    16(%rsp), %rax         /* ni*nl elements */
    mov     %r13, %r10
    vbroadcastsd 8(%rsp), %ymm1    /* beta */
.Lb1:
    cmp     $4, %rax
    jl      .Lb1s
    vmovupd (%r10), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r10)
    add     $32, %r10
    sub     $4, %rax
    jmp     .Lb1
.Lb1s:
    test    %rax, %rax
    jz      .Lb1e
.Lb1sl:
    vmovsd  (%r10), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r10)
    add     $8, %r10
    dec     %rax
    jnz     .Lb1sl
.Lb1e:

/* ================= Phase 2: D += tmp * C =================
 * For each row i: for each j, add tmp[i][j] * (row j of C) into
 * row i of D (SIMD over l).
 */
    xor     %r11, %r11
.Li2:
    cmp     %rdi, %r11
    jge     .Ldone

    mov     %r11, %rax
    imul    16(%rsp), %rax         /* i*nl */
    lea     (%r13,%rax,8), %r15    /* r15 = &D[i*nl] (row base) */
    mov     %r11, %rax
    imul    %rsi, %rax
    lea     (%r8,%rax,8), %r9      /* r9 = tmp row, advances per j */
    mov     %r12, %r14             /* r14 = running pointer into C */
    mov     %rsi, %rbx             /* j = nj */
.Lj2:
    test    %rbx, %rbx
    jz      .Lr2
    vbroadcastsd (%r9), %ymm2      /* all lanes = tmp[i][j] */
    add     $8, %r9
    mov     %r15, %r10             /* r10 = restart of D row */
    mov     16(%rsp), %rcx         /* l = nl */
.Ll2:
    cmp     $4, %rcx
    jl      .Ll2s
    vmulpd  (%r14), %ymm2, %ymm3   /* tmp[i][j] * C[j][l..l+3] */
    vaddpd  (%r10), %ymm3, %ymm3
    vmovupd %ymm3, (%r10)
    add     $32, %r10
    add     $32, %r14
    sub     $4, %rcx
    jmp     .Ll2
.Ll2s:
    test    %rcx, %rcx
    jz      .Ll2e
.Ll2sl:
    vmovsd  (%r14), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  (%r10), %xmm3, %xmm3
    vmovsd  %xmm3, (%r10)
    add     $8, %r10
    add     $8, %r14
    dec     %rcx
    jnz     .Ll2sl
.Ll2e:
    dec     %rbx
    jnz     .Lj2
.Lr2:
    inc     %r11
    jmp     .Li2
.Ldone:
    vzeroupper
    add     $32, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   mm2, .-mm2
