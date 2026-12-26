/* call-id: 043262
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 * 7-point Laplacian conjugate gradient, x86-64 SysV, AVX/AVX2 (no AVX-512).
 */

        .equ    NX,    -48
        .equ    NY,    -56
        .equ    NZ,    -64
        .equ    NYZ,   -72
        .equ    NN,    -80
        .equ    BPTR,  -88
        .equ    XPTR,  -96
        .equ    RPTR,  -104
        .equ    PPTR,  -112
        .equ    APTR,  -120
        .equ    ITERS, -128
        .equ    RRV,   -136
        .equ    ALPHA, -144
        .equ    MCNT,  -152

        .text

/* ---------------- scalar stencil kernel (one point) ----------------
 * r10 = centre line, r11 = out line, rcx = byte offset of k
 * r12..r15 = neighbour line pointers, ymm4..ymm7 = their masks
 * xmm0 low = 6.0
 */
.macro SKERN zm, zp
        vmovsd  (%r10,%rcx), %xmm8
        vmulsd  %xmm0, %xmm8, %xmm8
        vmovsd  (%r12,%rcx), %xmm9
        vandpd  %xmm4, %xmm9, %xmm9
        vsubsd  %xmm9, %xmm8, %xmm8
        vmovsd  (%r13,%rcx), %xmm9
        vandpd  %xmm5, %xmm9, %xmm9
        vsubsd  %xmm9, %xmm8, %xmm8
        vmovsd  (%r14,%rcx), %xmm9
        vandpd  %xmm6, %xmm9, %xmm9
        vsubsd  %xmm9, %xmm8, %xmm8
        vmovsd  (%r15,%rcx), %xmm9
        vandpd  %xmm7, %xmm9, %xmm9
        vsubsd  %xmm9, %xmm8, %xmm8
.if \zm
        vsubsd  -8(%r10,%rcx), %xmm8, %xmm8
.endif
.if \zp
        vsubsd  8(%r10,%rcx), %xmm8, %xmm8
.endif
        vmovsd  %xmm8, (%r11,%rcx)
.endm

/* ---------------- vector stencil kernel (4 interior points) -------- */
.macro VKERN off
        vmovupd \off(%r10,%rcx), %ymm8
        vmulpd  %ymm0, %ymm8, %ymm8
        vmovupd \off(%r12,%rcx), %ymm9
        vandpd  %ymm4, %ymm9, %ymm9
        vsubpd  %ymm9, %ymm8, %ymm8
        vmovupd \off(%r13,%rcx), %ymm10
        vandpd  %ymm5, %ymm10, %ymm10
        vsubpd  %ymm10, %ymm8, %ymm8
        vmovupd \off(%r14,%rcx), %ymm11
        vandpd  %ymm6, %ymm11, %ymm11
        vsubpd  %ymm11, %ymm8, %ymm8
        vmovupd \off(%r15,%rcx), %ymm12
        vandpd  %ymm7, %ymm12, %ymm12
        vsubpd  %ymm12, %ymm8, %ymm8
        vsubpd  (\off-8)(%r10,%rcx), %ymm8, %ymm8
        vsubpd  (\off+8)(%r10,%rcx), %ymm8, %ymm8
        vmovupd %ymm8, \off(%r11,%rcx)
.endm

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
        sub     $120, %rsp

        mov     %rdi, NX(%rbp)
        mov     %rsi, NY(%rbp)
        mov     %rdx, NZ(%rbp)
        mov     %rcx, ITERS(%rbp)
        mov     %r8,  BPTR(%rbp)
        mov     %r9,  XPTR(%rbp)

        mov     %rsi, %rax
        imul    %rdx, %rax              /* ny*nz */
        mov     %rax, NYZ(%rbp)
        imul    %rdi, %rax              /* n     */
        mov     %rax, NN(%rbp)

        mov     16(%rbp), %rbx          /* work */
        mov     %rbx, RPTR(%rbp)
        lea     (%rbx,%rax,8), %rcx
        mov     %rcx, PPTR(%rbp)
        lea     (%rcx,%rax,8), %rcx
        mov     %rcx, APTR(%rbp)

/* ---- Ap = A*x ---- */
        mov     XPTR(%rbp), %rdi
        mov     APTR(%rbp), %rsi
        call    .Llap

/* ---- r = b - A*x ; p = r ---- */
        mov     RPTR(%rbp), %rdi
        mov     PPTR(%rbp), %rsi
        mov     BPTR(%rbp), %rdx
        mov     APTR(%rbp), %r8
        mov     NN(%rbp), %r9
        xor     %rax, %rax
.Linit4:
        cmp     $4, %r9
        jl      .Linit1
        vmovupd (%rdx,%rax), %ymm0
        vsubpd  (%r8,%rax), %ymm0, %ymm0
        vmovupd %ymm0, (%rdi,%rax)
        vmovupd %ymm0, (%rsi,%rax)
        add     $32, %rax
        sub     $4, %r9
        jmp     .Linit4
