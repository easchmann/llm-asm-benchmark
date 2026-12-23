    .text
    .globl mm3
    .type mm3, @function

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $128, %rsp

    /* Prologue already pushed 6 registers + rbp = 56 bytes; rsp%16 = 8 here */
    andq    $-16, %rsp
    rorq    $3, %rsp                /* rsp = saved_rsp / 8 (rotated) */
    pushq   %rsp                    /* store rotated rsp */
    rorq    $61, %rsp               /* rsp = saved_rsp (16-aligned? no: original after pushes) */

    /* ---- spill args to local frame (now addressable directly from rsp) ---- */
    movq    %rdi,  0(%rsp)          /* ni */
    movq    %rsi,  8(%rsp)          /* nj */
    movq    %rdx,  16(%rsp)         /* nk */
    movq    %rcx,  24(%rsp)         /* nl */
    movq    %r8,   32(%rsp)         /* nm */
    movq    %r9,   40(%rsp)         /* E  */

    /* Original rsp after pushes is 16-aligned+8, so incoming stack args
       are at orig_rsp+16 .. orig_rsp+56.  Recover orig_rsp from saved value. */
    /* Compute orig_rsp = first push value un-rotated. Walk the stack frame:
       We stored rotated(orig) at aligned_rsp, i.e. at orig-8. Access via rbp. */

    /* Actually simpler: subtract back from rbp to get the offset.
       After all the pushes, rsp (real) = rbp - 48. The incoming stack args
       are at rbp+16..rbp+56. Just use rbp-relative loads since we can do
       indexed-displacement loads. Use a scratch register. */

    /* Recover original rsp: the pushed value is at the rotated.addr we know:
       we pushed a value equal to (rsp_before_ror / 8).  Instead, just recompute:
       rbp holds the frame pointer; stack args are rbp+16... */
    movq    16(%rbp), %rax
    movq    %rax, 48(%rsp)          /* A */
    movq    24(%rbp), %rax
    movq    %rax, 56(%rsp)          /* B */
    movq    32(%rbp), %rax
    movq    %rax, 64(%rsp)          /* F */
    movq    40(%rbp), %rax
    movq    %rax, 72(%rsp)          /* C */
    movq    48(%rbp), %rax
    movq    %rax, 80(%rsp)          /* D */
    movq    56(%rbp), %rax
    movq    %rax, 88(%rsp)          /* G */

/* =====================================================================
 * PHASE 1: E = A * B   (E: ni x nj, A: ni x nk, B: nk x nj)
 * ===================================================================== */
    movq    0(%rsp), %rbx           /* ni */
    movq    8(%rsp), %r9            /* nj */
    movq    16(%rsp), %r8           /* nk */
    testq   %rbx, %rbx
    jle     .Lphase2
    testq   %r9, %r9
    jle     .Lphase2

    leaq    (,%r9,8), %r13          /* r13 = nj*8 */
    leaq    (,%r8,8), %r10          /* r10 = nk*8 */

    xorq    %r14, %r14              /* i = 0 */

.Lp1_i:
    cmpq    %rbx, %r14
    jge     .Lphase2

    movq    %r14, %rax
    imulq   %r10, %rax
    addq    48(%rsp), %rax          /* rax = &A[i][0] */

    movq    %r14, %rdi
    imulq   %r13, %rdi
    addq    40(%rsp), %rdi          /* rdi = &E[i][0] */

    xorq    %r11, %r11              /* j = 0 */

.Lp1_j:
    movq    %r9, %r15
    subq    %r11, %r15
    cmpq    $4, %r15
    jl      .Lp1_j_scalar

    vxorpd  %ymm0, %ymm0, %ymm0
    testq   %r8, %r8
    jle     .Lp1_vstore

    movq    %rax, %rsi
    leaq    (,%r11,8), %r12
    addq    56(%rsp), %r12          /* &B[0][j] */
    movq    %r8, %rcx

.Lp1_kv:
    vbroadcastsd (%rsi), %ymm1
    vmovupd (%r12), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    addq    $8, %rsi
    addq    %r13, %r12
    decq    %rcx
    jnz     .Lp1_kv

.Lp1_vstore:
    vmovupd %ymm0, (%rdi,%r11,8)
    addq    $4, %r11
    jmp     .Lp1_j

.Lp1_j_scalar:
    testq   %r15, %r15
    jle     .Lp1_i_next

    vxorpd  %xmm0, %xmm0, %xmm0
    testq   %r8, %r8
    jle     .Lp1_sstore

    movq    %rax, %rsi
    leaq    (,%r11,8), %r12
    addq    56(%rsp), %r12
    movq    %r8, %rcx

.Lp1_ks:
    vmovsd  (%rsi), %xmm1
    vmovsd  (%r12), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    addq    %r13, %r12
    decq    %rcx
    jnz     .Lp1_ks

.Lp1_sstore:
    vmovsd  %xmm0, (%rdi,%r11,8)
    incq    %r11
    jmp     .Lp1_j

.Lp1_i_next:
    incq    %r14
    jmp     .Lp1_i

/* =====================================================================
 * PHASE 2: F = C * D   (F: nj x nl, C: nj x nm, D: nm x nl)
 * ===================================================================== */
