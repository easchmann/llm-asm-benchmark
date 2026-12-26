/* call-id: 016890 */
/* void mm3(long ni, long nj, long nk, long nl, long nm,
            double *E, const double *A, const double *B,
            double *F, const double *C, const double *D, double *G)
   E = A*B   (ni x nj = ni x nk * nk x nj)
   F = C*D   (nj x nl = nj x nm * nm x nl)
   G = E*F   (ni x nl = ni x nj * nj x nl)                            */

        .text

/* ---- frame slot layout (offsets from %rsp inside the body) ---- */
        .equ    S_NI,     0
        .equ    S_NJ,     8
        .equ    S_NK,    16
        .equ    S_NL,    24
        .equ    S_NM,    32
        .equ    S_E,     40
        .equ    S_A,     48
        .equ    S_B,     56
        .equ    S_F,     64
        .equ    S_C,     72
        .equ    S_D,     80
        .equ    S_G,     88
        .equ    S_PANOFF, 96
        .equ    S_PANW,  104
        .equ    S_PANREM,112
        .equ    FRAME,   128

/* ================================================================
   MM  M, N, K, PA, PB, PC    (all args are frame slot offsets)
   computes  PC[M x N] = PA[M x K] * PB[K x N]   (row major)

   register usage inside the macro:
     rsi = N          rdx = K          r8  = B base
     r12 = N*8        r13 = K*8       r9  = 3*N*8      r10 = 3*K*8
     r14 = rows left  r15 = C row ptr  rbp = A row ptr
     r11 = C elt ptr  rdi = B elt ptr  rax = A elt ptr
     rcx = cols left  rbx = k counter
   ================================================================ */
        .macro  MM M, N, K, PA, PB, PC
        mov     \N(%rsp), %rsi
        mov     \K(%rsp), %rdx
        mov     \PB(%rsp), %r8
        mov     %rsi, %r12
        shlq    $3, %r12                        /* N*8 */
        mov     %rdx, %r13
        shlq    $3, %r13                        /* K*8 */
        lea     (%r12,%r12,2), %r9              /* 3*N*8 */
        lea     (%r13,%r13,2), %r10             /* 3*K*8 */
        movq    $0, S_PANOFF(%rsp)
        mov     %rsi, S_PANREM(%rsp)

/* ---------------- loop over column panels ---------------- */
.Lmm\@_panel:
        mov     S_PANREM(%rsp), %rax
        cmp     $128, %rax
        jbe     .Lmm\@_pwok
        mov     $128, %rax
.Lmm\@_pwok:
        mov     %rax, S_PANW(%rsp)
        mov     \PC(%rsp), %r15
        mov     \PA(%rsp), %rbp
        mov     \M(%rsp), %r14

/* ---------------- 4 rows at a time ---------------- */
.Lmm\@_i4:
        cmp     $4, %r14
        jb      .Lmm\@_itail
        mov     %r15, %r11
        add     S_PANOFF(%rsp), %r11
        mov     S_PANW(%rsp), %rcx

/* ------- 4 x 8 tile ------- */
.Lmm\@_j8:
        cmp     $8, %rcx
        jb      .Lmm\@_j4
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7
        mov     %rbp, %rax
        mov     %r11, %rdi
        sub     %r15, %rdi
        add     %r8, %rdi                       /* B + column offset */
        mov     %rdx, %rbx
.Lmm\@_k8:
        vmovupd (%rdi), %ymm8
        vmovupd 32(%rdi), %ymm9
        vbroadcastsd (%rax), %ymm10
        vbroadcastsd (%rax,%r13), %ymm11
        vbroadcastsd (%rax,%r13,2), %ymm12
        vbroadcastsd (%rax,%r10), %ymm13
        vmulpd  %ymm8, %ymm10, %ymm14
        vmulpd  %ymm9, %ymm10, %ymm15
        vaddpd  %ymm14, %ymm0, %ymm0
        vaddpd  %ymm15, %ymm1, %ymm1
        vmulpd  %ymm8, %ymm11, %ymm14
        vmulpd  %ymm9, %ymm11, %ymm15
        vaddpd  %ymm14, %ymm2, %ymm2
        vaddpd  %ymm15, %ymm3, %ymm3
        vmulpd  %ymm8, %ymm12, %ymm14
        vmulpd  %ymm9, %ymm12, %ymm15
        vaddpd  %ymm14, %ymm4, %ymm4
        vaddpd  %ymm15, %ymm5, %ymm5
        vmulpd  %ymm8, %ymm13, %ymm14
        vmulpd  %ymm9, %ymm13, %ymm15
        vaddpd  %ymm14, %ymm6, %ymm6
        vaddpd  %ymm15, %ymm7, %ymm7
        add     $8, %rax
        add     %r12, %rdi
        dec     %rbx
        jnz     .Lmm\@_k8
        vmovupd %ymm0, (%r11)
        vmovupd %ymm1, 32(%r11)
        vmovupd %ymm2, (%r11,%r12)
        vmovupd %ymm3, 32(%r11,%r12)
        vmovupd %ymm4, (%r11,%r12,2)
        vmovupd %ymm5, 32(%r11,%r12,2)
        vmovupd %ymm6, (%r11,%r9)
        vmovupd %ymm7, 32(%r11,%r9)
        add     $64, %r11
        sub     $8, %rcx
        jmp     .Lmm\@_j8

