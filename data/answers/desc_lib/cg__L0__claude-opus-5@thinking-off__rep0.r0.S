/* =====================================================================
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * System V AMD64: rdi=nx rsi=ny rdx=nz rcx=iters r8=b r9=x
 *                 work at 8(%rsp) on entry.
 *
 * Only SSE2/AVX/AVX2 are used.  No external calls.
 * ===================================================================== */

        .text

/* ---------------------------------------------------------------------
 * Constants
 * ------------------------------------------------------------------- */
        .section .rodata
        .align 32
.LC_six:
        .double 6.0
        .text

/* =====================================================================
 * apply:  v = A*u     (internal helper, custom convention)
 *
 * Reads its parameters from the caller's frame via %rbp:
 *   NX(%rbp), NY(%rbp), NZ(%rbp), NYNZ(%rbp)
 * Arguments in registers:
 *   %rdi = u
 *   %rsi = v
 * Clobbers: rax rcx rdx rsi rdi r8 r9 r10 r11, xmm/ymm 0-7
 * Preserves: rbx r12 r13 r14 r15 rbp
 *
 * Frame slots used (all relative to the *caller* cg's rbp):
 *   AP_I, AP_J, AP_U, AP_V, AP_NB (4 ptrs), AP_CNT, AP_NZ4
 * ===================================================================== */

/* cg frame layout (negative offsets from rbp) */
        .set    NX,      -8
        .set    NY,     -16
        .set    NZ,     -24
        .set    NYNZ,   -32
        .set    N,      -40
        .set    ITERS,  -48
        .set    PB,     -56
        .set    PX,     -64
        .set    PR,     -72
        .set    PP,     -80
        .set    PQ,     -88
        .set    RR,     -96
        .set    ALPHA, -104
        .set    BETA,  -112
        .set    IT,    -120
        .set    AP_I,  -128
        .set    AP_J,  -136
        .set    AP_U,  -144
        .set    AP_V,  -152
        .set    AP_CNT,-160
        .set    AP_NZ4,-168
        .set    AP_NB, -208           /* 4 pointers: -208..-176 */
        .set    AP_UROW,-216
        .set    AP_VROW,-224
        .set    FRAME,  256

apply:
        mov     %rdi, AP_U(%rbp)
        mov     %rsi, AP_V(%rbp)

        /* nz4 = nz & ~3 */
        mov     NZ(%rbp), %rax
        and     $-4, %rax
        mov     %rax, AP_NZ4(%rbp)

        vbroadcastsd .LC_six(%rip), %ymm7

        movq    $0, AP_I(%rbp)
.Lap_i_loop:
        mov     AP_I(%rbp), %rax
        cmp     NX(%rbp), %rax
        jge     .Lap_ret

        movq    $0, AP_J(%rbp)
.Lap_j_loop:
        mov     AP_J(%rbp), %rax
        cmp     NY(%rbp), %rax
        jge     .Lap_i_next

        /* ---- row base c0 = (i*ny + j)*nz ---- */
        mov     AP_I(%rbp), %rax
        imul    NY(%rbp), %rax
        add     AP_J(%rbp), %rax
        imul    NZ(%rbp), %rax              /* rax = c0 */

        mov     AP_U(%rbp), %r8
        lea     (%r8,%rax,8), %r8           /* r8 = u + c0 */
        mov     %r8, AP_UROW(%rbp)
        mov     AP_V(%rbp), %r9
        lea     (%r9,%rax,8), %r9           /* r9 = v + c0 */
        mov     %r9, AP_VROW(%rbp)

        /* ---- collect the existing i/j neighbour row pointers ---- */
        xor     %r10, %r10                  /* count */

        /* i > 0  ->  u[c - ny*nz] */
        cmpq    $0, AP_I(%rbp)
        jle     .Lap_skip_im
        mov     NYNZ(%rbp), %rax
        neg     %rax
        lea     (%r8,%rax,8), %rax
        mov     %rax, AP_NB(%rbp,%r10,8)
        inc     %r10
