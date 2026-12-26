/* call-id: 437169
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 * Unpreconditioned CG, A = 3D 7-point Laplacian, zero exterior.
 * Index of (i,j,k) = (i*ny + j)*nz + k.
 * work: r = work, p = work+n, q = work+2n   (n = nx*ny*nz)
 */
    .text
    .globl  cg
    .type   cg, @function

/* frame slots, relative to %rbp (all below the saved rbp) */
    .set    F_NX,    -8
    .set    F_NY,    -16
    .set    F_NZ,    -24
    .set    F_NYNZ,  -32
    .set    F_N,     -40
    .set    F_B,     -48
    .set    F_X,     -56
    .set    F_R,     -64
    .set    F_P,     -72
    .set    F_Q,     -80
    .set    F_IT,    -88
    .set    F_RR,    -96
    .set    F_ALPHA, -104
    .set    F_RET,   -112
/* saved callee-saved registers */
    .set    S_RBX,   -120
    .set    S_R12,   -128
    .set    S_R13,   -136
    .set    S_R14,   -144
    .set    S_R15,   -152
    .set    F_SIZE,  176

cg:
    push    %rbp
    mov     %rsp, %rbp
    sub     $F_SIZE, %rsp

    mov     %rbx, S_RBX(%rbp)
    mov     %r12, S_R12(%rbp)
    mov     %r13, S_R13(%rbp)
    mov     %r14, S_R14(%rbp)
    mov     %r15, S_R15(%rbp)

    mov     %rdi, F_NX(%rbp)
    mov     %rsi, F_NY(%rbp)
    mov     %rdx, F_NZ(%rbp)
    mov     %rcx, F_IT(%rbp)
    mov     %r8,  F_B(%rbp)
    mov     %r9,  F_X(%rbp)
    mov     16(%rbp), %rax          /* work (7th arg) */
    mov     %rax, F_R(%rbp)

    mov     %rsi, %rcx
    imul    %rdx, %rcx
    mov     %rcx, F_NYNZ(%rbp)
    imul    %rdi, %rcx
    mov     %rcx, F_N(%rbp)

    lea     (%rax,%rcx,8), %rdx
    mov     %rdx, F_P(%rbp)
    lea     (%rdx,%rcx,8), %rdx
    mov     %rdx, F_Q(%rbp)

/* ---- q = A x ---- */
    mov     F_X(%rbp), %rsi
    mov     F_Q(%rbp), %rdi
    lea     .Lret0(%rip), %rax
    mov     %rax, F_RET(%rbp)
    jmp     LAPL
.Lret0:

/* ---- r = b - q ; p = r ; rr = r.r ---- */
    mov     F_N(%rbp), %rcx
    mov     F_R(%rbp), %rdi
    mov     F_P(%rbp), %r8
    mov     F_B(%rbp), %rsi
    mov     F_Q(%rbp), %rdx
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %xmm5, %xmm5, %xmm5
    xor     %rax, %rax
    mov     %rcx, %r10
    and     $-4, %r10
    jz      .Lr0_tail
.Lr0_vec:
    vmovupd (%rsi,%rax,8), %ymm0
    vsubpd  (%rdx,%rax,8), %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rax,8)
    vmovupd %ymm0, (%r8,%rax,8)
    vmulpd  %ymm0, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm4, %ymm4
    add     $4, %rax
    cmp     %r10, %rax
    jb      .Lr0_vec
.Lr0_tail:
    cmp     %rcx, %rax
    jae     .Lr0_red
.Lr0_s:
    vmovsd  (%rsi,%rax,8), %xmm0
    vsubsd  (%rdx,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rax,8)
    vmovsd  %xmm0, (%r8,%rax,8)
    vmulsd  %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm5, %xmm5
    inc     %rax
    cmp     %rcx, %rax
    jb      .Lr0_s
.Lr0_red:
    vextractf128 $1, %ymm4, %xmm0
    vaddpd  %xmm4, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, F_RR(%rbp)

