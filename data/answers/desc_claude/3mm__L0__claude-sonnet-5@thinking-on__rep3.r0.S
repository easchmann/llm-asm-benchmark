    .text
    .globl mm3
    .type mm3, @function

mm3:
    push   %rbp
    mov    %rsp, %rbp
    sub    $144, %rsp

    /* save callee-saved registers we use */
    mov    %rbx, -104(%rbp)
    mov    %r12, -112(%rbp)
    mov    %r13, -120(%rbp)
    mov    %r14, -128(%rbp)
    mov    %r15, -136(%rbp)

    /* store register args into local slots */
    mov    %rdi, -8(%rbp)      /* ni */
    mov    %rsi, -16(%rbp)     /* nj */
    mov    %rdx, -24(%rbp)     /* nk */
    mov    %rcx, -32(%rbp)     /* nl */
    mov    %r8,  -40(%rbp)     /* nm */
    mov    %r9,  -48(%rbp)     /* E  */

    /* fetch stack args: A,B,F,C,D,G */
    mov    16(%rbp), %rax
    mov    %rax, -56(%rbp)     /* A */
    mov    24(%rbp), %rax
    mov    %rax, -64(%rbp)     /* B */
    mov    32(%rbp), %rax
    mov    %rax, -72(%rbp)     /* F */
    mov    40(%rbp), %rax
    mov    %rax, -80(%rbp)     /* C */
    mov    48(%rbp), %rax
    mov    %rax, -88(%rbp)     /* D */
    mov    56(%rbp), %rax
    mov    %rax, -96(%rbp)     /* G */

    /* ================= Loop 1: E = A * B  (ni x nj x nk) ================= */
    mov    -8(%rbp), %r12      /* ni */
    mov    -16(%rbp), %r13     /* nj */
    mov    -24(%rbp), %r14     /* nk */
    mov    -48(%rbp), %r15     /* E  */
    mov    -56(%rbp), %rbx     /* A  */
    mov    -64(%rbp), %r8      /* B  */
    mov    %r13, %rdi
    shl    $3, %rdi            /* strideB = nj*8 */

    xor    %r9, %r9
.Lmm3_1_i:
    cmp    %r12, %r9
    jge    .Lmm3_1_iend
    mov    %r9, %rax
    imul   %r14, %rax
    lea    (%rbx,%rax,8), %r10 /* rowA = A + i*nk */
    mov    %r9, %rax
    imul   %r13, %rax
    lea    (%r15,%rax,8), %r11 /* rowE = E + i*nj */

    xor    %rcx, %rcx
.Lmm3_1_j:
    cmp    %r13, %rcx
    jge    .Lmm3_1_jend
    lea    (%r8,%rcx,8), %rsi  /* colB = B + j */
    xorpd  %xmm0, %xmm0
    xor    %rdx, %rdx
.Lmm3_1_k:
    cmp    %r14, %rdx
    jge    .Lmm3_1_kend
    movsd  (%r10,%rdx,8), %xmm1
    movsd  (%rsi), %xmm2
    mulsd  %xmm2, %xmm1
    addsd  %xmm1, %xmm0
    add    %rdi, %rsi
    inc    %rdx
    jmp    .Lmm3_1_k
.Lmm3_1_kend:
    movsd  %xmm0, (%r11,%rcx,8)
    inc    %rcx
    jmp    .Lmm3_1_j
.Lmm3_1_jend:
    inc    %r9
    jmp    .Lmm3_1_i
.Lmm3_1_iend:

    /* ================= Loop 2: F = C * D  (nj x nl x nm) ================= */
    mov    -16(%rbp), %r12     /* nj */
    mov    -32(%rbp), %r13     /* nl */
    mov    -40(%rbp), %r14     /* nm */
    mov    -72(%rbp), %r15     /* F  */
    mov    -80(%rbp), %rbx     /* C  */
    mov    -88(%rbp), %r8      /* D  */
    mov    %r13, %rdi
    shl    $3, %rdi            /* strideD = nl*8 */

    xor    %r9, %r9
.Lmm3_2_i:
    cmp    %r12, %r9
    jge    .Lmm3_2_iend
    mov    %r9, %rax
    imul   %r14, %rax
    lea    (%rbx,%rax,8), %r10 /* rowC = C + i*nm */
    mov    %r9, %rax
    imul   %r13, %rax
    lea    (%r15,%rax,8), %r11 /* rowF = F + i*nl */

    xor    %rcx, %rcx
.Lmm3_2_j:
    cmp    %r13, %rcx
    jge    .Lmm3_2_jend
    lea    (%r8,%rcx,8), %rsi  /* colD = D + j */
    xorpd  %xmm0, %xmm0
    xor    %rdx, %rdx
.Lmm3_2_k:
    cmp    %r14, %rdx
    jge    .Lmm3_2_kend
    movsd  (%r10,%rdx,8), %xmm1
    movsd  (%rsi), %xmm2
    mulsd  %xmm2, %xmm1
    addsd  %xmm1, %xmm0
    add    %rdi, %rsi
    inc    %rdx
    jmp    .Lmm3_2_k
.Lmm3_2_kend:
    movsd  %xmm0, (%r11,%rcx,8)
    inc    %rcx
    jmp    .Lmm3_2_j
.Lmm3_2_jend:
    inc    %r9
    jmp    .Lmm3_2_i
.Lmm3_2_iend:

    /* ================= Loop 3: G = E * F  (ni x nl x nj) ================= */
    mov    -8(%rbp), %r12      /* ni */
    mov    -32(%rbp), %r13     /* nl */
    mov    -16(%rbp), %r14     /* nj */
    mov    -96(%rbp), %r15     /* G  */
    mov    -48(%rbp), %rbx     /* E  */
    mov    -72(%rbp), %r8      /* F  */
    mov    %r13, %rdi
    shl    $3, %rdi            /* strideF = nl*8 */

    xor    %r9, %r9
.Lmm3_3_i:
    cmp    %r12, %r9
    jge    .Lmm3_3_iend
    mov    %r9, %rax
    imul   %r14, %rax
    lea    (%rbx,%rax,8), %r10 /* rowE = E + i*nj */
    mov    %r9, %rax
    imul   %r13, %rax
    lea    (%r15,%rax,8), %r11 /* rowG = G + i*nl */

    xor    %rcx, %rcx
.Lmm3_3_j:
    cmp    %r13, %rcx
    jge    .Lmm3_3_jend
    lea    (%r8,%rcx,8), %rsi  /* colF = F + j */
    xorpd  %xmm0, %xmm0
    xor    %rdx, %rdx
.Lmm3_3_k:
    cmp    %r14, %rdx
    jge    .Lmm3_3_kend
    movsd  (%r10,%rdx,8), %xmm1
    movsd  (%rsi), %xmm2
    mulsd  %xmm2, %xmm1
    addsd  %xmm1, %xmm0
    add    %rdi, %rsi
    inc    %rdx
    jmp    .Lmm3_3_k
.Lmm3_3_kend:
    movsd  %xmm0, (%r11,%rcx,8)
    inc    %rcx
    jmp    .Lmm3_3_j
.Lmm3_3_jend:
    inc    %r9
    jmp    .Lmm3_3_i
.Lmm3_3_iend:

    /* restore callee-saved registers */
    mov    -104(%rbp), %rbx
    mov    -112(%rbp), %r12
    mov    -120(%rbp), %r13
    mov    -128(%rbp), %r14
    mov    -136(%rbp), %r15

    leave
    ret

    .size mm3, .-mm3