.Lap_skip_im:
        /* i < nx-1  ->  u[c + ny*nz] */
        mov     NX(%rbp), %rax
        dec     %rax
        cmp     %rax, AP_I(%rbp)
        jge     .Lap_skip_ip
        mov     NYNZ(%rbp), %rax
        lea     (%r8,%rax,8), %rax
        mov     %rax, AP_NB(%rbp,%r10,8)
        inc     %r10
.Lap_skip_ip:
        /* j > 0  ->  u[c - nz] */
        cmpq    $0, AP_J(%rbp)
        jle     .Lap_skip_jm
        mov     NZ(%rbp), %rax
        neg     %rax
        lea     (%r8,%rax,8), %rax
        mov     %rax, AP_NB(%rbp,%r10,8)
        inc     %r10
.Lap_skip_jm:
        /* j < ny-1  ->  u[c + nz] */
        mov     NY(%rbp), %rax
        dec     %rax
        cmp     %rax, AP_J(%rbp)
        jge     .Lap_skip_jp
        mov     NZ(%rbp), %rax
        lea     (%r8,%rax,8), %rax
        mov     %rax, AP_NB(%rbp,%r10,8)
        inc     %r10
.Lap_skip_jp:
        mov     %r10, AP_CNT(%rbp)

        /* =========================================================
         * Pass 1 over the row:  v[c] = 6*u[c] - (i/j neighbours)
         * ========================================================= */
        xor     %rcx, %rcx                  /* k */
        mov     AP_NZ4(%rbp), %r11

        test    %r11, %r11
        jle     .Lap_p1_tail
.Lap_p1_vec:
        vmulpd  (%r8,%rcx,8), %ymm7, %ymm0
        cmpq    $1, AP_CNT(%rbp)
        jl      .Lap_p1_store
        mov     AP_NB+0(%rbp), %rax
        vsubpd  (%rax,%rcx,8), %ymm0, %ymm0
        cmpq    $2, AP_CNT(%rbp)
        jl      .Lap_p1_store
        mov     AP_NB+8(%rbp), %rax
        vsubpd  (%rax,%rcx,8), %ymm0, %ymm0
        cmpq    $3, AP_CNT(%rbp)
        jl      .Lap_p1_store
        mov     AP_NB+16(%rbp), %rax
        vsubpd  (%rax,%rcx,8), %ymm0, %ymm0
        cmpq    $4, AP_CNT(%rbp)
        jl      .Lap_p1_store
        mov     AP_NB+24(%rbp), %rax
        vsubpd  (%rax,%rcx,8), %ymm0, %ymm0
.Lap_p1_store:
        vmovupd %ymm0, (%r9,%rcx,8)
        add     $4, %rcx
        cmp     %r11, %rcx
        jl      .Lap_p1_vec

.Lap_p1_tail:
        cmp     NZ(%rbp), %rcx
        jge     .Lap_p1_done
        vmulsd  (%r8,%rcx,8), %xmm7, %xmm0
        cmpq    $1, AP_CNT(%rbp)
        jl      .Lap_p1_tstore
        mov     AP_NB+0(%rbp), %rax
        vsubsd  (%rax,%rcx,8), %xmm0, %xmm0
        cmpq    $2, AP_CNT(%rbp)
        jl      .Lap_p1_tstore
        mov     AP_NB+8(%rbp), %rax
        vsubsd  (%rax,%rcx,8), %xmm0, %xmm0
        cmpq    $3, AP_CNT(%rbp)
        jl      .Lap_p1_tstore
        mov     AP_NB+16(%rbp), %rax
        vsubsd  (%rax,%rcx,8), %xmm0, %xmm0
        cmpq    $4, AP_CNT(%rbp)
        jl      .Lap_p1_tstore
        mov     AP_NB+24(%rbp), %rax
        vsubsd  (%rax,%rcx,8), %xmm0, %xmm0
.Lap_p1_tstore:
        vmovsd  %xmm0, (%r9,%rcx,8)
        inc     %rcx
        jmp     .Lap_p1_tail
