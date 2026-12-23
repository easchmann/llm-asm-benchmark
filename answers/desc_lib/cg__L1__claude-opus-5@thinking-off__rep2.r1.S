/* =====================================================================
 *  double cg(long nx, long ny, long nz, long iters,
 *            const double *b, double *x, double *work)
 *
 *  Conjugate gradient for the 7-point 3-D Laplacian stencil.
 *
 *  System V AMD64 arguments:
 *      rdi = nx   rsi = ny   rdx = nz   rcx = iters
 *      r8  = b    r9  = x    16(%rbp) = work
 *
 *  With n = nx*ny*nz the scratch array is split into
 *      r = work,   p = work + n,   q = work + 2*n
 *
 *  Only SSE2 / AVX / AVX2 instructions are used.  All do_* labels are
 *  local helpers defined in this file; no external function is called.
 * ===================================================================== */

/* ---- rbp-relative frame slots -------------------------------------- */
        .set    F_NX,    -48
        .set    F_NY,    -56
        .set    F_NZ,    -64
        .set    F_ITERS, -72
        .set    F_B,     -80
        .set    F_X,     -88
        .set    F_R,     -96
        .set    F_P,    -104
        .set    F_Q,    -112
        .set    F_N,    -120
        .set    F_NYZ,  -128
        .set    F_RR,   -136
        .set    F_ALPHA,-144
        .set    F_BETA, -152
        .set    F_TMP,  -160

        .section .rodata
        .align  32
.LC6:   .double 6.0
.LCm1:  .double -1.0
        .align  16
.LCsgn: .quad   0x8000000000000000
        .quad   0x8000000000000000

        .text
        .globl  cg
        .type   cg, @function
cg:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $200, %rsp

        movq    %rdi, F_NX(%rbp)
        movq    %rsi, F_NY(%rbp)
        movq    %rdx, F_NZ(%rbp)
        movq    %rcx, F_ITERS(%rbp)
        movq    %r8,  F_B(%rbp)
        movq    %r9,  F_X(%rbp)

        movq    %rsi, %rax
        imulq   %rdx, %rax
        movq    %rax, F_NYZ(%rbp)       /* ny*nz */
        imulq   %rdi, %rax
        movq    %rax, F_N(%rbp)         /* n */

        movq    16(%rbp), %rbx          /* work */
        movq    %rbx, F_R(%rbp)
        leaq    (%rbx,%rax,8), %rcx
        movq    %rcx, F_P(%rbp)
        leaq    (%rcx,%rax,8), %rcx
        movq    %rcx, F_Q(%rbp)

/* r = A(x) ; then r = b - r  (i.e. r = b + (-1)*r) */
        movq    F_X(%rbp), %r14
        movq    F_R(%rbp), %r15
        call    do_A

        vbroadcastsd .LCm1(%rip), %ymm8
        movq    F_R(%rbp), %r10         /* y = r  -> y = x + s*y */
        movq    F_B(%rbp), %r11         /* x = b              */
        movq    F_N(%rbp), %r12
        call    do_xpsy

/* p = r */
        movq    F_P(%rbp), %r10
        movq    F_R(%rbp), %r11
        movq    F_N(%rbp), %r12
        call    do_copy

/* rr = r.r */
        movq    F_R(%rbp), %r10
        movq    %r10, %r11
        movq    F_N(%rbp), %r12
        call    do_dot
        vmovsd  %xmm0, F_RR(%rbp)

.Lit:
        cmpq    $0, F_ITERS(%rbp)
        jle     .Lret

/* q = A(p) */
        movq    F_P(%rbp), %r14
        movq    F_Q(%rbp), %r15
        call    do_A

/* alpha = rr / (p.q) */
        movq    F_P(%rbp), %r10
        movq    F_Q(%rbp), %r11
        movq    F_N(%rbp), %r12
        call    do_dot

        vmovsd  F_RR(%rbp), %xmm1
        vdivsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, F_ALPHA(%rbp)

/* x = x + alpha*p */
        vbroadcastsd F_ALPHA(%rbp), %ymm8
        movq    F_X(%rbp), %r10
        movq    F_P(%rbp), %r11
        movq    F_N(%rbp), %r12
        call    do_axpy

