/* mm3: G = (A*B) * (C*D)
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G)
 *
 * System V:   rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
 *   stack (on entry): A=8, B=16, F=24, C=32, D=40, G=48  (%rsp)
 *   after 6 pushes:   A=56, B=64, F=72, C=80, D=88, G=96 (%rsp)
 *
 * Per product X = Y * Z  (X is p x q, Y is p x r, Z is r x q):
 *   rbx = i, r13 = row i of X, r14 = row i of Y, r12 = Z,
 *   r15 = row k of Z, rbp = k, rax = j, r10 = q & -4
 *   ymm0 = broadcast Y[i][k], ymm1/ymm2 = temps
 */

    .text
    .globl  mm3
    .type   mm3, @function
mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

/* ================= Product 1: E = A * B =================
 * p = ni (rdi), r = nk (rdx), q = nj (rsi)
 * X = E (r9), Y = A (56(%rsp)), Z = B (64(%rsp)) */
    movq    %rsi, %r10
    andq    $-4, %r10                 /* r10 = nj & -4 */
    movq    64(%rsp), %r12            /* r12 = B */
    movq    56(%rsp), %r14            /* r14 = A row */
    movq    %r9, %r13                 /* r13 = E row */
    xorq    %rbx, %rbx                /* i = 0 */
.p1_i:
    cmpq    %rdi, %rbx
    jge     .p1_done
    /* zero E[i][0..nj) */
    vxorpd  %ymm2, %ymm2, %ymm2
    xorq    %rax, %rax
.p1_zv:
    cmpq    %r10, %rax
    jge     .p1_zs
    vmovupd %ymm2, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .p1_zv
.p1_zs:
    cmpq    %rsi, %rax
    jge     .p1_zdone
    movq    $0, (%r13,%rax,8)
    addq    $1, %rax
    jmp     .p1_zs
.p1_zdone:
    /* k loop */
    xorq    %rbp, %rbp                /* k = 0 */
    movq    %r12, %r15                /* r15 = B row 0 */
.p1_k:
    cmpq    %rdx, %rbp
    jge     .p1_kdone
    vbroadcastsd (%r14,%rbp,8), %ymm0
    xorq    %rax, %rax
.p1_v:
    cmpq    %r10, %rax
    jge     .p1_s
    vmovupd (%r15,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%r13,%rax,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .p1_v
.p1_s:
    cmpq    %rsi, %rax
    jge     .p1_sdone
    vmovsd  (%r15,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%r13,%rax,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%rax,8)
    addq    $1, %rax
    jmp     .p1_s
.p1_sdone:
    addq    $1, %rbp
    leaq    (%r15,%rsi,8), %r15       /* B row += nj */
    jmp     .p1_k
.p1_kdone:
    addq    $1, %rbx
    leaq    (%r13,%rsi,8), %r13       /* E row += nj */
    leaq    (%r14,%rdx,8), %r14       /* A row += nk */
    jmp     .p1_i
.p1_done:

/* ================= Product 2: F = C * D =================
 * p = nj (rsi), r = nm (r8), q = nl (rcx)
 * X = F (72(%rsp)), Y = C (80(%rsp)), Z = D (88(%rsp)) */
    movq    %rcx, %r10
    andq    $-4, %r10                 /* r10 = nl & -4 */
    movq    88(%rsp), %r12            /* r12 = D */
    movq    80(%rsp), %r14            /* r14 = C row */
    movq    72(%rsp), %r13            /* r13 = F row */
    xorq    %rbx, %rbx                /* i = 0 */
.p2_i:
    cmpq    %rsi, %rbx
    jge     .p2_done
    /* zero F[i][0..nl) */
    vxorpd  %ymm2, %ymm2, %ymm2
    xorq    %rax, %rax
.p2_zv:
    cmpq    %r10, %rax
    jge     .p2_zs
    vmovupd %ymm2, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .p2_zv
.p2_zs:
    cmpq    %rcx, %rax
    jge     .p2_zdone
    movq    $0, (%r13,%rax,8)
    addq    $1, %rax
    jmp     .p2_zs
.p2_zdone:
    /* k loop */
    xorq    %rbp, %rbp                /* k = 0 */
    movq    %r12, %r15                /* r15 = D row 0 */
.p2_k:
    cmpq    %r8, %rbp
    jge     .p2_kdone
    vbroadcastsd (%r14,%rbp,8), %ymm0
    xorq    %rax, %rax
.p2_v:
    cmpq    %r10, %rax
    jge     .p2_s
    vmovupd (%r15,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%r13,%rax,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .p2_v
.p2_s:
    cmpq    %rcx, %rax
    jge     .p2_sdone
    vmovsd  (%r15,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%r13,%rax,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%rax,8)
    addq    $1, %rax
    jmp     .p2_s
.p2_sdone:
    addq    $1, %rbp
    leaq    (%r15,%rcx,8), %r15       /* D row += nl */
    jmp     .p2_k
.p2_kdone:
    addq    $1, %rbx
    leaq    (%r13,%rcx,8), %r13       /* F row += nl */
    leaq    (%r14,%r8,8), %r14        /* C row += nm */
    jmp     .p2_i
.p2_done:

/* ================= Product 3: G = E * F =================
 * p = ni (rdi), r = nj (rsi), q = nl (rcx)
 * X = G (96(%rsp)), Y = E (r9), Z = F (72(%rsp))
 * r10 = nl & -4 still valid */
    movq    72(%rsp), %r12            /* r12 = F */
    movq    %r9, %r14                 /* r14 = E row */
    movq    96(%rsp), %r13            /* r13 = G row */
    xorq    %rbx, %rbx                /* i = 0 */
.p3_i:
    cmpq    %rdi, %rbx
    jge     .p3_done
    /* zero G[i][0..nl) */
    vxorpd  %ymm2, %ymm2, %ymm2
    xorq    %rax, %rax
.p3_zv:
    cmpq    %r10, %rax
    jge     .p3_zs
    vmovupd %ymm2, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .p3_zv
.p3_zs:
    cmpq    %rcx, %rax
    jge     .p3_zdone
    movq    $0, (%r13,%rax,8)
    addq    $1, %rax
    jmp     .p3_zs
.p3_zdone:
    /* k loop */
    xorq    %rbp, %rbp                /* k = 0 */
    movq    %r12, %r15                /* r15 = F row 0 */
.p3_k:
    cmpq    %rsi, %rbp
    jge     .p3_kdone
    vbroadcastsd (%r14,%rbp,8), %ymm0
    xorq    %rax, %rax
.p3_v:
    cmpq    %r10, %rax
    jge     .p3_s
    vmovupd (%r15,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%r13,%rax,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .p3_v
.p3_s:
    cmpq    %rcx, %rax
    jge     .p3_sdone
    vmovsd  (%r15,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%r13,%rax,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%rax,8)
    addq    $1, %rax
    jmp     .p3_s
.p3_sdone:
    addq    $1, %rbp
    leaq    (%r15,%rcx,8), %r15       /* F row += nl */
    jmp     .p3_k
.p3_kdone:
    addq    $1, %rbx
    leaq    (%r13,%rcx,8), %r13       /* G row += nl */
    leaq    (%r14,%rsi,8), %r14       /* E row += nj */
    jmp     .p3_i
.p3_done:

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret
    .size   mm3, .-mm3

    .section .note.GNU-stack,"",@progbits
