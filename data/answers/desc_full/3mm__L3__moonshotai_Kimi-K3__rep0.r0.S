/* mm3: G = (A * B) * (C * D)
 *
 *   E (ni x nj) = A (ni x nk) * B (nk x nj)
 *   F (nj x nl) = C (nj x nm) * D (nm x nl)
 *   G (ni x nl) = E (ni x nj) * F (nj x nl)
 *
 * System V ABI:
 *   rdi=ni  rsi=nj  rdx=nk  rcx=nl  r8=nm  r9=E
 *   stack:  A, B, F, C, D, G
 *
 * After pushing 5 callee-saved registers (40 bytes):
 *   A = 48(%rsp)   B = 56(%rsp)   F = 64(%rsp)
 *   C = 72(%rsp)   D = 80(%rsp)   G = 88(%rsp)
 *
 * Register plan used identically in all three phases:
 *   r10 = i            rax = j0 (column block)
 *   r11 = k            rbx = p - 4 (vector-loop bound)
 *   r13 = output row pointer (advances by p*8 per i)
 *   r14 = left-matrix row pointer (advances by q*8 per i)
 *   r12 = right-matrix base pointer
 *   r15 = right-matrix walking pointer (advances by p*8 per k)
 */

    .text
    .globl  mm3
    .type   mm3, @function
mm3:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

/* ================= Phase 1: E = A * B =================
 * m = ni (rdi), q = nk (rdx), p = nj (rsi)            */
    movq    48(%rsp), %r14          /* A row pointer */
    movq    56(%rsp), %r12          /* B base */
    movq    %r9, %r13               /* E row pointer */
    movq    %rsi, %rbx
    subq    $4, %rbx                /* bound = nj - 4 */
    xorl    %r10d, %r10d            /* i = 0 */
.Lp1_i:
    cmpq    %rdi, %r10
    jge     .Lp1_done
    xorl    %eax, %eax              /* j0 = 0 */
.Lp1_jvec:
    cmpq    %rbx, %rax
    jg      .Lp1_tail               /* fewer than 4 columns left */
    leaq    (%r12,%rax,8), %r15     /* &B[0][j0] */
    vxorpd  %xmm2, %xmm2, %xmm2     /* acc = 0 */
    xorl    %r11d, %r11d            /* k = 0 */
.Lp1_kv:
    cmpq    %rdx, %r11
    jge     .Lp1_kv_done
    vbroadcastsd (%r14,%r11,8), %ymm0   /* A[i][k] */
    vmovupd (%r15), %ymm1               /* B[k][j0..j0+3] */
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    leaq    (%r15,%rsi,8), %r15         /* next row of B */
    incq    %r11
    jmp     .Lp1_kv
.Lp1_kv_done:
    vmovupd %ymm2, (%r13,%rax,8)        /* E[i][j0..j0+3] */
    addq    $4, %rax
    jmp     .Lp1_jvec
.Lp1_tail:                              /* remaining nj % 4 columns */
    cmpq    %rsi, %rax
    jge     .Lp1_rowdone
    leaq    (%r12,%rax,8), %r15
    vxorpd  %xmm2, %xmm2, %xmm2
    xorl    %r11d, %r11d
.Lp1_ks:
    cmpq    %rdx, %r11
    jge     .Lp1_ks_done
    vbroadcastsd (%r14,%r11,8), %ymm0
    vmovsd  (%r15), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    leaq    (%r15,%rsi,8), %r15
    incq    %r11
    jmp     .Lp1_ks
.Lp1_ks_done:
    vmovsd  %xmm2, (%r13,%rax,8)        /* E[i][j0] */
    incq    %rax
    jmp     .Lp1_tail
.Lp1_rowdone:
    leaq    (%r13,%rsi,8), %r13         /* Erow += nj */
    leaq    (%r14,%rdx,8), %r14         /* Arow += nk */
    incq    %r10
    jmp     .Lp1_i
.Lp1_done:

/* ================= Phase 2: F = C * D =================
 * m = nj (rsi), q = nm (r8), p = nl (rcx)             */
    movq    64(%rsp), %r13          /* F row pointer */
    movq    72(%rsp), %r14          /* C row pointer */
    movq    80(%rsp), %r12          /* D base */
    movq    %rcx, %rbx
    subq    $4, %rbx                /* bound = nl - 4 */
    xorl    %r10d, %r10d