/* r = r - alpha*q */
        vmovsd  F_ALPHA(%rbp), %xmm0
        vxorpd  .LCsgn(%rip), %xmm0, %xmm0
        vmovsd  %xmm0, F_TMP(%rbp)
        vbroadcastsd F_TMP(%rbp), %ymm8
        movq    F_R(%rbp), %r10
        movq    F_Q(%rbp), %r11
        movq    F_N(%rbp), %r12
        call    do_axpy

/* rr_new = r.r ; beta = rr_new/rr ; rr = rr_new */
        movq    F_R(%rbp), %r10
        movq    %r10, %r11
        movq    F_N(%rbp), %r12
        call    do_dot

        vdivsd  F_RR(%rbp), %xmm0, %xmm1
        vmovsd  %xmm0, F_RR(%rbp)
        vmovsd  %xmm1, F_BETA(%rbp)

/* p = r + beta*p */
        vbroadcastsd F_BETA(%rbp), %ymm8
        movq    F_P(%rbp), %r10         /* y = p */
        movq    F_R(%rbp), %r11         /* x = r */
        movq    F_N(%rbp), %r12
        call    do_xpsy

        decq    F_ITERS(%rbp)
        jmp     .Lit

.Lret:
        vmovsd  F_RR(%rbp), %xmm0
        vzeroupper
        addq    $200, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   cg, .-cg


/* =====================================================================
 *  do_copy:  r10[0..r12-1] = r11[0..r12-1]
 *  clobbers: rax, ymm0, ymm1
 * ===================================================================== */
        .type   do_copy, @function
do_copy:
        xorq    %rax, %rax
        movq    %r12, %r13
        andq    $-4, %r13
        testq   %r13, %r13
        jle     .Lcp_tail
.Lcp_loop:
        vmovupd (%r11,%rax,8), %ymm0
        vmovupd %ymm0, (%r10,%rax,8)
        addq    $4, %rax
        cmpq    %r13, %rax
        jl      .Lcp_loop
.Lcp_tail:
        cmpq    %r12, %rax
        jge     .Lcp_done
.Lcp_t1:
        vmovsd  (%r11,%rax,8), %xmm0
        vmovsd  %xmm0, (%r10,%rax,8)
        incq    %rax
        cmpq    %r12, %rax
        jl      .Lcp_t1
.Lcp_done:
        ret
        .size   do_copy, .-do_copy


/* =====================================================================
 *  do_dot:  xmm0 = sum_{i<r12} r10[i]*r11[i]
 *  clobbers: rax, r13, ymm0..ymm3
 * ===================================================================== */
        .type   do_dot, @function
do_dot:
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        xorq    %rax, %rax
        movq    %r12, %r13
        andq    $-8, %r13
        testq   %r13, %r13
        jle     .Ldot_v4
.Ldot_loop8:
        vmovupd (%r10,%rax,8), %ymm2
        vmulpd  (%r11,%rax,8), %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd 32(%r10,%rax,8), %ymm3
        vmulpd  32(%r11,%rax,8), %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $8, %rax
        cmpq    %r13, %rax
        jl      .Ldot_loop8
.Ldot_v4:
        vaddpd  %ymm1, %ymm0, %ymm0
        movq    %r12, %r13
        andq    $-4, %r13
        cmpq    %r13, %rax
        jge     .Ldot_red
.Ldot_loop4:
        vmovupd (%r10,%rax,8), %ymm2
        vmulpd  (%r11,%rax,8), %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $4, %rax
        cmpq    %r13, %rax
        jl      .Ldot_loop4
.Ldot_red:
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        /* scalar tail */
        cmpq    %r12, %rax
        jge     .Ldot_done
.Ldot_t1:
        vmovsd  (%r10,%rax,8), %xmm2
        vmulsd  (%r11,%rax,8), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        incq    %rax
        cmpq    %r12, %rax
        jl      .Ldot_t1
.Ldot_done:
        ret
        .size   do_dot, .-do_dot


/* =====================================================================
 *  do_axpy:  y = y + s*x    where y = r10, x = r11, n = r12,
 *            s broadcast in ymm8
 *  clobbers: rax, r13, ymm0..ymm2
 * ===================================================================== */
        .type   do_axpy, @function
