/* call-id: 662292 */
/* G = (A*B) * (C*D)  —  three chained matrix multiplies.
 *
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D,
 *          double *G)
 *
 * rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
 * stack args (after 6 pushes + ret addr): A B F C D G
 *
 *   E (ni x nj) = A (ni x nk) * B (nk x nj)
 *   F (nj x nl) = C (nj x nm) * D (nm x nl)
 *   G (ni x nl) = E (ni x nj) * F (nj x nl)
 *
 * Each product uses an i-k-j loop: the destination row is zeroed, then for
 * each k we do dest_row[:] += left[i][k] * right[k][:].  Both the dest row
 * and the right row are traversed contiguously, giving unit-stride 256-bit
 * AVX loads/stores and no horizontal reductions.
 *
 * NOTE: callee-saved registers are pushed BEFORE %rbp is established, so the
 * negative-offset local frame cannot overlap them.
 */

    .text
    .globl  mm3
    .type   mm3, @function

/* Frame (relative to %rbp, all within the 176-byte local area):
 *   -8 ni   -16 nj   -24 nk   -32 nl   -40 nm
 *  -48 E   -56 A    -64 B    -72 F    -80 C   -88 D   -96 G
 * -104 left base  -112 right base  -120 N*8  -128 K*8
 * -136 pass tag   -144 dest row ptr  -152 left row ptr
 * -160 dest base
 */

mm3:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $176, %rsp

    /* incoming stack args: return addr at 8(%rbp)+... let's compute.
     * At entry: [rsp] = retaddr.  We pushed 6 regs (48 bytes) then set
     * rbp = rsp.  So retaddr is at 48(%rbp), and the memory args begin
     * at 56(%rbp): A=56, B=64, F=72, C=80, D=88, G=96.
     */

    movq    %rdi, -8(%rbp)          /* ni */
    movq    %rsi, -16(%rbp)         /* nj */
    movq    %rdx, -24(%rbp)         /* nk */
    movq    %rcx, -32(%rbp)         /* nl */
    movq    %r8,  -40(%rbp)         /* nm */
    movq    %r9,  -48(%rbp)         /* E  */

    movq    56(%rbp), %rax
    movq    %rax, -56(%rbp)         /* A */
    movq    64(%rbp), %rax
    movq    %rax, -64(%rbp)         /* B */
    movq    72(%rbp), %rax
    movq    %rax, -72(%rbp)         /* F */
    movq    80(%rbp), %rax
    movq    %rax, -80(%rbp)         /* C */
    movq    88(%rbp), %rax
    movq    %rax, -88(%rbp)         /* D */
    movq    96(%rbp), %rax
    movq    %rax, -96(%rbp)         /* G */

/* ---------------- Pass 1:  E = A * B ---------------- */
    movq    -8(%rbp),  %r12         /* M = ni */
    movq    -24(%rbp), %r13         /* K = nk */
    movq    -16(%rbp), %r14         /* N = nj */
    movq    -56(%rbp), %rax
    movq    %rax, -104(%rbp)        /* left  = A */
    movq    -64(%rbp), %rax
    movq    %rax, -112(%rbp)        /* right = B */
    movq    -48(%rbp), %rax
    movq    %rax, -160(%rbp)        /* dest  = E */
    movq    $1, -136(%rbp)
    jmp     .Lgemm_body
.Lgemm_ret_1:

/* ---------------- Pass 2:  F = C * D ---------------- */
    movq    -16(%rbp), %r12         /* M = nj */
    movq    -40(%rbp), %r13         /* K = nm */
    movq    -32(%rbp), %r14         /* N = nl */
    movq    -80(%rbp), %rax
    movq    %rax, -104(%rbp)        /* left  = C */
    movq    -88(%rbp), %rax
    movq    %rax, -112(%rbp)        /* right = D */
    movq    -72(%rbp), %rax
    movq    %rax, -160(%rbp)        /* dest  = F */
    movq    $2, -136(%rbp)
    jmp     .Lgemm_body
.Lgemm_ret_2:

/* ---------------- Pass 3:  G = E * F ---------------- */
    movq    -8(%rbp),  %r12         /* M = ni */
    movq    -16(%rbp), %r13         /* K = nj */
    movq    -32(%rbp), %r14         /* N = nl */
    movq    -48(%rbp), %rax
    movq    %rax, -104(%rbp)        /* left  = E */
    movq    -72(%rbp), %rax
    movq    %rax, -112(%rbp)        /* right = F */
    movq    -96(%rbp), %rax
    movq    %rax, -160(%rbp)        /* dest  = G */
    movq    $3, -136(%rbp)
    jmp     .Lgemm_body
.Lgemm_ret_3:

    vzeroupper
    movq    %rbp, %rsp
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

/* ==================================================================
 * Shared GEMM body: dest[M x N] = left[M x K] * right[K x N]
 *   %r12 = M, %r13 = K, %r14 = N
 *   -104 left base, -112 right base, -160 dest base, -136 pass tag
 * Reached by jmp; returns by jumping to the matching .Lgemm_ret_n.
 * ================================================================== */