/* ------- 4 x 4 tile ------- */
.Lmm\@_j4:
        cmp     $4, %rcx
        jb      .Lmm\@_j1
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm6, %ymm6, %ymm6
        mov     %rbp, %rax
        mov     %r11, %rdi
        sub     %r15, %rdi
        add     %r8, %rdi
        mov     %rdx, %rbx
.Lmm\@_k4:
        vmovupd (%rdi), %ymm8
        vbroadcastsd (%rax), %ymm10
        vbroadcastsd (%rax,%r13), %ymm11
        vbroadcastsd (%rax,%r13,2), %ymm12
        vbroadcastsd (%rax,%r10), %ymm13
        vmulpd  %ymm8, %ymm10, %ymm14
        vaddpd  %ymm14, %ymm0, %ymm0
        vmulpd  %ymm8, %ymm11, %ymm15
        vaddpd  %ymm15, %ymm2, %ymm2
        vmulpd  %ymm8, %ymm12, %ymm14
        vaddpd  %ymm14, %ymm4, %ymm4
        vmulpd  %ymm8, %ymm13, %ymm15
        vaddpd  %ymm15, %ymm6, %ymm6
        add     $8, %rax
        add     %r12, %rdi
        dec     %rbx
        jnz     .Lmm\@_k4
        vmovupd %ymm0, (%r11)
        vmovupd %ymm2, (%r11,%r12)
        vmovupd %ymm4, (%r11,%r12,2)
        vmovupd %ymm6, (%r11,%r9)
        add     $32, %r11
        sub     $4, %rcx

/* ------- 4 x 1 tail ------- */
.Lmm\@_j1:
        test    %rcx, %rcx
        jz      .Lmm\@_jdone
.Lmm\@_j1loop:
        vxorpd  %xmm0, %xmm0, %xmm0
        vxorpd  %xmm2, %xmm2, %xmm2
        vxorpd  %xmm4, %xmm4, %xmm4
        vxorpd  %xmm6, %xmm6, %xmm6
        mov     %rbp, %rax
        mov     %r11, %rdi
        sub     %r15, %rdi
        add     %r8, %rdi
        mov     %rdx, %rbx
.Lmm\@_k1:
        vmovsd  (%rdi), %xmm8
        vmulsd  (%rax), %xmm8, %xmm14
        vaddsd  %xmm14, %xmm0, %xmm0
        vmulsd  (%rax,%r13), %xmm8, %xmm15
        vaddsd  %xmm15, %xmm2, %xmm2
        vmulsd  (%rax,%r13,2), %xmm8, %xmm14
        vaddsd  %xmm14, %xmm4, %xmm4
        vmulsd  (%rax,%r10), %xmm8, %xmm15
        vaddsd  %xmm15, %xmm6, %xmm6
        add     $8, %rax
        add     %r12, %rdi
        dec     %rbx
        jnz     .Lmm\@_k1
        vmovsd  %xmm0, (%r11)
        vmovsd  %xmm2, (%r11,%r12)
        vmovsd  %xmm4, (%r11,%r12,2)
        vmovsd  %xmm6, (%r11,%r9)
        add     $8, %r11
        dec     %rcx
        jnz     .Lmm\@_j1loop
.Lmm\@_jdone:
        lea     (%r15,%r12,4), %r15
        lea     (%rbp,%r13,4), %rbp
        sub     $4, %r14
        jmp     .Lmm\@_i4

/* ---------------- leftover rows, one at a time ---------------- */
.Lmm\@_itail:
        test    %r14, %r14
        jz      .Lmm\@_pnext
.Lmm\@_i1:
        mov     %r15, %r11
        add     S_PANOFF(%rsp), %r11
        mov     S_PANW(%rsp), %rcx