do_axpy:
        xorq    %rax, %rax
        movq    %r12, %r13
        andq    $-4, %r13
        testq   %r13, %r13
        jle     .Lax_tail
.Lax_loop:
        vmovupd (%r11,%rax,8), %ymm0
        vmulpd  %ymm8, %ymm0, %ymm0
        vaddpd  (%r10,%rax,8), %ymm0, %ymm0
        vmovupd %ymm0, (%r10,%rax,8)
        addq    $4, %rax
        cmpq    %r13, %rax
        jl      .Lax_loop
.Lax_tail:
        cmpq    %r12, %rax
        jge     .Lax_done
.Lax_t1:
        vmovsd  (%r11,%rax,8), %xmm0
        vmulsd  %xmm8, %xmm0, %xmm0
        vaddsd  (%r10,%rax,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%r10,%rax,8)
        incq    %rax
        cmpq    %r12, %rax
        jl      .Lax_t1
.Lax_done:
        ret
        .size   do_axpy, .-do_axpy


/* =====================================================================
 *  do_xpsy:  y = x + s*y    where y = r10, x = r11, n = r12,
 *            s broadcast in ymm8
 *  clobbers: rax, r13, ymm0..ymm2
 * ===================================================================== */
        .type   do_xpsy, @function
do_xpsy:
        xorq    %rax, %rax
        movq    %r12, %r13
        andq    $-4, %r13
        testq   %r13, %r13
        jle     .Lxy_tail
.Lxy_loop:
        vmovupd (%r10,%rax,8), %ymm0
        vmulpd  %ymm8, %ymm0, %ymm0
        vaddpd  (%r11,%rax,8), %ymm0, %ymm0
        vmovupd %ymm0, (%r10,%rax,8)
        addq    $4, %rax
        cmpq    %r13, %rax
        jl      .Lxy_loop
.Lxy_tail:
        cmpq    %r12, %rax
        jge     .Lxy_done
.Lxy_t1:
        vmovsd  (%r10,%rax,8), %xmm0
        vmulsd  %xmm8, %xmm0, %xmm0
        vaddsd  (%r11,%rax,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%r10,%rax,8)
        incq    %rax
        cmpq    %r12, %rax
        jl      .Lxy_t1
.Lxy_done:
        ret
        .size   do_xpsy, .-do_xpsy


/* =====================================================================
 *  do_A:  out = A(in)      in = r14, out = r15
 *
 *  out[i,j,k] = 6*u - u[i-1] - u[i+1] - u[j-1] - u[j+1]
 *                   - u[k-1] - u[k+1]
 *  with out-of-range neighbours omitted.
 *
 *  Implementation: for each (i,j) line of length nz,
 *      base = (i*ny+j)*nz
 *      out = 6*u                         (vector)
 *      subtract i-1 plane  if i>0
 *      subtract i+1 plane  if i<nx-1
 *      subtract j-1 row    if j>0
 *      subtract j+1 row    if j<ny-1
 *      subtract k-1 / k+1 shifted along the line (scalar loop, cheap)
 *
 *  clobbers: rax, rbx, rcx, rdx, rsi, rdi, r8..r13, ymm0..ymm7
 * ===================================================================== */
        .type   do_A, @function
do_A:
        movq    F_NZ(%rbp), %r9         /* nz */
        movq    F_NYZ(%rbp), %r8        /* ny*nz */
        movq    F_NX(%rbp), %rbx        /* nx */
        movq    F_NY(%rbp), %rcx        /* ny */

        vbroadcastsd .LC6(%rip), %ymm7

        xorq    %r12, %r12              /* i */
.LA_i:
        cmpq    %rbx, %r12
        jge     .LA_done
        xorq    %r13, %r13              /* j */
.LA_j:
        cmpq    %rcx, %r13
        jge     .LA_i_next

        /* base = (i*ny + j)*nz */
        movq    %r12, %rax
        imulq   %rcx, %rax
        addq    %r13, %rax
        imulq   %r9, %rax               /* rax = base index */

        leaq    (%r14,%rax,8), %rsi     /* in  + base  (u line)   */
        leaq    (%r15,%rax,8), %rdi     /* out + base             */

        /* ---- out = 6*u (vector over k) ---- */
        xorq    %rax, %rax
        movq    %r9, %r10
        andq    $-4, %r10
        testq   %r10, %r10
        jle     .LA_6tail