.Lphase2:
    movq    8(%rsp), %rbx           /* nj */
    movq    24(%rsp), %r9           /* nl */
    movq    32(%rsp), %r8           /* nm */
    testq   %rbx, %rbx
    jle     .Lphase3
    testq   %r9, %r9
    jle     .Lphase3

    leaq    (,%r9,8), %r13
    leaq    (,%r8,8), %r10

    xorq    %r14, %r14

.Lp2_i:
    cmpq    %rbx, %r14
    jge     .Lphase3

    movq    %r14, %rax
    imulq   %r10, %rax
    addq    72(%rsp), %rax          /* &C[i][0] */

    movq    %r14, %rdi
    imulq   %r13, %rdi
    addq    64(%rsp), %rdi          /* &F[i][0] */

    xorq    %r11, %r11

.Lp2_j:
    movq    %r9, %r15
    subq    %r11, %r15
    cmpq    $4, %r15
    jl      .Lp2_j_scalar

    vxorpd  %ymm0, %ymm0, %ymm0
    testq   %r8, %r8
    jle     .Lp2_vstore

    movq    %rax, %rsi
    leaq    (,%r11,8), %r12
    addq    80(%rsp), %r12          /* &D[0][j] */
    movq    %r8, %rcx

.Lp2_kv:
    vbroadcastsd (%rsi), %ymm1
    vmovupd (%r12), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    addq    $8, %rsi
    addq    %r13, %r12
    decq    %rcx
    jnz     .Lp2_kv

.Lp2_vstore:
    vmovupd %ymm0, (%rdi,%r11,8)
    addq    $4, %r11
    jmp     .Lp2_j

.Lp2_j_scalar:
    testq   %r15, %r15
    jle     .Lp2_i_next

    vxorpd  %xmm0, %xmm0, %xmm0
    testq   %r8, %r8
    jle     .Lp2_sstore

    movq    %rax, %rsi
    leaq    (,%r11,8), %r12
    addq    80(%rsp), %r12
    movq    %r8, %rcx

.Lp2_ks:
    vmovsd  (%rsi), %xmm1
    vmovsd  (%r12), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    addq    %r13, %r12
    decq    %rcx
    jnz     .Lp2_ks

.Lp2_sstore:
    vmovsd  %xmm0, (%rdi,%r11,8)
    incq    %r11
    jmp     .Lp2_j

.Lp2_i_next:
    incq    %r14
    jmp     .Lp2_i

/* =====================================================================
 * PHASE 3: G = E * F   (G: ni x nl, E: ni x nj, F: nj x nl)
 * ===================================================================== */
.Lphase3:
    movq    0(%rsp), %rbx           /* ni */
    movq    24(%rsp), %r9           /* nl */
    movq    8(%rsp), %r8            /* nj */
    testq   %rbx, %rbx
    jle     .Ldone
    testq   %r9, %r9
    jle     .Ldone

    leaq    (,%r9,8), %r13
    leaq    (,%r8,8), %r10

    xorq    %r14, %r14

.Lp3_i:
    cmpq    %rbx, %r14
    jge     .Ldone

    movq    %r14, %rax
    imulq   %r10, %rax
    addq    40(%rsp), %rax          /* &E[i][0] */

    movq    %r14, %rdi
    imulq   %r13, %rdi
    addq    88(%rsp), %rdi          /* &G[i][0] */

    xorq    %r11, %r11

.Lp3_j:
    movq    %r9, %r15
    subq    %r11, %r15
    cmpq    $4, %r15
    jl      .Lp3_j_scalar

    vxorpd  %ymm0, %ymm0, %ymm0
    testq   %r8, %r8
    jle     .Lp3_vstore

    movq    %rax, %rsi
    leaq    (,%r11,8), %r12
    addq    64(%rsp), %r12          /* &F[0][j] */
    movq    %r8, %rcx

.Lp3_kv:
    vbroadcastsd (%rsi), %ymm1
    vmovupd (%r12), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    addq    $8, %rsi
    addq    %r13, %r12
    decq    %rcx
    jnz     .Lp3_kv

.Lp3_vstore:
    vmovupd %ymm0, (%rdi,%r11,8)
    addq    $4, %r11
    jmp     .Lp3_j

.Lp3_j_scalar:
    testq   %r15, %r15
    jle     .Lp3_i_next

    vxorpd  %xmm0, %xmm0, %xmm0
    testq   %r8, %r8
    jle     .Lp3_sstore

    movq    %rax, %rsi
    leaq    (,%r11,8), %r12
    addq    64(%rsp), %r12
    movq    %r8, %rcx

.Lp3_ks:
    vmovsd  (%rsi), %xmm1
    vmovsd  (%r12), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    addq    %r13, %r12
    decq    %rcx
    jnz     .Lp3_ks

.Lp3_sstore:
    vmovsd  %xmm0, (%rdi,%r11,8)
    incq    %r11
    jmp     .Lp3_j

.Lp3_i_next:
    incq    %r14
    jmp     .Lp3_i

.Ldone:
    vzeroupper
    addq    $128, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm3, .-mm3
