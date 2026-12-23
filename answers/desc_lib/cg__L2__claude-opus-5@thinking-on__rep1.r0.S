/* conjugate gradient, 7-point Laplacian, x86-64 SysV, AVX2 (no FMA, no AVX-512) */

    .text
    .globl cg
    .type   cg, @function

/* ---- stack frame layout (relative to %rbp) ---- */
    .set S_NX,    -48
    .set S_NY,    -56
    .set S_NZ,    -64
    .set S_NYNZ,  -72
    .set S_N,     -80
    .set S_ITERS, -88
    .set S_B,     -96
    .set S_X,    -104
    .set S_R,    -112
    .set S_P,    -120
    .set S_AP,   -128
    .set S_RR,   -136
    .set S_U,    -144
    .set S_OUT,  -152

/* =======================================================================
   APPLY_A :  OUT[.] = A * U[.]     (U and OUT taken from S_U / S_OUT)
   clobbers: rax,rbx,rcx,rdx,rsi,rdi,r9,r10,r11,r12,r13,r14,r15,
             ymm0-ymm3, ymm15
   ======================================================================= */
.macro APPLY_A
    mov     S_NYNZ(%rbp), %rsi
    shl     $3, %rsi                  /* nynz*8 */
    mov     S_NZ(%rbp), %rdi
    shl     $3, %rdi                  /* nz*8   */
    mov     S_U(%rbp), %r14           /* current u row */
    mov     S_OUT(%rbp), %r15         /* current out row */
    xor     %r12, %r12                /* i */
.Laa_i_\@:
    xor     %r13, %r13                /* j */
.Laa_j_\@:
    xor     %eax, %eax                /* mc = number of missing neighbours */

    /* ---- p_im -> rbx ---- */
    mov     %r14, %rbx
    test    %r12, %r12
    jz      .Laa_n1_\@
    sub     %rsi, %rbx
    jmp     .Laa_n2_\@
.Laa_n1_\@:
    inc     %rax
.Laa_n2_\@:
    /* ---- p_ip -> r10 ---- */
    mov     %r14, %r10
    lea     1(%r12), %rcx
    cmp     S_NX(%rbp), %rcx
    jge     .Laa_n3_\@
    add     %rsi, %r10
    jmp     .Laa_n4_\@
.Laa_n3_\@:
    inc     %rax
.Laa_n4_\@:
    /* ---- p_jm -> r11 ---- */
    mov     %r14, %r11
    test    %r13, %r13
    jz      .Laa_n5_\@
    sub     %rdi, %r11
    jmp     .Laa_n6_\@
.Laa_n5_\@:
    inc     %rax
.Laa_n6_\@:
    /* ---- p_jp -> r9 ---- */
    mov     %r14, %r9
    lea     1(%r13), %rcx
    cmp     S_NY(%rbp), %rcx
    jge     .Laa_n7_\@
    add     %rdi, %r9
    jmp     .Laa_n8_\@
.Laa_n7_\@:
    inc     %rax
.Laa_n8_\@:
    /* d = 6 + mc , broadcast */
    lea     .Ldtab(%rip), %rcx
    vbroadcastsd (%rcx,%rax,8), %ymm15

    /* ---------------- k = 0 ---------------- */
    vmovsd  (%r14), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  (%rbx), %xmm1
    vaddsd  (%r10), %xmm1, %xmm1
    vaddsd  (%r11), %xmm1, %xmm1
    vaddsd  (%r9), %xmm1, %xmm1
    cmpq    $1, S_NZ(%rbp)
    je      .Laa_k0d_\@
    vaddsd  8(%r14), %xmm1, %xmm1
.Laa_k0d_\@:
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15)

    cmpq    $1, S_NZ(%rbp)
    je      .Laa_rowdone_\@

    /* ---------------- k = nz-1 ---------------- */
    mov     %rdi, %rdx
    sub     $8, %rdx
    vmovsd  (%r14,%rdx), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  (%rbx,%rdx), %xmm1
    vaddsd  (%r10,%rdx), %xmm1, %xmm1
    vaddsd  (%r11,%rdx), %xmm1, %xmm1
    vaddsd  (%r9,%rdx), %xmm1, %xmm1
    vaddsd  -8(%r14,%rdx), %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15,%rdx)

    /* ---------------- k = 1 .. nz-2 ---------------- */
    mov     S_NZ(%rbp), %rcx
    sub     $2, %rcx
    jle     .Laa_rowdone_\@
    mov     $8, %rdx