.Linit1:
        test    %r9, %r9
        jz      .Linitd
        vmovsd  (%rdx,%rax), %xmm0
        vsubsd  (%r8,%rax), %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi,%rax)
        vmovsd  %xmm0, (%rsi,%rax)
        add     $8, %rax
        dec     %r9
        jmp     .Linit1
.Linitd:

/* ---- rr = r^T r ---- */
        mov     RPTR(%rbp), %rdi
        mov     RPTR(%rbp), %rsi
        call    .Ldot
        vmovsd  %xmm0, RRV(%rbp)

        movq    $0, MCNT(%rbp)
.Lmloop:
        mov     MCNT(%rbp), %rax
        cmp     ITERS(%rbp), %rax
        jge     .Lmdone

        /* Ap = A*p */
        mov     PPTR(%rbp), %rdi
        mov     APTR(%rbp), %rsi
        call    .Llap

        /* pAp = p^T Ap */
        mov     PPTR(%rbp), %rdi
        mov     APTR(%rbp), %rsi
        call    .Ldot

        /* alpha = rr / pAp */
        vmovsd  RRV(%rbp), %xmm1
        vdivsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, ALPHA(%rbp)

        /* x += alpha*p */
        mov     XPTR(%rbp), %rdi
        mov     PPTR(%rbp), %rsi
        vmovsd  ALPHA(%rbp), %xmm0
        call    .Laxpy

        /* r += (-alpha)*Ap */
        mov     RPTR(%rbp), %rdi
        mov     APTR(%rbp), %rsi
        vmovsd  ALPHA(%rbp), %xmm0
        vxorpd  .Lnegm(%rip), %xmm0, %xmm0
        call    .Laxpy

        /* rrnew = r^T r ; beta = rrnew/rr */
        mov     RPTR(%rbp), %rdi
        mov     RPTR(%rbp), %rsi
        call    .Ldot
        vmovsd  RRV(%rbp), %xmm1
        vdivsd  %xmm1, %xmm0, %xmm2
        vmovsd  %xmm0, RRV(%rbp)

        /* p = r + beta*p */
        mov     PPTR(%rbp), %rdi
        mov     RPTR(%rbp), %rsi
        vmovapd %xmm2, %xmm0
        call    .Lxpby

        incq    MCNT(%rbp)
        jmp     .Lmloop

.Lmdone:
        vmovsd  RRV(%rbp), %xmm0
        vzeroupper
        add     $120, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret

/* ======================= out = A * in =========================
 * rdi = in, rsi = out.  Clobbers everything but rbp/rsp.
 */
.Llap:
        mov     %rdi, %r10
        mov     %rsi, %r11
        vbroadcastsd .Lsix(%rip), %ymm0
        xor     %r8, %r8                        /* i */
.Lilo:
        xor     %r9, %r9                        /* j */
.Ljlo:
        /* x-minus neighbour */
        mov     NYZ(%rbp), %rax
        shl     $3, %rax
        vxorpd  %ymm4, %ymm4, %ymm4
        mov     %r10, %r12
        test    %r8, %r8
        jz      .Lnoxm
        vpcmpeqd %ymm4, %ymm4, %ymm4
        sub     %rax, %r12
.Lnoxm:
        /* x-plus neighbour */
        vxorpd  %ymm5, %ymm5, %ymm5
        mov     %r10, %r13
        mov     NX(%rbp), %rdx
        dec     %rdx
        cmp     %rdx, %r8
        jge     .Lnoxp
        vpcmpeqd %ymm5, %ymm5, %ymm5
        add     %rax, %r13
.Lnoxp:
        mov     NZ(%rbp), %rax
        shl     $3, %rax
        /* y-minus neighbour */
        vxorpd  %ymm6, %ymm6, %ymm6
        mov     %r10, %r14
        test    %r9, %r9
        jz      .Lnoym
        vpcmpeqd %ymm6, %ymm6, %ymm6
        sub     %rax, %r14
.Lnoym:
        /* y-plus neighbour */
        vxorpd  %ymm7, %ymm7, %ymm7
        mov     %r10, %r15
        mov     NY(%rbp), %rdx
        dec     %rdx
        cmp     %rdx, %r9
        jge     .Lnoyp
        vpcmpeqd %ymm7, %ymm7, %ymm7
        add     %rax, %r15
.Lnoyp:

        /* ---- k sweep over this line ---- */
        mov     NZ(%rbp), %rax
        cmp     $1, %rax
        je      .Lnz1
        xor     %rcx, %rcx
        SKERN   0, 1                            /* k = 0 */
        lea     -8(,%rax,8), %rcx
        SKERN   1, 0                            /* k = nz-1 */
        mov     %rax, %rbx
        sub     $2, %rbx                        /* interior count */
        jle     .Llined
        mov     $8, %rcx
