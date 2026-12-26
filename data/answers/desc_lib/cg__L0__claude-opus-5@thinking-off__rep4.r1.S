/* cg: conjugate gradient with 7-point Laplacian stencil
 *
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * rdi=nx rsi=ny rdx=nz rcx=iters r8=b r9=x 16(%rbp)=work
 *
 * The 5 callee-saved registers are pushed right after rbp, occupying
 * -8(%rbp) .. -40(%rbp).  All frame data slots therefore start at -48.
 *
 * Frame (rbp-relative):
 *   -48 nx, -56 ny, -64 nz, -72 iters, -80 b, -88 x,
 *   -96 r, -104 p, -112 q, -120 n, -128 ny*nz, -136 rr,
 *   -144 scalar (alpha/beta), -152 apply u, -160 apply v
 */

        .text
        .globl  cg
        .type   cg, @function
cg:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx                    /* -8  */
        pushq   %r12                    /* -16 */
        pushq   %r13                    /* -24 */
        pushq   %r14                    /* -32 */
        pushq   %r15                    /* -40 */
        subq    $192, %rsp              /* data area: -48 .. -232 */

        movq    %rdi, -48(%rbp)
        movq    %rsi, -56(%rbp)
        movq    %rdx, -64(%rbp)
        movq    %rcx, -72(%rbp)
        movq    %r8,  -80(%rbp)
        movq    %r9,  -88(%rbp)
        movq    16(%rbp), %rax          /* work */

        movq    %rsi, %rbx
        imulq   %rdx, %rbx              /* ny*nz */
        movq    %rbx, -128(%rbp)
        movq    %rbx, %rcx
        imulq   %rdi, %rcx              /* n */
        movq    %rcx, -120(%rbp)

        movq    %rax, -96(%rbp)                 /* r = work */
        leaq    (%rax,%rcx,8), %rdx
        movq    %rdx, -104(%rbp)                /* p = work + n */
        leaq    (%rdx,%rcx,8), %rdx
        movq    %rdx, -112(%rbp)                /* q = work + 2n */

        /* ---- apply(x, q) ---- */
        movq    -88(%rbp), %rdi
        movq    -112(%rbp), %rsi
        call    .Lapply

        /* ---- r = b - q; p = r; rr = dot(r,r) ---- */
        movq    -80(%rbp), %rdi
        movq    -112(%rbp), %rsi
        movq    -96(%rbp), %rdx
        movq    -104(%rbp), %rcx
        movq    -120(%rbp), %r11
        xorq    %rax, %rax
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %xmm3, %xmm3, %xmm3
        movq    %r11, %r10
        andq    $-4, %r10
        testq   %r10, %r10
        je      .Linit_tail
.Linit_loop4:
        vmovupd (%rdi,%rax,8), %ymm1
        vsubpd  (%rsi,%rax,8), %ymm1, %ymm1
        vmovupd %ymm1, (%rdx,%rax,8)
        vmovupd %ymm1, (%rcx,%rax,8)
        vfmadd231pd %ymm1, %ymm1, %ymm0
        addq    $4, %rax
        cmpq    %r10, %rax
        jb      .Linit_loop4
.Linit_tail:
        cmpq    %r11, %rax
        jae     .Linit_red
.Linit_loop1:
        vmovsd  (%rdi,%rax,8), %xmm1
        vsubsd  (%rsi,%rax,8), %xmm1, %xmm1
        vmovsd  %xmm1, (%rdx,%rax,8)
        vmovsd  %xmm1, (%rcx,%rax,8)
        vfmadd231sd %xmm1, %xmm1, %xmm3
        incq    %rax
        cmpq    %r11, %rax
        jb      .Linit_loop1
.Linit_red:
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm3, %xmm0, %xmm0
        vmovsd  %xmm0, -136(%rbp)

        /* ---- iterations ---- */
        xorq    %r15, %r15
        cmpq    $0, -72(%rbp)
        jle     .Ldone

.Lit_loop:
        movq    -104(%rbp), %rdi        /* p */
        movq    -112(%rbp), %rsi        /* q */
        call    .Lapply

        /* pq = dot(p,q) */
        movq    -104(%rbp), %rdi
        movq    -112(%rbp), %rsi
        movq    -120(%rbp), %r11
        xorq    %rax, %rax
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %xmm3, %xmm3, %xmm3
        movq    %r11, %r10
        andq    $-4, %r10
        testq   %r10, %r10
        je      .Lpq_tail
.Lpq_loop4:
        vmovupd (%rdi,%rax,8), %ymm1
        vmovupd (%rsi,%rax,8), %ymm2
        vfmadd231pd %ymm2, %ymm1, %ymm0
        addq    $4, %rax
        cmpq    %r10, %rax
        jb      .Lpq_loop4
