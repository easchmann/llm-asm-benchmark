/* x86-64 AT&T syntax implementation of:
 *
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * SysV AMD64 calling convention.
 * No external calls are made; everything is inlined using GAS macros
 * so there is no runtime "call" to any other function.
 */

        .section .rodata
        .align 8
six_const:
        .double 6.0

        .text
        .globl cg
        .type cg,@function

/* ---- stack frame slot offsets (relative to %rsp after prologue) ---- */
        .equ OFF_NX,     0
        .equ OFF_NY,     8
        .equ OFF_NZ,     16
        .equ OFF_ITERS,  24
        .equ OFF_B,      32
        .equ OFF_X,      40
        .equ OFF_WORK,   48
        .equ OFF_N,      56
        .equ OFF_NYNZ8,  64
        .equ OFF_NZ8,    72
        .equ OFF_R,      80
        .equ OFF_P,      88
        .equ OFF_Q,      96
        .equ OFF_RR,     104
        .equ OFF_RRNEW,  112
        .equ OFF_ALPHA,  120
        .equ OFF_BETA,   128
        .equ OFF_PQ,     136
        .equ OFF_I,      144
        .equ OFF_J,      152
        .equ OFF_K,      160
        .equ OFF_CP,     168
        .equ OFF_OP,     176
        .equ OFF_IT,     184
        .equ FRAME_SIZE, 192

/* ---------------------------------------------------------------------
 * APPLY srcoff, dstoff
 *   v = apply(nx,ny,nz,u)  where u pointer is loaded from srcoff(%rsp),
 *   v pointer is loaded from dstoff(%rsp).
 * --------------------------------------------------------------------- */
        .macro APPLY srcoff, dstoff
        mov     \srcoff(%rsp), %r8
        mov     \dstoff(%rsp), %r9
        movq    $0, OFF_I(%rsp)
        movq    $0, OFF_J(%rsp)
        movq    $0, OFF_K(%rsp)
        mov     %r8, OFF_CP(%rsp)
        mov     %r9, OFF_OP(%rsp)

.Lapply_i\@:
        mov     OFF_I(%rsp), %r10
        cmp     OFF_NX(%rsp), %r10
        jge     .Lapply_idone\@
        movq    $0, OFF_J(%rsp)

.Lapply_j\@:
        mov     OFF_J(%rsp), %r11
        cmp     OFF_NY(%rsp), %r11
        jge     .Lapply_jdone\@
        movq    $0, OFF_K(%rsp)

.Lapply_k\@:
        mov     OFF_K(%rsp), %rax
        cmp     OFF_NZ(%rsp), %rax
        jge     .Lapply_kdone\@

        mov     OFF_CP(%rsp), %rdi
        mov     OFF_OP(%rsp), %rsi

        movsd   (%rdi), %xmm0
        movsd   six_const(%rip), %xmm1
        mulsd   %xmm1, %xmm0

        /* i > 0 */
        mov     OFF_I(%rsp), %r10
        test    %r10, %r10
        jz      .Lapply_is1\@
        mov     OFF_NYNZ8(%rsp), %rdx
        mov     %rdi, %rcx
        sub     %rdx, %rcx
        movsd   (%rcx), %xmm1
        subsd   %xmm1, %xmm0
.Lapply_is1\@:
        /* i < nx-1 */
        mov     OFF_I(%rsp), %r10
        mov     OFF_NX(%rsp), %r11
        dec     %r11
        cmp     %r11, %r10
        jge     .Lapply_is2\@
        mov     OFF_NYNZ8(%rsp), %rdx
        mov     %rdi, %rcx
        add     %rdx, %rcx
        movsd   (%rcx), %xmm1
        subsd   %xmm1, %xmm0
.Lapply_is2\@:
        /* j > 0 */
        mov     OFF_J(%rsp), %r10
        test    %r10, %r10
        jz      .Lapply_js1\@
        mov     OFF_NZ8(%rsp), %rdx
        mov     %rdi, %rcx
        sub     %rdx, %rcx
        movsd   (%rcx), %xmm1
        subsd   %xmm1, %xmm0