/* ======================= main loop ======================= */
.Liter:
    mov     F_IT(%rbp), %rax
    test    %rax, %rax
    jle     .Lfinish
    dec     %rax
    mov     %rax, F_IT(%rbp)

    mov     F_P(%rbp), %rsi
    mov     F_Q(%rbp), %rdi
    lea     .Lret1(%rip), %rax
    mov     %rax, F_RET(%rbp)
    jmp     LAPL
.Lret1:

    /* pq = p . q */
    mov     F_N(%rbp), %rcx
    mov     F_P(%rbp), %rsi
    mov     F_Q(%rbp), %rdx
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %xmm5, %xmm5, %xmm5
    xor     %rax, %rax
    mov     %rcx, %r10
    and     $-4, %r10
    jz      .Ldot_tail
.Ldot_vec:
    vmovupd (%rsi,%rax,8), %ymm0
    vmulpd  (%rdx,%rax,8), %ymm0, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm4
    add     $4, %rax
    cmp     %r10, %rax
    jb      .Ldot_vec
.Ldot_tail:
    cmp     %rcx, %rax
    jae     .Ldot_red
.Ldot_s:
    vmovsd  (%rsi,%rax,8), %xmm0
    vmulsd  (%rdx,%rax,8), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm5, %xmm5
    inc     %rax
    cmp     %rcx, %rax
    jb      .Ldot_s
.Ldot_red:
    vextractf128 $1, %ymm4, %xmm0
    vaddpd  %xmm4, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm5, %xmm0, %xmm0

    /* alpha = rr / pq */
    vmovsd  F_RR(%rbp), %xmm1
    vdivsd  %xmm0, %xmm1, %xmm2
    vmovsd  %xmm2, F_ALPHA(%rbp)

    /* x += alpha*p ; r -= alpha*q ; newrr = r.r */
    vbroadcastsd F_ALPHA(%rbp), %ymm3
    mov     F_N(%rbp), %rcx
    mov     F_X(%rbp), %rdi
    mov     F_P(%rbp), %rsi
    mov     F_R(%rbp), %r8
    mov     F_Q(%rbp), %r9
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %xmm5, %xmm5, %xmm5
    xor     %rax, %rax
    mov     %rcx, %r10
    and     $-4, %r10
    jz      .Lupd_tail
.Lupd_vec:
    vmovupd (%rsi,%rax,8), %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vaddpd  (%rdi,%rax,8), %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rax,8)
    vmovupd (%r9,%rax,8), %ymm1
    vmulpd  %ymm3, %ymm1, %ymm1
    vmovupd (%r8,%rax,8), %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r8,%rax,8)
    vmulpd  %ymm2, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm4, %ymm4
    add     $4, %rax
    cmp     %r10, %rax
    jb      .Lupd_vec
.Lupd_tail:
    cmp     %rcx, %rax
    jae     .Lupd_red
.Lupd_s:
    vmovsd  (%rsi,%rax,8), %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    vaddsd  (%rdi,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rax,8)
    vmovsd  (%r9,%rax,8), %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1
    vmovsd  (%r8,%rax,8), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%rax,8)
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm5, %xmm5
    inc     %rax
    cmp     %rcx, %rax
    jb      .Lupd_s
.Lupd_red:
    vextractf128 $1, %ymm4, %xmm0
    vaddpd  %xmm4, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm5, %xmm0, %xmm0

    /* beta = newrr / rr ; rr = newrr */
    vmovsd  F_RR(%rbp), %xmm1
    vdivsd  %xmm1, %xmm0, %xmm2
    vmovsd  %xmm0, F_RR(%rbp)

    /* p = r + beta*p */
    vbroadcastsd %xmm2, %ymm3
    mov     F_N(%rbp), %rcx
    mov     F_P(%rbp), %rdi
    mov     F_R(%rbp), %rsi
    xor     %rax, %rax
    mov     %rcx, %r10
    and     $-4, %r10
    jz      .Lpv_tail