.Laa_v4_\@:
    cmp     $4, %rcx
    jl      .Laa_v1_\@
    vmovupd (%r14,%rdx), %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd (%rbx,%rdx), %ymm1
    vaddpd  (%r10,%rdx), %ymm1, %ymm1
    vmovupd (%r11,%rdx), %ymm2
    vaddpd  (%r9,%rdx), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd -8(%r14,%rdx), %ymm3
    vaddpd  8(%r14,%rdx), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r15,%rdx)
    add     $32, %rdx
    sub     $4, %rcx
    jmp     .Laa_v4_\@
.Laa_v1_\@:
    test    %rcx, %rcx
    jz      .Laa_rowdone_\@
    vmovsd  (%r14,%rdx), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  (%rbx,%rdx), %xmm1
    vaddsd  (%r10,%rdx), %xmm1, %xmm1
    vmovsd  (%r11,%rdx), %xmm2
    vaddsd  (%r9,%rdx), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  -8(%r14,%rdx), %xmm3
    vaddsd  8(%r14,%rdx), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15,%rdx)
    add     $8, %rdx
    dec     %rcx
    jmp     .Laa_v1_\@

.Laa_rowdone_\@:
    add     %rdi, %r14
    add     %rdi, %r15
    inc     %r13
    cmp     S_NY(%rbp), %r13
    jl      .Laa_j_\@
    inc     %r12
    cmp     S_NX(%rbp), %r12
    jl      .Laa_i_\@
.endm

/* =======================================================================
   double cg(long nx, long ny, long nz, long iters,
             const double *b, double *x, double *work)
   ======================================================================= */
cg:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $184, %rsp

    mov     %rdi, S_NX(%rbp)
    mov     %rsi, S_NY(%rbp)
    mov     %rdx, S_NZ(%rbp)
    mov     %rcx, S_ITERS(%rbp)
    mov     %r8,  S_B(%rbp)
    mov     %r9,  S_X(%rbp)

    mov     %rsi, %r10
    imul    %rdx, %r10                /* nynz */
    mov     %r10, S_NYNZ(%rbp)
    mov     %r10, %r11
    imul    %rdi, %r11                /* n */
    mov     %r11, S_N(%rbp)

    mov     16(%rbp), %rax            /* work */
    mov     %rax, S_R(%rbp)
    lea     (%rax,%r11,8), %rcx
    mov     %rcx, S_P(%rbp)
    lea     (%rcx,%r11,8), %rcx
    mov     %rcx, S_AP(%rbp)

    /* ---- Ap = A*x ---- */
    mov     S_X(%rbp), %rax
    mov     %rax, S_U(%rbp)
    mov     S_AP(%rbp), %rax
    mov     %rax, S_OUT(%rbp)
    APPLY_A

    /* ---- r = b - Ap ; p = r ; rr = r'r ---- */
    mov     S_B(%rbp), %rdi
    mov     S_AP(%rbp), %rsi
    mov     S_R(%rbp), %r8
    mov     S_P(%rbp), %r9
    mov     S_N(%rbp), %rcx
    xor     %rdx, %rdx
    vxorpd  %ymm4, %ymm4, %ymm4
.Linit4:
    cmp     $4, %rcx
    jl      .Linith
    vmovupd (%rdi,%rdx), %ymm0
    vsubpd  (%rsi,%rdx), %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%rdx)
    vmovupd %ymm0, (%r9,%rdx)
    vmulpd  %ymm0, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm4, %ymm4
    add     $32, %rdx
    sub     $4, %rcx
    jmp     .Linit4
.Linith:
    vextractf128 $1, %ymm4, %xmm1
    vaddpd  %xmm1, %xmm4, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
.Linit1:
    test    %rcx, %rcx
    jz      .Linitd
    vmovsd  (%rdi,%rdx), %xmm2
    vsubsd  (%rsi,%rdx), %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%rdx)
    vmovsd  %xmm2, (%r9,%rdx)
    vmulsd  %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    add     $8, %rdx
    dec     %rcx
    jmp     .Linit1
.Linitd:
    vmovsd  %xmm0, S_RR(%rbp)

/* ------------------------- main CG loop ------------------------- */
.Lmain:
    cmpq    $0, S_ITERS(%rbp)
    jle     .Lend

    /* Ap = A*p */
    mov     S_P(%rbp), %rax
    mov     %rax, S_U(%rbp)
    mov     S_AP(%rbp), %rax
    mov     %rax, S_OUT(%rbp)
    APPLY_A

    /* pAp = p'Ap */
    mov     S_P(%rbp), %rdi
    mov     S_AP(%rbp), %rsi
    mov     S_N(%rbp), %rcx
    xor     %rdx, %rdx
    vxorpd  %ymm4, %ymm4, %ymm4