.Lapply_js1\@:
        /* j < ny-1 */
        mov     OFF_J(%rsp), %r10
        mov     OFF_NY(%rsp), %r11
        dec     %r11
        cmp     %r11, %r10
        jge     .Lapply_js2\@
        mov     OFF_NZ8(%rsp), %rdx
        mov     %rdi, %rcx
        add     %rdx, %rcx
        movsd   (%rcx), %xmm1
        subsd   %xmm1, %xmm0
.Lapply_js2\@:
        /* k > 0 */
        mov     OFF_K(%rsp), %r10
        test    %r10, %r10
        jz      .Lapply_ks1\@
        movsd   -8(%rdi), %xmm1
        subsd   %xmm1, %xmm0
.Lapply_ks1\@:
        /* k < nz-1 */
        mov     OFF_K(%rsp), %r10
        mov     OFF_NZ(%rsp), %r11
        dec     %r11
        cmp     %r11, %r10
        jge     .Lapply_ks2\@
        movsd   8(%rdi), %xmm1
        subsd   %xmm1, %xmm0
.Lapply_ks2\@:

        movsd   %xmm0, (%rsi)

        add     $8, %rdi
        add     $8, %rsi
        mov     %rdi, OFF_CP(%rsp)
        mov     %rsi, OFF_OP(%rsp)

        mov     OFF_K(%rsp), %rax
        inc     %rax
        mov     %rax, OFF_K(%rsp)
        jmp     .Lapply_k\@

.Lapply_kdone\@:
        mov     OFF_J(%rsp), %rax
        inc     %rax
        mov     %rax, OFF_J(%rsp)
        jmp     .Lapply_j\@

.Lapply_jdone\@:
        mov     OFF_I(%rsp), %rax
        inc     %rax
        mov     %rax, OFF_I(%rsp)
        jmp     .Lapply_i\@

.Lapply_idone\@:
        .endm

/* ---------------------------------------------------------------------
 * DOT aoff, boff, resoff
 *   resoff(%rsp) = dot(n, *aoff(%rsp), *boff(%rsp))
 * --------------------------------------------------------------------- */
        .macro DOT aoff, boff, resoff
        mov     \aoff(%rsp), %rdi
        mov     \boff(%rsp), %rsi
        mov     OFF_N(%rsp), %rcx
        pxor    %xmm0, %xmm0
        test    %rcx, %rcx
        jz      .Ldot_done\@
.Ldot_loop\@:
        movsd   (%rdi), %xmm1
        mulsd   (%rsi), %xmm1
        addsd   %xmm1, %xmm0
        add     $8, %rdi
        add     $8, %rsi
        dec     %rcx
        jnz     .Ldot_loop\@
.Ldot_done\@:
        movsd   %xmm0, \resoff(%rsp)
        .endm

/* ======================================================================
 * double cg(long nx, long ny, long nz, long iters,
 *            const double *b, double *x, double *work)
 * ====================================================================== */
cg:
        mov     8(%rsp), %rax          /* 7th arg: work (stack) */
        sub     $FRAME_SIZE, %rsp

        mov     %rdi, OFF_NX(%rsp)
        mov     %rsi, OFF_NY(%rsp)
        mov     %rdx, OFF_NZ(%rsp)
        mov     %rcx, OFF_ITERS(%rsp)
        mov     %r8,  OFF_B(%rsp)
        mov     %r9,  OFF_X(%rsp)
        mov     %rax, OFF_WORK(%rsp)

        /* n = nx*ny*nz */
        mov     OFF_NX(%rsp), %rax
        imul    OFF_NY(%rsp), %rax
        imul    OFF_NZ(%rsp), %rax
        mov     %rax, OFF_N(%rsp)

        /* nynz8 = ny*nz*8 */
        mov     OFF_NY(%rsp), %rax
        imul    OFF_NZ(%rsp), %rax
        shl     $3, %rax
        mov     %rax, OFF_NYNZ8(%rsp)

        /* nz8 = nz*8 */
        mov     OFF_NZ(%rsp), %rax
        shl     $3, %rax
        mov     %rax, OFF_NZ8(%rsp)

        /* r = work ; p = work+n ; q = work+2n  (element pointers) */
        mov     OFF_WORK(%rsp), %rax
        mov     %rax, OFF_R(%rsp)
        mov     OFF_N(%rsp), %rcx
        shl     $3, %rcx
        mov     %rax, %rdx
        add     %rcx, %rdx
        mov     %rdx, OFF_P(%rsp)
        add     %rcx, %rdx
        mov     %rdx, OFF_Q(%rsp)

        /* q = apply(x) */
        APPLY   OFF_X, OFF_Q

        /* r[i] = b[i]-q[i]; p[i] = r[i] */
        mov     OFF_B(%rsp), %rdi
        mov     OFF_Q(%rsp), %rsi
        mov     OFF_R(%rsp), %rdx
        mov     OFF_P(%rsp), %rcx
        mov     OFF_N(%rsp), %r8
        test    %r8, %r8
        jz      .Lskip1