.Lpv_vec:
    vmovupd (%rdi,%rax,8), %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vaddpd  (%rsi,%rax,8), %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rax,8)
    add     $4, %rax
    cmp     %r10, %rax
    jb      .Lpv_vec
.Lpv_tail:
    cmp     %rcx, %rax
    jae     .Lpv_end
.Lpv_s:
    vmovsd  (%rdi,%rax,8), %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    vaddsd  (%rsi,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rax,8)
    inc     %rax
    cmp     %rcx, %rax
    jb      .Lpv_s
.Lpv_end:
    jmp     .Liter

.Lfinish:
    vmovsd  F_RR(%rbp), %xmm0
    vzeroupper

    mov     S_RBX(%rbp), %rbx
    mov     S_R12(%rbp), %r12
    mov     S_R13(%rbp), %r13
    mov     S_R14(%rbp), %r14
    mov     S_R15(%rbp), %r15

    mov     %rbp, %rsp
    pop     %rbp
    ret

/* ===================================================================
 * LAPL: dst(%rdi) = A * src(%rsi).  Entered by jmp, returns via
 *       jmp *F_RET(%rbp).  Clobbers rax,rbx,rcx,rdx,rsi,rdi,r8-r15,
 *       ymm0-7.
 * =================================================================== */
LAPL:
    mov     %rdi, %r13
    mov     %rsi, %r14
    mov     F_NZ(%rbp), %r12
    mov     F_NY(%rbp), %r15
    mov     F_NYNZ(%rbp), %rbx

    xor     %r11, %r11
.LA_i:
    xor     %r10, %r10
.LA_j:
    mov     %r11, %rax
    imul    %rbx, %rax
    mov     %r10, %rcx
    imul    %r12, %rcx
    add     %rcx, %rax
    lea     (%r13,%rax,8), %r8
    lea     (%r14,%rax,8), %r9

    vbroadcastsd .LC6(%rip), %ymm7

    cmp     $1, %r12
    jne     .LA_ge2
    vmovsd  (%r9), %xmm0
    vmulsd  %xmm7, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8)
    jmp     .LA_jm1
.LA_ge2:
    vmovsd  (%r9), %xmm0
    vmulsd  %xmm7, %xmm0, %xmm0
    vsubsd  8(%r9), %xmm0, %xmm0
    vmovsd  %xmm0, (%r8)

    mov     %r12, %rcx
    dec     %rcx
    vmovsd  (%r9,%rcx,8), %xmm0
    vmulsd  %xmm7, %xmm0, %xmm0
    mov     %rcx, %rdx
    dec     %rdx
    vsubsd  (%r9,%rdx,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%rcx,8)

    cmp     $2, %r12
    jle     .LA_jm1
    mov     $1, %rax
    mov     %r12, %rsi
    dec     %rsi
    mov     %rsi, %rdi
    sub     %rax, %rdi
    and     $-4, %rdi
    add     %rax, %rdi
    cmp     %rdi, %rax
    jae     .LA_ks
.LA_kv:
    vmovupd (%r9,%rax,8), %ymm0
    vmulpd  %ymm7, %ymm0, %ymm0
    vmovupd -8(%r9,%rax,8), %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%r9,%rax,8), %ymm2
    vsubpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%rax,8)
    add     $4, %rax
    cmp     %rdi, %rax
    jb      .LA_kv
.LA_ks:
    cmp     %rsi, %rax
    jae     .LA_jm1
.LA_ks1:
    vmovsd  (%r9,%rax,8), %xmm0
    vmulsd  %xmm7, %xmm0, %xmm0
    vsubsd  -8(%r9,%rax,8), %xmm0, %xmm0
    vsubsd  8(%r9,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%rax,8)
    inc     %rax
    cmp     %rsi, %rax
    jb      .LA_ks1