.Lpq_tail:
        cmpq    %r11, %rax
        jae     .Lpq_red
.Lpq_loop1:
        vmovsd  (%rdi,%rax,8), %xmm1
        vmovsd  (%rsi,%rax,8), %xmm2
        vfmadd231sd %xmm2, %xmm1, %xmm3
        incq    %rax
        cmpq    %r11, %rax
        jb      .Lpq_loop1
.Lpq_red:
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm3, %xmm0, %xmm0

        /* alpha = rr / pq */
        vmovsd  -136(%rbp), %xmm1
        vdivsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, -144(%rbp)
        vbroadcastsd -144(%rbp), %ymm4

        /* x += alpha*p ; r -= alpha*q ; rr_new = dot(r,r) */
        movq    -88(%rbp), %rdi
        movq    -104(%rbp), %rsi
        movq    -96(%rbp), %rdx
        movq    -112(%rbp), %rcx
        movq    -120(%rbp), %r11
        xorq    %rax, %rax
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %xmm3, %xmm3, %xmm3
        movq    %r11, %r10
        andq    $-4, %r10
        testq   %r10, %r10
        je      .Lupd_tail
.Lupd_loop4:
        vmovupd (%rdi,%rax,8), %ymm1
        vmovupd (%rsi,%rax,8), %ymm2
        vfmadd231pd %ymm4, %ymm2, %ymm1
        vmovupd %ymm1, (%rdi,%rax,8)
        vmovupd (%rdx,%rax,8), %ymm1
        vmovupd (%rcx,%rax,8), %ymm2
        vfnmadd231pd %ymm4, %ymm2, %ymm1
        vmovupd %ymm1, (%rdx,%rax,8)
        vfmadd231pd %ymm1, %ymm1, %ymm0
        addq    $4, %rax
        cmpq    %r10, %rax
        jb      .Lupd_loop4
.Lupd_tail:
        cmpq    %r11, %rax
        jae     .Lupd_red
        vmovsd  -144(%rbp), %xmm5
.Lupd_loop1:
        vmovsd  (%rdi,%rax,8), %xmm1
        vmovsd  (%rsi,%rax,8), %xmm2
        vfmadd231sd %xmm5, %xmm2, %xmm1
        vmovsd  %xmm1, (%rdi,%rax,8)
        vmovsd  (%rdx,%rax,8), %xmm1
        vmovsd  (%rcx,%rax,8), %xmm2
        vfnmadd231sd %xmm5, %xmm2, %xmm1
        vmovsd  %xmm1, (%rdx,%rax,8)
        vfmadd231sd %xmm1, %xmm1, %xmm3
        incq    %rax
        cmpq    %r11, %rax
        jb      .Lupd_loop1
.Lupd_red:
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm3, %xmm0, %xmm0     /* rr_new */

        /* beta = rr_new / rr ; rr = rr_new */
        vmovsd  -136(%rbp), %xmm1
        vmovsd  %xmm0, -136(%rbp)
        vdivsd  %xmm1, %xmm0, %xmm1
        vmovsd  %xmm1, -144(%rbp)
        vbroadcastsd -144(%rbp), %ymm4

        /* p = r + beta*p */
        movq    -96(%rbp), %rdx
        movq    -104(%rbp), %rsi
        movq    -120(%rbp), %r11
        xorq    %rax, %rax
        movq    %r11, %r10
        andq    $-4, %r10
        testq   %r10, %r10
        je      .Lp_tail
.Lp_loop4:
        vmovupd (%rsi,%rax,8), %ymm1
        vmovupd (%rdx,%rax,8), %ymm2
        vfmadd132pd %ymm4, %ymm2, %ymm1
        vmovupd %ymm1, (%rsi,%rax,8)
        addq    $4, %rax
        cmpq    %r10, %rax
        jb      .Lp_loop4
.Lp_tail:
        cmpq    %r11, %rax
        jae     .Lp_next
        vmovsd  -144(%rbp), %xmm5
.Lp_loop1:
        vmovsd  (%rsi,%rax,8), %xmm1
        vmovsd  (%rdx,%rax,8), %xmm2
        vfmadd132sd %xmm5, %xmm2, %xmm1
        vmovsd  %xmm1, (%rsi,%rax,8)
        incq    %rax
        cmpq    %r11, %rax
        jb      .Lp_loop1
.Lp_next:
        incq    %r15
        cmpq    -72(%rbp), %r15
        jl      .Lit_loop

