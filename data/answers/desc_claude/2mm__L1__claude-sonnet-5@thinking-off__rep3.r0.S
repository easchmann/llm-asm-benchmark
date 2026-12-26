/* mm2.S
 *
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D)
 *
 * Integer args: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=tmp, r9=A
 * FP args: xmm0=alpha, xmm1=beta
 * Stack args (at entry, rsp points to return address):
 *   [rsp+8]  = B
 *   [rsp+16] = C
 *   [rsp+24] = D
 */

    .text
    .globl mm2
    .type mm2, @function

mm2:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    /* 6 pushes => rsp is now entry_rsp - 48 */
    movq    56(%rsp), %rax    /* B : entry_rsp+8 = (rsp+48)+8 = rsp+56 */
    movq    64(%rsp), %r10    /* C : entry_rsp+16 = rsp+64 */
    movq    72(%rsp), %r11    /* D : entry_rsp+24 = rsp+72 */

    movq    %rdi, %rbx        /* ni */
    movq    %rsi, %rbp        /* nj */
    movq    %rdx, %r12        /* nk */
    movq    %rcx, %r13        /* nl */
    movq    %r8,  %r14        /* tmp */
    movq    %r9,  %r15        /* A */
    /* r10 = C, r11 = D, rax = B */

    sub     $32, %rsp
    movsd   %xmm0, 0(%rsp)    /* alpha */
    movsd   %xmm1, 8(%rsp)    /* beta */
    movq    %rax, 16(%rsp)    /* B pointer */
    movq    %r10, 24(%rsp)    /* C pointer */
    /* D pointer kept in r11 (callee-saved reg, safe across calls? no calls made) */

    /* ---------- Phase 1: tmp = alpha * A * B ---------- */
    xor     %rax, %rax        /* i = 0 */
phase1_i_loop:
    cmp     %rbx, %rax
    jge     phase1_done

    movq    %rax, %rcx
    imulq   %r12, %rcx
    leaq    (%r15,%rcx,8), %r8   /* r8 = &A[i*nk] */

    movq    %rax, %rdx
    imulq   %rbp, %rdx
    leaq    (%r14,%rdx,8), %r9   /* r9 = &tmp[i*nj] */

    xor     %rsi, %rsi
phase1_j_loop:
    cmp     %rbp, %rsi
    jge     phase1_j_done

    vxorpd  %xmm0, %xmm0, %xmm0
    xor     %rdx, %rdx

phase1_k_loop:
    cmp     %r12, %rdx
    jge     phase1_k_done

    vmovsd  (%r8,%rdx,8), %xmm1

    movq    %rdx, %rdi
    imulq   %rbp, %rdi
    addq    %rsi, %rdi
    movq    16(%rsp), %rcx
    vmovsd  (%rcx,%rdi,8), %xmm2

    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rdx
    jmp     phase1_k_loop

phase1_k_done:
    vmulsd  0(%rsp), %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%rsi,8)

    incq    %rsi
    jmp     phase1_j_loop

phase1_j_done:
    incq    %rax
    jmp     phase1_i_loop

phase1_done:

    /* ---------- Phase 2: D = beta*D + tmp*C ---------- */
    xor     %rax, %rax
phase2_i_loop:
    cmp     %rbx, %rax
    jge     phase2_done

    movq    %rax, %rcx
    imulq   %rbp, %rcx
    leaq    (%r14,%rcx,8), %r8   /* r8 = &tmp[i*nj] */

    movq    %rax, %rdx
    imulq   %r13, %rdx
    leaq    (%r11,%rdx,8), %r9   /* r9 = &D[i*nl] */

    xor     %rsi, %rsi
phase2_j_loop:
    cmp     %r13, %rsi
    jge     phase2_j_done

    vxorpd  %xmm0, %xmm0, %xmm0
    xor     %rdx, %rdx

phase2_k_loop:
    cmp     %rbp, %rdx
    jge     phase2_k_done

    vmovsd  (%r8,%rdx,8), %xmm1

    movq    %rdx, %rdi
    imulq   %r13, %rdi
    addq    %rsi, %rdi
    movq    24(%rsp), %rcx
    vmovsd  (%rcx,%rdi,8), %xmm2

    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rdx
    jmp     phase2_k_loop

phase2_k_done:
    vmovsd  (%r9,%rsi,8), %xmm3
    vmulsd  8(%rsp), %xmm3, %xmm3
    vaddsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r9,%rsi,8)

    incq    %rsi
    jmp     phase2_j_loop

phase2_j_done:
    incq    %rax
    jmp     phase2_i_loop

phase2_done:

    add     $32, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size mm2, .-mm2