.Lp2_i:
    cmpq    %rsi, %r10
    jge     .Lp2_done
    xorl    %eax, %eax
.Lp2_jvec:
    cmpq    %rbx, %rax
    jg      .Lp2_tail
    leaq    (%r12,%rax,8), %r15
    vxorpd  %xmm2, %xmm2, %xmm2
    xorl    %r11d, %r11d
.Lp2_kv:
    cmpq    %r8, %r11
    jge     .Lp2_kv_done
    vbroadcastsd (%r14,%r11,8), %ymm0   /* C[i][k] */
    vmovupd (%r15), %ymm1               /* D[k][j0..j0+3] */
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    leaq    (%r15,%rcx,8), %r15
    incq    %r11
    jmp     .Lp2_kv
.Lp2_kv_done:
    vmovupd %ymm2, (%r13,%rax,8)        /* F[i][j0..j0+3] */
    addq    $4, %rax
    jmp     .Lp2_jvec
.Lp2_tail:
    cmpq    %rcx, %rax
    jge     .Lp2_rowdone
    leaq    (%r12,%rax,8), %r15
    vxorpd  %xmm2, %xmm2, %xmm2
    xorl    %r11d, %r11d
.Lp2_ks:
    cmpq    %r8, %r11
    jge     .Lp2_ks_done
    vbroadcastsd (%r14,%r11,8), %ymm0
    vmovsd  (%r15), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    leaq    (%r15,%rcx,8), %r15
    incq    %r11
    jmp     .Lp2_ks
.Lp2_ks_done:
    vmovsd  %xmm2, (%r13,%rax,8)        /* F[i][j0] */
    incq    %rax
    jmp     .Lp2_tail
.Lp2_rowdone:
    leaq    (%r13,%rcx,8), %r13         /* Frow += nl */
    leaq    (%r14,%r8,8), %r14          /* Crow += nm */
    incq    %r10
    jmp     .Lp2_i
.Lp2_done:

/* ================= Phase 3: G = E * F =================
 * m = ni (rdi), q = nj (rsi), p = nl (rcx)            */
    movq    88(%rsp), %r13          /* G row pointer */
    movq    %r9, %r14               /* E row pointer */
    movq    64(%rsp), %r12          /* F base */
    movq    %rcx, %rbx
    subq    $4, %rbx                /* bound = nl - 4 */
    xorl    %r10d, %r10d
.Lp3_i:
    cmpq    %rdi, %r10
    jge     .Lp3_done
    xorl    %eax, %eax
.Lp3_jvec:
    cmpq    %rbx, %rax
    jg      .Lp3_tail
    leaq    (%r12,%rax,8), %r15
    vxorpd  %xmm2, %xmm2, %xmm2
    xorl    %r11d, %r11d
.Lp3_kv:
    cmpq    %rsi, %r11
    jge     .Lp3_kv_done
    vbroadcastsd (%r14,%r11,8), %ymm0   /* E[i][k] */
    vmovupd (%r15), %ymm1               /* F[k][j0..j0+3] */
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    leaq    (%r15,%rcx,8), %r15
    incq    %r11
    jmp     .Lp3_kv
.Lp3_kv_done:
    vmovupd %ymm2, (%r13,%rax,8)        /* G[i][j0..j0+3] */
    addq    $4, %rax
    jmp     .Lp3_jvec
.Lp3_tail:
    cmpq    %rcx, %rax
    jge     .Lp3_rowdone
    leaq    (%r12,%rax,8), %r15
    vxorpd  %xmm2, %xmm2, %xmm2
    xorl    %r11d, %r11d
.Lp3_ks:
    cmpq    %rsi, %r11
    jge     .Lp3_ks_done
    vbroadcastsd (%r14,%r11,8), %ymm0
    vmovsd  (%r15), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    leaq    (%r15,%rcx,8), %r15
    incq    %r11
    jmp     .Lp3_ks
.Lp3_ks_done:
    vmovsd  %xmm2, (%r13,%rax,8)        /* G[i][j0] */
    incq    %rax
    jmp     .Lp3_tail
.Lp3_rowdone:
    leaq    (%r13,%rcx,8), %r13         /* Grow += nl */
    leaq    (%r14,%rsi,8), %r14         /* Erow += nj */
    incq    %r10
    jmp     .Lp3_i
.Lp3_done:

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   mm3, .-mm3

    .section .note.GNU-stack,"",@progbits