.Ldone:
        vmovsd  -136(%rbp), %xmm0
        vzeroupper
        addq    $192, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   cg, .-cg

/* ---------------------------------------------------------------
 * .Lapply : v = A*u,  rdi = u, rsi = v
 * Internal; reads sizes from the cg frame via %rbp.
 * Absent neighbours are handled by multiplying by a 0.0 mask and
 * reading the centre cell instead (always a valid address), so no
 * out-of-bounds access occurs.
 * --------------------------------------------------------------- */
.Lapply:
        movq    %rdi, -152(%rbp)
        movq    %rsi, -160(%rbp)

        movq    -64(%rbp), %r14         /* nz */
        movq    -128(%rbp), %r13        /* ny*nz */
        xorq    %r12, %r12              /* i */

.Lap_i:
        xorq    %rbx, %rbx              /* j */
.Lap_j:
        movq    %r12, %rax
        imulq   -56(%rbp), %rax
        addq    %rbx, %rax
        imulq   %r14, %rax              /* base element index */

        movq    -152(%rbp), %rdi
        leaq    (%rdi,%rax,8), %rdi     /* u row */
        movq    -160(%rbp), %rsi
        leaq    (%rsi,%rax,8), %rsi     /* v row */

        /* i-1 */
        movq    %r13, %rax
        shlq    $3, %rax                /* ny*nz*8 */
        movq    %rdi, %r8
        vxorpd  %ymm8, %ymm8, %ymm8
        testq   %r12, %r12
        je      1f
        subq    %rax, %r8
        vbroadcastsd .Lone(%rip), %ymm8
1:
        /* i+1 */
        movq    %rdi, %r9
        vxorpd  %ymm9, %ymm9, %ymm9
        movq    -48(%rbp), %rcx
        decq    %rcx
        cmpq    %rcx, %r12
        jge     2f
        addq    %rax, %r9
        vbroadcastsd .Lone(%rip), %ymm9
2:
        /* j-1 */
        movq    %r14, %rax
        shlq    $3, %rax                /* nz*8 */
        movq    %rdi, %r10
        vxorpd  %ymm10, %ymm10, %ymm10
        testq   %rbx, %rbx
        je      3f
        subq    %rax, %r10
        vbroadcastsd .Lone(%rip), %ymm10
3:
        /* j+1 */
        movq    %rdi, %r11
        vxorpd  %ymm11, %ymm11, %ymm11
        movq    -56(%rbp), %rcx
        decq    %rcx
        cmpq    %rcx, %rbx
        jge     4f
        addq    %rax, %r11
        vbroadcastsd .Lone(%rip), %ymm11
4:
        vbroadcastsd .Lsix(%rip), %ymm7

        movq    %r14, %rcx              /* nz */
        cmpq    $1, %rcx
        je      .Lap_nz1

        /* ---- k = 0 (has k+1, no k-1) ---- */
        vmovsd  (%rdi), %xmm1
        vmulsd  %xmm7, %xmm1, %xmm1
        vmovsd  (%r8), %xmm2
        vmulsd  %xmm8, %xmm2, %xmm2
        vsubsd  %xmm2, %xmm1, %xmm1
        vmovsd  (%r9), %xmm2
        vmulsd  %xmm9, %xmm2, %xmm2
        vsubsd  %xmm2, %xmm1, %xmm1
        vmovsd  (%r10), %xmm2
        vmulsd  %xmm10, %xmm2, %xmm2
        vsubsd  %xmm2, %xmm1, %xmm1
        vmovsd  (%r11), %xmm2
        vmulsd  %xmm11, %xmm2, %xmm2
        vsubsd  %xmm2, %xmm1, %xmm1
        vsubsd  8(%rdi), %xmm1, %xmm1
        vmovsd  %xmm1, (%rsi)

        /* ---- k = nz-1 (has k-1, no k+1) ---- */
        leaq    -8(,%rcx,8), %rdx       /* (nz-1)*8 */
        vmovsd  (%rdi,%rdx), %xmm1
        vmulsd  %xmm7, %xmm1, %xmm1
        vmovsd  (%r8,%rdx), %xmm2
        vmulsd  %xmm8, %xmm2, %xmm2
        vsubsd  %xmm2, %xmm1, %xmm1
        vmovsd  (%r9,%rdx), %xmm2
        vmulsd  %xmm9, %xmm2, %xmm2
        vsubsd  %xmm2, %xmm1, %xmm1
        vmovsd  (%r10,%rdx), %xmm2
        vmulsd  %xmm10, %xmm2, %xmm2
        vsubsd  %xmm2, %xmm1, %xmm1
        vmovsd  (%r11,%rdx), %xmm2
        vmulsd  %xmm11, %xmm2, %xmm2
        vsubsd  %xmm2, %xmm1, %xmm1
        vsubsd  -8(%rdi,%rdx), %xmm1, %xmm1
        vmovsd  %xmm1, (%rsi,%rdx)

        /* ---- interior k = 1 .. nz-2 ---- */
        cmpq    $2, %rcx
        jle     .Lap_j_next

        movq    $1, %rax                /* k */
        leaq    -1(%rcx), %rdx          /* exclusive limit = nz-1 */
        movq    %rdx, %r15
        subq    $3, %r15                /* vector bound: k < limit-3 */
        cmpq    %r15, %rax
        jae     .Lap_in_tail