.Lap_p1_done:

        /* =========================================================
         * Pass 2 over the row: subtract the k-direction neighbours
         *   k>0    : v[c] -= u[c-1]
         *   k<nz-1 : v[c] -= u[c+1]
         *
         * For nz == 1 there is nothing to do.
         * Otherwise:
         *   k = 0        : v -= u[1]
         *   1<=k<=nz-2   : v -= u[k-1] + u[k+1]
         *   k = nz-1     : v -= u[nz-2]
         * ========================================================= */
        mov     NZ(%rbp), %rdx
        cmp     $1, %rdx
        jle     .Lap_j_next

        /* k = 0 */
        vmovsd  (%r9), %xmm0
        vsubsd  8(%r8), %xmm0, %xmm0
        vmovsd  %xmm0, (%r9)

        /* k = nz-1 */
        mov     %rdx, %rax
        dec     %rax                        /* nz-1 */
        vmovsd  (%r9,%rax,8), %xmm0
        mov     %rdx, %r11
        sub     $2, %r11                    /* nz-2 */
        vsubsd  (%r8,%r11,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%r9,%rax,8)

        /* interior 1 .. nz-2 */
        mov     %rdx, %r11
        sub     $1, %r11                    /* end (exclusive) = nz-1 */
        mov     $1, %rcx
        cmp     %r11, %rcx
        jge     .Lap_j_next

        /* vector part: process 4 at a time while k+4 <= nz-1 */
        mov     %r11, %rax
        sub     %rcx, %rax                  /* count = nz-2 */
        and     $-4, %rax
        add     %rcx, %rax                  /* vector end */
        mov     %rax, %r10
        cmp     %r10, %rcx
        jge     .Lap_p2_tail
.Lap_p2_vec:
        vmovupd (%r9,%rcx,8), %ymm0
        lea     -1(%rcx), %rax
        vmovupd (%r8,%rax,8), %ymm1         /* u[k-1] */
        lea     1(%rcx), %rax
        vmovupd (%r8,%rax,8), %ymm2         /* u[k+1] */
        vaddpd  %ymm2, %ymm1, %ymm1
        vsubpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%r9,%rcx,8)
        add     $4, %rcx
        cmp     %r10, %rcx
        jl      .Lap_p2_vec

.Lap_p2_tail:
        cmp     %r11, %rcx
        jge     .Lap_j_next
        vmovsd  (%r9,%rcx,8), %xmm0
        lea     -1(%rcx), %rax
        vmovsd  (%r8,%rax,8), %xmm1
        lea     1(%rcx), %rax
        vaddsd  (%r8,%rax,8), %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%r9,%rcx,8)
        inc     %rcx
        jmp     .Lap_p2_tail

.Lap_j_next:
        incq    AP_J(%rbp)
        jmp     .Lap_j_loop
.Lap_i_next:
        incq    AP_I(%rbp)
        jmp     .Lap_i_loop
.Lap_ret:
        ret

/* =====================================================================
 * dot:  returns sum a[i]*b[i] in %xmm0
 *   %rdi = a, %rsi = b, %rdx = n
 *   clobbers rax, rcx, ymm0-ymm5
 * ===================================================================== */
dot:
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        xor     %rcx, %rcx

        mov     %rdx, %rax
        and     $-16, %rax
        jle     .Ldot_v4_setup
.Ldot_v16:
        vmovupd (%rdi,%rcx,8), %ymm4
        vmulpd  (%rsi,%rcx,8), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        vmovupd 32(%rdi,%rcx,8), %ymm4
        vmulpd  32(%rsi,%rcx,8), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1
        vmovupd 64(%rdi,%rcx,8), %ymm4
        vmulpd  64(%rsi,%rcx,8), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2
        vmovupd 96(%rdi,%rcx,8), %ymm4
        vmulpd  96(%rsi,%rcx,8), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3
        add     $16, %rcx
        cmp     %rax, %rcx
        jl      .Ldot_v16

.Ldot_v4_setup:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

        mov     %rdx, %rax
        and     $-4, %rax
        cmp     %rax, %rcx
        jge     .Ldot_reduce