.Lgemm_body:
    leaq    0(,%r14,8), %rax        /* N*8 : dest & right row stride */
    movq    %rax, -120(%rbp)
    leaq    0(,%r13,8), %rax        /* K*8 : left row stride */
    movq    %rax, -128(%rbp)

    movq    -160(%rbp), %rax
    movq    %rax, -144(%rbp)        /* current dest row */
    movq    -104(%rbp), %rax
    movq    %rax, -152(%rbp)        /* current left row */
    movq    %r12, %rbx              /* i = M (counts down) */

.Lrow_loop:
    /* ---- zero the current dest row (N doubles) ---- */
    movq    -144(%rbp), %rdi
    movq    %r14, %rcx
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rcx, %rdx
    shrq    $2, %rdx
    testq   %rdx, %rdx
    je      .Lzero_tail
.Lzero4:
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    decq    %rdx
    jne     .Lzero4
.Lzero_tail:
    andq    $3, %rcx
    je      .Lzero_done
.Lzero1:
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rdi
    decq    %rcx
    jne     .Lzero1
.Lzero_done:

    movq    -112(%rbp), %r9         /* right row ptr -> row 0 */
    movq    -152(%rbp), %r10        /* left row ptr */
    movq    %r13, %r11              /* k = K */

.Lk_loop:
    vbroadcastsd (%r10), %ymm1      /* ymm1 = {s,s,s,s}, s = left[i][k] */
    vmovsd  (%r10), %xmm3           /* scalar copy for the 1-element tail */

    movq    -144(%rbp), %rdi        /* dest row */
    movq    %r9, %rsi               /* right row k */
    movq    %r14, %rcx              /* j = N */

    movq    %rcx, %rdx
    shrq    $4, %rdx                /* 16-element chunks */
    testq   %rdx, %rdx
    je      .Lj_rem

.Lj_16:
    vmovupd   (%rsi), %ymm4
    vmovupd 32(%rsi), %ymm5
    vmovupd 64(%rsi), %ymm6
    vmovupd 96(%rsi), %ymm7
    vmulpd  %ymm1, %ymm4, %ymm4
    vmulpd  %ymm1, %ymm5, %ymm5
    vmulpd  %ymm1, %ymm6, %ymm6
    vmulpd  %ymm1, %ymm7, %ymm7
    vaddpd    (%rdi), %ymm4, %ymm4
    vaddpd  32(%rdi), %ymm5, %ymm5
    vaddpd  64(%rdi), %ymm6, %ymm6
    vaddpd  96(%rdi), %ymm7, %ymm7
    vmovupd %ymm4,   (%rdi)
    vmovupd %ymm5, 32(%rdi)
    vmovupd %ymm6, 64(%rdi)
    vmovupd %ymm7, 96(%rdi)
    addq    $128, %rsi
    addq    $128, %rdi
    decq    %rdx
    jne     .Lj_16

.Lj_rem:
    andq    $15, %rcx               /* 0..15 elements left */
    cmpq    $8, %rcx
    jb      .Lj_4
    vmovupd   (%rsi), %ymm4
    vmovupd 32(%rsi), %ymm5
    vmulpd  %ymm1, %ymm4, %ymm4
    vmulpd  %ymm1, %ymm5, %ymm5
    vaddpd    (%rdi), %ymm4, %ymm4
    vaddpd  32(%rdi), %ymm5, %ymm5
    vmovupd %ymm4,   (%rdi)
    vmovupd %ymm5, 32(%rdi)
    addq    $64, %rsi
    addq    $64, %rdi
    subq    $8, %rcx

.Lj_4:
    cmpq    $4, %rcx
    jb      .Lj_2
    vmovupd (%rsi), %ymm4
    vmulpd  %ymm1, %ymm4, %ymm4
    vaddpd  (%rdi), %ymm4, %ymm4
    vmovupd %ymm4, (%rdi)
    addq    $32, %rsi
    addq    $32, %rdi
    subq    $4, %rcx

.Lj_2:
    cmpq    $2, %rcx
    jb      .Lj_1
    vmovupd (%rsi), %xmm4
    vmulpd  %xmm1, %xmm4, %xmm4
    vaddpd  (%rdi), %xmm4, %xmm4
    vmovupd %xmm4, (%rdi)
    addq    $16, %rsi
    addq    $16, %rdi
    subq    $2, %rcx

.Lj_1:
    testq   %rcx, %rcx
    je      .Lj_done
    vmovsd  (%rsi), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  (%rdi), %xmm4, %xmm4
    vmovsd  %xmm4, (%rdi)

.Lj_done:
    addq    $8, %r10                /* next left element in this row */
    addq    -120(%rbp), %r9         /* next right row */
    decq    %r11
    jne     .Lk_loop

    movq    -144(%rbp), %rax
    addq    -120(%rbp), %rax
    movq    %rax, -144(%rbp)        /* dest row += N*8 */
    movq    -152(%rbp), %rax
    addq    -128(%rbp), %rax
    movq    %rax, -152(%rbp)        /* left row += K*8 */
    decq    %rbx
    jne     .Lrow_loop

    movq    -136(%rbp), %rax
    cmpq    $1, %rax
    je      .Lgemm_ret_1
    cmpq    $2, %rax
    je      .Lgemm_ret_2
    jmp     .Lgemm_ret_3

    .size   mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