.Lap_in_vec:
        vmovupd (%rdi,%rax,8), %ymm1
        vmulpd  %ymm7, %ymm1, %ymm1
        vmovupd (%r8,%rax,8), %ymm2
        vmulpd  %ymm8, %ymm2, %ymm2
        vsubpd  %ymm2, %ymm1, %ymm1
        vmovupd (%r9,%rax,8), %ymm2
        vmulpd  %ymm9, %ymm2, %ymm2
        vsubpd  %ymm2, %ymm1, %ymm1
        vmovupd (%r10,%rax,8), %ymm2
        vmulpd  %ymm10, %ymm2, %ymm2
        vsubpd  %ymm2, %ymm1, %ymm1
        vmovupd (%r11,%rax,8), %ymm2
        vmulpd  %ymm11, %ymm2, %ymm2
        vsubpd  %ymm2, %ymm1, %ymm1
        vmovupd -8(%rdi,%rax,8), %ymm2
        vsubpd  %ymm2, %ymm1, %ymm1
        vmovupd 8(%rdi,%rax,8), %ymm2
        vsubpd  %ymm2, %ymm1, %ymm1
        vmovupd %ymm1, (%rsi,%rax,8)
        addq    $4, %rax
        cmpq    %r15, %rax
        jb      .Lap_in_vec
.Lap_in_tail:
        cmpq    %rdx, %rax
        jae     .Lap_j_next
.Lap_in_s:
        vmovsd  (%rdi,%rax,8), %xmm1
        vmulsd  %xmm7, %xmm1, %xmm1
        vmovsd  (%r8,%rax,8), %xmm2
        vmulsd  %xmm8, %xmm2, %xmm2
        vsubsd  %xmm2, %xmm1, %xmm1
        vmovsd  (%r9,%rax,8), %xmm2
        vmulsd  %xmm9, %xmm2, %xmm2
        vsubsd  %xmm2, %xmm1, %xmm1
        vmovsd  (%r10,%rax,8), %xmm2
        vmulsd  %xmm10, %xmm2, %xmm2
        vsubsd  %xmm2, %xmm1, %xmm1
        vmovsd  (%r11,%rax,8), %xmm2
        vmulsd  %xmm11, %xmm2, %xmm2
        vsubsd  %xmm2, %xmm1, %xmm1
        vsubsd  -8(%rdi,%rax,8), %xmm1, %xmm1
        vsubsd  8(%rdi,%rax,8), %xmm1, %xmm1
        vmovsd  %xmm1, (%rsi,%rax,8)
        incq    %rax
        cmpq    %rdx, %rax
        jb      .Lap_in_s
        jmp     .Lap_j_next

.Lap_nz1:
        /* nz == 1: no k neighbours at all */
        vmovsd  (%rdi), %xmm1
        vmulsd  %xmm7, %xmm1, %xmm1
        vmovsd  (%r8), %xmm2
        vmulsd  %xmm8, %xmm2, %xmm2
        vsubsd  %xmm2, %xmm1, %xmm1
        vmovsd  (%r9), %xmm2
        vmulsd  %xmm9, %xmm2, %xmm2
        vsubsd  %xmm2, %xmm1, %xmm1
        vmovsd  (%r10), %xmm2
        vmulsd  %xmm10, %xmm2, %xmm2
        vsubsd  %xmm2, %xmm1, %xmm1
        vmovsd  (%r11), %xmm2
        vmulsd  %xmm11, %xmm2, %xmm2
        vsubsd  %xmm2, %xmm1, %xmm1
        vmovsd  %xmm1, (%rsi)

.Lap_j_next:
        incq    %rbx
        cmpq    -56(%rbp), %rbx
        jl      .Lap_j

        incq    %r12
        cmpq    -48(%rbp), %r12
        jl      .Lap_i
        ret

        .section .rodata
        .align  8
.Lone:  .double 1.0
.Lsix:  .double 6.0

        .section .note.GNU-stack,"",@progbits