.LA_6loop:
        vmovupd (%rsi,%rax,8), %ymm0
        vmulpd  %ymm7, %ymm0, %ymm0
        vmovupd %ymm0, (%rdi,%rax,8)
        addq    $4, %rax
        cmpq    %r10, %rax
        jl      .LA_6loop
.LA_6tail:
        cmpq    %r9, %rax
        jge     .LA_6done
.LA_6t1:
        vmovsd  (%rsi,%rax,8), %xmm0
        vmulsd  %xmm7, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi,%rax,8)
        incq    %rax
        cmpq    %r9, %rax
        jl      .LA_6t1
.LA_6done:

        /* ---- subtract i-1 plane ---- */
        testq   %r12, %r12
        jle     .LA_no_im
        movq    %r8, %rdx
        negq    %rdx                    /* -ny*nz elements */
        leaq    (%rsi,%rdx,8), %rdx
        call    do_A_sub
.LA_no_im:
        /* ---- subtract i+1 plane ---- */
        movq    %rbx, %rax
        decq    %rax
        cmpq    %rax, %r12
        jge     .LA_no_ip
        leaq    (%rsi,%r8,8), %rdx
        call    do_A_sub
.LA_no_ip:
        /* ---- subtract j-1 row ---- */
        testq   %r13, %r13
        jle     .LA_no_jm
        movq    %r9, %rdx
        negq    %rdx
        leaq    (%rsi,%rdx,8), %rdx
        call    do_A_sub
.LA_no_jm:
        /* ---- subtract j+1 row ---- */
        movq    %rcx, %rax
        decq    %rax
        cmpq    %rax, %r13
        jge     .LA_no_jp
        leaq    (%rsi,%r9,8), %rdx
        call    do_A_sub
.LA_no_jp:

        /* ---- subtract k-1 : out[k] -= u[k-1] for k=1..nz-1 ---- */
        movq    $1, %rax
        cmpq    %r9, %rax
        jge     .LA_kdone
.LA_km:
        vmovsd  (%rdi,%rax,8), %xmm0
        vsubsd  -8(%rsi,%rax,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi,%rax,8)
        incq    %rax
        cmpq    %r9, %rax
        jl      .LA_km
        /* ---- subtract k+1 : out[k] -= u[k+1] for k=0..nz-2 ---- */
        xorq    %rax, %rax
        movq    %r9, %r10
        decq    %r10
.LA_kp:
        vmovsd  (%rdi,%rax,8), %xmm0
        vsubsd  8(%rsi,%rax,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi,%rax,8)
        incq    %rax
        cmpq    %r10, %rax
        jl      .LA_kp
.LA_kdone:

        incq    %r13
        jmp     .LA_j
.LA_i_next:
        incq    %r12
        jmp     .LA_i
.LA_done:
        ret
        .size   do_A, .-do_A


/* ---------------------------------------------------------------------
 *  do_A_sub:  out_line[k] -= src[k] for k = 0..nz-1
 *      rdi = out line, rdx = src line, r9 = nz
 *  clobbers: rax, r11, ymm0, ymm1
 * ------------------------------------------------------------------- */
        .type   do_A_sub, @function
do_A_sub:
        xorq    %rax, %rax
        movq    %r9, %r11
        andq    $-4, %r11
        testq   %r11, %r11
        jle     .LAs_tail
.LAs_loop:
        vmovupd (%rdi,%rax,8), %ymm0
        vsubpd  (%rdx,%rax,8), %ymm0, %ymm0
        vmovupd %ymm0, (%rdi,%rax,8)
        addq    $4, %rax
        cmpq    %r11, %rax
        jl      .LAs_loop
.LAs_tail:
        cmpq    %r9, %rax
        jge     .LAs_done
.LAs_t1:
        vmovsd  (%rdi,%rax,8), %xmm0
        vsubsd  (%rdx,%rax,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi,%rax,8)
        incq    %rax
        cmpq    %r9, %rax
        jl      .LAs_t1
.LAs_done:
        ret
        .size   do_A_sub, .-do_A_sub