.Ldot_v4:
        vmovupd (%rdi,%rcx,8), %ymm4
        vmulpd  (%rsi,%rcx,8), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        add     $4, %rcx
        cmp     %rax, %rcx
        jl      .Ldot_v4

.Ldot_reduce:
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

.Ldot_tail:
        cmp     %rdx, %rcx
        jge     .Ldot_ret
        vmovsd  (%rdi,%rcx,8), %xmm4
        vmulsd  (%rsi,%rcx,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        inc     %rcx
        jmp     .Ldot_tail
.Ldot_ret:
        ret

/* =====================================================================
 * cg
 * ===================================================================== */
        .globl  cg
        .type   cg, @function
cg:
        push    %rbp
        mov     %rsp, %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $FRAME, %rsp
        and     $-32, %rsp                  /* keep stack well aligned */

        /* NOTE: after the 'and' the frame slots are addressed via rbp,
           which is unaffected, so the layout above stays valid as long
           as FRAME covers all slots (it does: max offset 224 < 256). */

        mov     %rdi, NX(%rbp)
        mov     %rsi, NY(%rbp)
        mov     %rdx, NZ(%rbp)
        mov     %rcx, ITERS(%rbp)
        mov     %r8,  PB(%rbp)
        mov     %r9,  PX(%rbp)

        /* work pointer: first stack argument, at 16(%rbp) because we
           pushed rbp (old rbp at 0(%rbp), return addr at 8(%rbp)). */
        mov     16(%rbp), %rbx              /* rbx = work */

        /* ny*nz and n = nx*ny*nz */
        mov     %rsi, %rax
        imul    %rdx, %rax
        mov     %rax, NYNZ(%rbp)
        imul    %rdi, %rax
        mov     %rax, N(%rbp)               /* n >= 1 always */

        /* r = work, p = work + n, q = work + 2n */
        mov     %rbx, PR(%rbp)
        lea     (%rbx,%rax,8), %rcx
        mov     %rcx, PP(%rbp)
        lea     (%rcx,%rax,8), %rcx
        mov     %rcx, PQ(%rbp)

        /* ---------------- q = A*x ---------------- */
        mov     PX(%rbp), %rdi
        mov     PQ(%rbp), %rsi
        call    apply

        /* ---------------- r = b - q ; p = r ---------------- */
        mov     N(%rbp), %rdx
        mov     PB(%rbp), %rdi
        mov     PQ(%rbp), %rsi
        mov     PR(%rbp), %r8
        mov     PP(%rbp), %r9
        xor     %rcx, %rcx
        mov     %rdx, %rax
        and     $-4, %rax
        jle     .Linit_tail
.Linit_vec:
        vmovupd (%rdi,%rcx,8), %ymm0
        vsubpd  (%rsi,%rcx,8), %ymm0, %ymm0
        vmovupd %ymm0, (%r8,%rcx,8)
        vmovupd %ymm0, (%r9,%rcx,8)
        add     $4, %rcx
        cmp     %rax, %rcx
        jl      .Linit_vec
.Linit_tail:
        cmp     %rdx, %rcx
        jge     .Linit_done
        vmovsd  (%rdi,%rcx,8), %xmm0
        vsubsd  (%rsi,%rcx,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%r8,%rcx,8)
        vmovsd  %xmm0, (%r9,%rcx,8)
        inc     %rcx
        jmp     .Linit_tail
.Linit_done:

        /* ---------------- rr = dot(r, r) ---------------- */
        mov     PR(%rbp), %rdi
        mov     %rdi, %rsi
        mov     N(%rbp), %rdx
        call    dot
        vmovsd  %xmm0, RR(%rbp)

        /* ---------------- main loop ---------------- */
        movq    $0, IT(%rbp)
.Lit_loop:
        mov     IT(%rbp), %rax
        cmp     ITERS(%rbp), %rax
        jge     .Lcg_done

        /* q = A*p */
        mov     PP(%rbp), %rdi
        mov     PQ(%rbp), %rsi
        call    apply

        /* alpha = rr / dot(p, q) */
        mov     PP(%rbp), %rdi
        mov     PQ(%rbp), %rsi
        mov     N(%rbp), %rdx
        call    dot
        vmovsd  RR(%rbp), %xmm1
        vdivsd  %xmm0, %xmm1, %xmm0
        vmovsd  %xmm0, ALPHA(%rbp)

        /* x += alpha*p ; r -= alpha*q */
        vbroadcastsd ALPHA(%rbp), %ymm7
        mov     N(%rbp), %rdx
        mov     PX(%rbp), %rdi
        mov     PP(%rbp), %rsi
        mov     PR(%rbp), %r8
        mov     PQ(%rbp), %r9
        xor     %rcx, %rcx
        mov     %rdx, %rax
        and     $-4, %rax
        jle     .Lupd_tail
.Lupd_vec:
        vmovupd (%rsi,%rcx,8), %ymm0        /* p */
        vmulpd  %ymm7, %ymm0, %ymm0         /* alpha*p */
        vaddpd  (%rdi,%rcx,8), %ymm0, %ymm0
        vmovupd %ymm0, (%rdi,%rcx,8)

        vmovupd (%r9,%rcx,8), %ymm1         /* q */
        vmulpd  %ymm7, %ymm1, %ymm1
        vmovupd (%r8,%rcx,8), %ymm2         /* r */
        vsubpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%r8,%rcx,8)

        add     $4, %rcx
        cmp     %rax, %rcx
        jl      .Lupd_vec