.Ldot4:
    cmp     $4, %rcx
    jl      .Ldoth
    vmovupd (%rdi,%rdx), %ymm0
    vmulpd  (%rsi,%rdx), %ymm0, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm4
    add     $32, %rdx
    sub     $4, %rcx
    jmp     .Ldot4
.Ldoth:
    vextractf128 $1, %ymm4, %xmm1
    vaddpd  %xmm1, %xmm4, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
.Ldot1:
    test    %rcx, %rcx
    jz      .Ldotd
    vmovsd  (%rdi,%rdx), %xmm2
    vmulsd  (%rsi,%rdx), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    add     $8, %rdx
    dec     %rcx
    jmp     .Ldot1
.Ldotd:
    /* alpha = rr / pAp */
    vmovsd  S_RR(%rbp), %xmm1
    vdivsd  %xmm0, %xmm1, %xmm1
    vbroadcastsd %xmm1, %ymm13

    /* x += alpha*p ; r -= alpha*Ap ; rr_new = r'r */
    mov     S_X(%rbp), %rdi
    mov     S_P(%rbp), %rsi
    mov     S_R(%rbp), %r8
    mov     S_AP(%rbp), %r9
    mov     S_N(%rbp), %rcx
    xor     %rdx, %rdx
    vxorpd  %ymm4, %ymm4, %ymm4
.Lupd4:
    cmp     $4, %rcx
    jl      .Lupdh
    vmovupd (%rsi,%rdx), %ymm0
    vmulpd  %ymm13, %ymm0, %ymm0
    vmovupd (%rdi,%rdx), %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi,%rdx)
    vmovupd (%r9,%rdx), %ymm2
    vmulpd  %ymm13, %ymm2, %ymm2
    vmovupd (%r8,%rdx), %ymm3
    vsubpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rdx)
    vmulpd  %ymm3, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm4, %ymm4
    add     $32, %rdx
    sub     $4, %rcx
    jmp     .Lupd4
.Lupdh:
    vextractf128 $1, %ymm4, %xmm1
    vaddpd  %xmm1, %xmm4, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
.Lupd1:
    test    %rcx, %rcx
    jz      .Lupdd
    vmovsd  (%rsi,%rdx), %xmm1
    vmulsd  %xmm13, %xmm1, %xmm1
    vaddsd  (%rdi,%rdx), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi,%rdx)
    vmovsd  (%r9,%rdx), %xmm2
    vmulsd  %xmm13, %xmm2, %xmm2
    vmovsd  (%r8,%rdx), %xmm3
    vsubsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rdx)
    vmulsd  %xmm3, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    add     $8, %rdx
    dec     %rcx
    jmp     .Lupd1
.Lupdd:
    /* beta = rr_new / rr_old ; rr = rr_new */
    vmovsd  S_RR(%rbp), %xmm1
    vmovsd  %xmm0, S_RR(%rbp)
    vdivsd  %xmm1, %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm13

    /* p = r + beta*p */
    mov     S_P(%rbp), %rdi
    mov     S_R(%rbp), %rsi
    mov     S_N(%rbp), %rcx
    xor     %rdx, %rdx
.Lpu4:
    cmp     $4, %rcx
    jl      .Lpu1
    vmovupd (%rdi,%rdx), %ymm0
    vmulpd  %ymm13, %ymm0, %ymm0
    vaddpd  (%rsi,%rdx), %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rdx)
    add     $32, %rdx
    sub     $4, %rcx
    jmp     .Lpu4
.Lpu1:
    test    %rcx, %rcx
    jz      .Lpud
    vmovsd  (%rdi,%rdx), %xmm0
    vmulsd  %xmm13, %xmm0, %xmm0
    vaddsd  (%rsi,%rdx), %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rdx)
    add     $8, %rdx
    dec     %rcx
    jmp     .Lpu1
.Lpud:
    decq    S_ITERS(%rbp)
    jmp     .Lmain

.Lend:
    vmovsd  S_RR(%rbp), %xmm0
    vzeroupper
    add     $184, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   cg, .-cg

    .section .rodata.cst8,"aM",@progbits,8
    .align  32
.Ldtab:
    .double 6.0
    .double 7.0
    .double 8.0
    .double 9.0
    .double 10.0

    .section .note.GNU-stack,"",@progbits