.LA_jm1:
    test    %r10, %r10
    je      .LA_jp1
    mov     %r12, %rdx
    neg     %rdx
    lea     (%r9,%rdx,8), %rsi
    mov     %r12, %rcx
    xor     %rax, %rax
    mov     %rcx, %rdi
    and     $-4, %rdi
    jz      .LA_jm1_t
.LA_jm1_v:
    vmovupd (%r8,%rax,8), %ymm0
    vsubpd  (%rsi,%rax,8), %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%rax,8)
    add     $4, %rax
    cmp     %rdi, %rax
    jb      .LA_jm1_v
.LA_jm1_t:
    cmp     %rcx, %rax
    jae     .LA_jp1
.LA_jm1_s:
    vmovsd  (%r8,%rax,8), %xmm0
    vsubsd  (%rsi,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%rax,8)
    inc     %rax
    cmp     %rcx, %rax
    jb      .LA_jm1_s

.LA_jp1:
    lea     1(%r10), %rax
    cmp     %r15, %rax
    jae     .LA_im1
    lea     (%r9,%r12,8), %rsi
    mov     %r12, %rcx
    xor     %rax, %rax
    mov     %rcx, %rdi
    and     $-4, %rdi
    jz      .LA_jp1_t
.LA_jp1_v:
    vmovupd (%r8,%rax,8), %ymm0
    vsubpd  (%rsi,%rax,8), %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%rax,8)
    add     $4, %rax
    cmp     %rdi, %rax
    jb      .LA_jp1_v
.LA_jp1_t:
    cmp     %rcx, %rax
    jae     .LA_im1
.LA_jp1_s:
    vmovsd  (%r8,%rax,8), %xmm0
    vsubsd  (%rsi,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%rax,8)
    inc     %rax
    cmp     %rcx, %rax
    jb      .LA_jp1_s

.LA_im1:
    test    %r11, %r11
    je      .LA_ip1
    mov     %rbx, %rdx
    neg     %rdx
    lea     (%r9,%rdx,8), %rsi
    mov     %r12, %rcx
    xor     %rax, %rax
    mov     %rcx, %rdi
    and     $-4, %rdi
    jz      .LA_im1_t
.LA_im1_v:
    vmovupd (%r8,%rax,8), %ymm0
    vsubpd  (%rsi,%rax,8), %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%rax,8)
    add     $4, %rax
    cmp     %rdi, %rax
    jb      .LA_im1_v
.LA_im1_t:
    cmp     %rcx, %rax
    jae     .LA_ip1
.LA_im1_s:
    vmovsd  (%r8,%rax,8), %xmm0
    vsubsd  (%rsi,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%rax,8)
    inc     %rax
    cmp     %rcx, %rax
    jb      .LA_im1_s

.LA_ip1:
    lea     1(%r11), %rax
    cmp     F_NX(%rbp), %rax
    jae     .LA_rowdone
    lea     (%r9,%rbx,8), %rsi
    mov     %r12, %rcx
    xor     %rax, %rax
    mov     %rcx, %rdi
    and     $-4, %rdi
    jz      .LA_ip1_t
.LA_ip1_v:
    vmovupd (%r8,%rax,8), %ymm0
    vsubpd  (%rsi,%rax,8), %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%rax,8)
    add     $4, %rax
    cmp     %rdi, %rax
    jb      .LA_ip1_v
.LA_ip1_t:
    cmp     %rcx, %rax
    jae     .LA_rowdone
.LA_ip1_s:
    vmovsd  (%r8,%rax,8), %xmm0
    vsubsd  (%rsi,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%rax,8)
    inc     %rax
    cmp     %rcx, %rax
    jb      .LA_ip1_s

.LA_rowdone:
    inc     %r10
    cmp     %r15, %r10
    jb      .LA_j
    inc     %r11
    cmp     F_NX(%rbp), %r11
    jb      .LA_i

    jmp     *F_RET(%rbp)

    .size   cg, .-cg

    .section .rodata
    .align  8
.LC6:
    .double 6.0