.Lmm\@_s8:
        cmp     $8, %rcx
        jb      .Lmm\@_s4
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        mov     %rbp, %rax
        mov     %r11, %rdi
        sub     %r15, %rdi
        add     %r8, %rdi
        mov     %rdx, %rbx
.Lmm\@_s8k:
        vbroadcastsd (%rax), %ymm10
        vmulpd  (%rdi), %ymm10, %ymm14
        vmulpd  32(%rdi), %ymm10, %ymm15
        vaddpd  %ymm14, %ymm0, %ymm0
        vaddpd  %ymm15, %ymm1, %ymm1
        add     $8, %rax
        add     %r12, %rdi
        dec     %rbx
        jnz     .Lmm\@_s8k
        vmovupd %ymm0, (%r11)
        vmovupd %ymm1, 32(%r11)
        add     $64, %r11
        sub     $8, %rcx
        jmp     .Lmm\@_s8
.Lmm\@_s4:
        cmp     $4, %rcx
        jb      .Lmm\@_s1
        vxorpd  %ymm0, %ymm0, %ymm0
        mov     %rbp, %rax
        mov     %r11, %rdi
        sub     %r15, %rdi
        add     %r8, %rdi
        mov     %rdx, %rbx
.Lmm\@_s4k:
        vbroadcastsd (%rax), %ymm10
        vmulpd  (%rdi), %ymm10, %ymm14
        vaddpd  %ymm14, %ymm0, %ymm0
        add     $8, %rax
        add     %r12, %rdi
        dec     %rbx
        jnz     .Lmm\@_s4k
        vmovupd %ymm0, (%r11)
        add     $32, %r11
        sub     $4, %rcx
.Lmm\@_s1:
        test    %rcx, %rcx
        jz      .Lmm\@_s1done
.Lmm\@_s1loop:
        vxorpd  %xmm0, %xmm0, %xmm0
        mov     %rbp, %rax
        mov     %r11, %rdi
        sub     %r15, %rdi
        add     %r8, %rdi
        mov     %rdx, %rbx
.Lmm\@_s1k:
        vmovsd  (%rdi), %xmm8
        vmulsd  (%rax), %xmm8, %xmm14
        vaddsd  %xmm14, %xmm0, %xmm0
        add     $8, %rax
        add     %r12, %rdi
        dec     %rbx
        jnz     .Lmm\@_s1k
        vmovsd  %xmm0, (%r11)
        add     $8, %r11
        dec     %rcx
        jnz     .Lmm\@_s1loop
.Lmm\@_s1done:
        add     %r12, %r15
        add     %r13, %rbp
        dec     %r14
        jnz     .Lmm\@_i1

/* ---------------- next column panel ---------------- */
.Lmm\@_pnext:
        mov     S_PANW(%rsp), %rax
        mov     %rax, %rbx
        shlq    $3, %rbx
        add     %rbx, S_PANOFF(%rsp)
        sub     %rax, S_PANREM(%rsp)
        jnz     .Lmm\@_panel
        .endm

/* ================================================================ */
        .globl  mm3
        .type   mm3, @function
mm3:
        push    %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $FRAME, %rsp

        mov     %rdi, S_NI(%rsp)                /* ni */
        mov     %rsi, S_NJ(%rsp)                /* nj */
        mov     %rdx, S_NK(%rsp)                /* nk */
        mov     %rcx, S_NL(%rsp)                /* nl */
        mov     %r8,  S_NM(%rsp)                /* nm */
        mov     %r9,  S_E(%rsp)                 /* E  */
        mov     184(%rsp), %rax                 /* A  */
        mov     %rax, S_A(%rsp)
        mov     192(%rsp), %rax                 /* B  */
        mov     %rax, S_B(%rsp)
        mov     200(%rsp), %rax                 /* F  */
        mov     %rax, S_F(%rsp)
        mov     208(%rsp), %rax                 /* C  */
        mov     %rax, S_C(%rsp)
        mov     216(%rsp), %rax                 /* D  */
        mov     %rax, S_D(%rsp)
        mov     224(%rsp), %rax                 /* G  */
        mov     %rax, S_G(%rsp)

        /* E(ni x nj) = A(ni x nk) * B(nk x nj) */
        MM      S_NI, S_NJ, S_NK, S_A, S_B, S_E
        /* F(nj x nl) = C(nj x nm) * D(nm x nl) */
        MM      S_NJ, S_NL, S_NM, S_C, S_D, S_F
        /* G(ni x nl) = E(ni x nj) * F(nj x nl) */
        MM      S_NI, S_NL, S_NJ, S_E, S_F, S_G

        vzeroupper
        add     $FRAME, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret
        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