.Lint8:
        cmp     $8, %rbx
        jl      .Lint4
        VKERN   0
        VKERN   32
        add     $64, %rcx
        sub     $8, %rbx
        jmp     .Lint8
.Lint4:
        cmp     $4, %rbx
        jl      .Lints
        VKERN   0
        add     $32, %rcx
        sub     $4, %rbx
.Lints:
        test    %rbx, %rbx
        jz      .Llined
.Lintsl:
        SKERN   1, 1
        add     $8, %rcx
        dec     %rbx
        jnz     .Lintsl
        jmp     .Llined
.Lnz1:
        xor     %rcx, %rcx
        SKERN   0, 0
.Llined:
        /* next line */
        mov     NZ(%rbp), %rax
        shl     $3, %rax
        add     %rax, %r10
        add     %rax, %r11
        inc     %r9
        cmp     NY(%rbp), %r9
        jl      .Ljlo
        inc     %r8
        cmp     NX(%rbp), %r8
        jl      .Lilo
        ret

/* ======================= dot product =========================
 * rdi, rsi -> arrays, length NN.  Result in xmm0.
 */
.Ldot:
        mov     NN(%rbp), %rcx
        xor     %rax, %rax
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
.Ldot8:
        cmp     $8, %rcx
        jl      .Ldotred
        vmovupd (%rdi,%rax), %ymm2
        vmulpd  (%rsi,%rax), %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd 32(%rdi,%rax), %ymm3
        vmulpd  32(%rsi,%rax), %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        add     $64, %rax
        sub     $8, %rcx
        jmp     .Ldot8
.Ldotred:
        vaddpd  %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
.Ldot1:
        test    %rcx, %rcx
        jz      .Ldotret
        vmovsd  (%rdi,%rax), %xmm2
        vmulsd  (%rsi,%rax), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        add     $8, %rax
        dec     %rcx
        jmp     .Ldot1
.Ldotret:
        ret

/* ======================= y += a*x =========================
 * rdi = y, rsi = x, xmm0 = a
 */
.Laxpy:
        vbroadcastsd %xmm0, %ymm0
        mov     NN(%rbp), %rcx
        xor     %rax, %rax
.Lax8:
        cmp     $8, %rcx
        jl      .Lax4
        vmovupd (%rsi,%rax), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vaddpd  (%rdi,%rax), %ymm1, %ymm1
        vmovupd %ymm1, (%rdi,%rax)
        vmovupd 32(%rsi,%rax), %ymm2
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  32(%rdi,%rax), %ymm2, %ymm2
        vmovupd %ymm2, 32(%rdi,%rax)
        add     $64, %rax
        sub     $8, %rcx
        jmp     .Lax8
.Lax4:
        cmp     $4, %rcx
        jl      .Lax1
        vmovupd (%rsi,%rax), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vaddpd  (%rdi,%rax), %ymm1, %ymm1
        vmovupd %ymm1, (%rdi,%rax)
        add     $32, %rax
        sub     $4, %rcx
.Lax1:
        test    %rcx, %rcx
        jz      .Laxret
        vmovsd  (%rsi,%rax), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  (%rdi,%rax), %xmm1, %xmm1
        vmovsd  %xmm1, (%rdi,%rax)
        add     $8, %rax
        dec     %rcx
        jmp     .Lax1
.Laxret:
        ret

/* ======================= p = r + b*p =========================
 * rdi = p, rsi = r, xmm0 = b
 */
.Lxpby:
        vbroadcastsd %xmm0, %ymm0
        mov     NN(%rbp), %rcx
        xor     %rax, %rax
.Lxp8:
        cmp     $8, %rcx
        jl      .Lxp4
        vmovupd (%rdi,%rax), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vaddpd  (%rsi,%rax), %ymm1, %ymm1
        vmovupd %ymm1, (%rdi,%rax)
        vmovupd 32(%rdi,%rax), %ymm2
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  32(%rsi,%rax), %ymm2, %ymm2
        vmovupd %ymm2, 32(%rdi,%rax)
        add     $64, %rax
        sub     $8, %rcx
        jmp     .Lxp8
.Lxp4:
        cmp     $4, %rcx
        jl      .Lxp1
        vmovupd (%rdi,%rax), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vaddpd  (%rsi,%rax), %ymm1, %ymm1
        vmovupd %ymm1, (%rdi,%rax)
        add     $32, %rax
        sub     $4, %rcx
.Lxp1:
        test    %rcx, %rcx
        jz      .Lxpret
        vmovsd  (%rdi,%rax), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  (%rsi,%rax), %xmm1, %xmm1
        vmovsd  %xmm1, (%rdi,%rax)
        add     $8, %rax
        dec     %rcx
        jmp     .Lxp1
.Lxpret:
        ret

        .size   cg, .-cg

        .section .rodata
        .align  32
.Lsix:
        .double 6.0
.Lnegm:
        .quad   0x8000000000000000
        .quad   0

        .section .note.GNU-stack,"",@progbits