.Lupd_tail:
        cmp     %rdx, %rcx
        jge     .Lupd_done
        vmovsd  (%rsi,%rcx,8), %xmm0
        vmulsd  %xmm7, %xmm0, %xmm0
        vaddsd  (%rdi,%rcx,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi,%rcx,8)
        vmovsd  (%r9,%rcx,8), %xmm1
        vmulsd  %xmm7, %xmm1, %xmm1
        vmovsd  (%r8,%rcx,8), %xmm2
        vsubsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%r8,%rcx,8)
        inc     %rcx
        jmp     .Lupd_tail
.Lupd_done:

        /* rr_new = dot(r, r) ; beta = rr_new / rr ; rr = rr_new */
        mov     PR(%rbp), %rdi
        mov     %rdi, %rsi
        mov     N(%rbp), %rdx
        call    dot
        vmovsd  RR(%rbp), %xmm1
        vmovsd  %xmm0, RR(%rbp)
        vdivsd  %xmm1, %xmm0, %xmm2         /* beta = rr_new / rr_old */
        vmovsd  %xmm2, BETA(%rbp)

        /* p = r + beta*p */
        vbroadcastsd BETA(%rbp), %ymm7
        mov     N(%rbp), %rdx
        mov     PP(%rbp), %rdi
        mov     PR(%rbp), %rsi
        xor     %rcx, %rcx
        mov     %rdx, %rax
        and     $-4, %rax
        jle     .Lp_tail
.Lp_vec:
        vmovupd (%rdi,%rcx,8), %ymm0
        vmulpd  %ymm7, %ymm0, %ymm0
        vaddpd  (%rsi,%rcx,8), %ymm0, %ymm0
        vmovupd %ymm0, (%rdi,%rcx,8)
        add     $4, %rcx
        cmp     %rax, %rcx
        jl      .Lp_vec
.Lp_tail:
        cmp     %rdx, %rcx
        jge     .Lp_done
        vmovsd  (%rdi,%rcx,8), %xmm0
        vmulsd  %xmm7, %xmm0, %xmm0
        vaddsd  (%rsi,%rcx,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi,%rcx,8)
        inc     %rcx
        jmp     .Lp_tail
.Lp_done:

        incq    IT(%rbp)
        jmp     .Lit_loop

.Lcg_done:
        vmovsd  RR(%rbp), %xmm0
        vzeroupper
        lea     -40(%rbp), %rsp             /* undo the 'and' alignment */
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        leave
        ret
        .size   cg, .-cg