.Lloop1:
        movsd   (%rdi), %xmm0
        subsd   (%rsi), %xmm0
        movsd   %xmm0, (%rdx)
        movsd   %xmm0, (%rcx)
        add     $8, %rdi
        add     $8, %rsi
        add     $8, %rdx
        add     $8, %rcx
        dec     %r8
        jnz     .Lloop1
.Lskip1:

        DOT     OFF_R, OFF_R, OFF_RR

        movq    $0, OFF_IT(%rsp)

.Lmainloop:
        mov     OFF_IT(%rsp), %rax
        cmp     OFF_ITERS(%rsp), %rax
        jge     .Lmainloopend

        APPLY   OFF_P, OFF_Q
        DOT     OFF_P, OFF_Q, OFF_PQ

        movsd   OFF_RR(%rsp), %xmm0
        movsd   OFF_PQ(%rsp), %xmm1
        divsd   %xmm1, %xmm0
        movsd   %xmm0, OFF_ALPHA(%rsp)

        /* x[i] += alpha*p[i] ; r[i] -= alpha*q[i] */
        mov     OFF_X(%rsp), %rdi
        mov     OFF_P(%rsp), %rsi
        mov     OFF_R(%rsp), %rdx
        mov     OFF_Q(%rsp), %rcx
        mov     OFF_N(%rsp), %r8
        movsd   OFF_ALPHA(%rsp), %xmm1
        test    %r8, %r8
        jz      .LskipA
.LloopA:
        movsd   (%rsi), %xmm0
        mulsd   %xmm1, %xmm0
        addsd   (%rdi), %xmm0
        movsd   %xmm0, (%rdi)

        movsd   (%rcx), %xmm2
        mulsd   %xmm1, %xmm2
        movsd   (%rdx), %xmm3
        subsd   %xmm2, %xmm3
        movsd   %xmm3, (%rdx)

        add     $8, %rdi
        add     $8, %rsi
        add     $8, %rdx
        add     $8, %rcx
        dec     %r8
        jnz     .LloopA
.LskipA:

        DOT     OFF_R, OFF_R, OFF_RRNEW

        movsd   OFF_RRNEW(%rsp), %xmm0
        movsd   OFF_RR(%rsp), %xmm1
        divsd   %xmm1, %xmm0
        movsd   %xmm0, OFF_BETA(%rsp)

        movsd   OFF_RRNEW(%rsp), %xmm0
        movsd   %xmm0, OFF_RR(%rsp)

        /* p[i] = r[i] + beta*p[i] */
        mov     OFF_R(%rsp), %rdi
        mov     OFF_P(%rsp), %rsi
        mov     OFF_N(%rsp), %r8
        movsd   OFF_BETA(%rsp), %xmm1
        test    %r8, %r8
        jz      .LskipB
.LloopB:
        movsd   (%rsi), %xmm0
        mulsd   %xmm1, %xmm0
        addsd   (%rdi), %xmm0
        movsd   %xmm0, (%rsi)
        add     $8, %rdi
        add     $8, %rsi
        dec     %r8
        jnz     .LloopB
.LskipB:

        mov     OFF_IT(%rsp), %rax
        inc     %rax
        mov     %rax, OFF_IT(%rsp)
        jmp     .Lmainloop

.Lmainloopend:
        movsd   OFF_RR(%rsp), %xmm0
        add     $FRAME_SIZE, %rsp
        ret

        .size cg, .-cg
