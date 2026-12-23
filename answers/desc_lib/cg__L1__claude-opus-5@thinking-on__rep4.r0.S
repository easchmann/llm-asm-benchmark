/* cg: conjugate gradient with 7-point Laplacian stencil
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 * System V AMD64 ABI, AVX/AVX2 (no AVX-512, no FMA).
 *
 * work layout:  r = work, p = work + N, q = work + 2N   (N = nx*ny*nz)
 */

    .text
    .globl cg
    .type  cg, @function

/* ---- stack frame locals (rbp relative) ---- */
L_nx   = -56
L_ny   = -64
L_nz   = -72
L_N    = -80
L_bp   = -88
L_xp   = -96
L_rp   = -104
L_pp   = -112
L_qp   = -120
L_it   = -128
L_rr   = -136
L_si8  = -144            /* ny*nz*8  (i stride, bytes)  */
L_sz8  = -152            /* nz*8     (j stride, bytes)  */
L_i    = -160
L_j    = -168
L_ui   = -176
L_oi   = -184

cg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $200, %rsp

    movq    %rdi, L_nx(%rbp)
    movq    %rsi, L_ny(%rbp)
    movq    %rdx, L_nz(%rbp)
    movq    %rcx, L_it(%rbp)
    movq    %r8,  L_bp(%rbp)
    movq    %r9,  L_xp(%rbp)

    /* N = nx*ny*nz */
    movq    %rdi, %rax
    imulq   %rsi, %rax
    imulq   %rdx, %rax
    movq    %rax, L_N(%rbp)

    /* strides in bytes */
    movq    %rsi, %rbx
    imulq   %rdx, %rbx
    shlq    $3, %rbx
    movq    %rbx, L_si8(%rbp)
    movq    %rdx, %rbx
    shlq    $3, %rbx
    movq    %rbx, L_sz8(%rbp)

    /* work pointers */
    movq    16(%rbp), %r10              /* work */
    movq    %r10, L_rp(%rbp)
    leaq    (%r10,%rax,8), %r11
    movq    %r11, L_pp(%rbp)
    leaq    (%r11,%rax,8), %r11
    movq    %r11, L_qp(%rbp)

    /* ---------------- q = A(x) ---------------- */
    movq    L_xp(%rbp), %rdi
    movq    L_qp(%rbp), %rsi
    call    .Lstencil

    /* ------- r = b - q ; p = r ; rr = r.r ------- */
    movq    L_bp(%rbp), %rsi
    movq    L_qp(%rbp), %rdx
    movq    L_rp(%rbp), %rdi
    movq    L_pp(%rbp), %r8
    movq    L_N(%rbp),  %r9
    leaq    -3(%r9), %r10
    xorq    %rcx, %rcx
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm3, %xmm3, %xmm3
.Linitv:
    cmpq    %r10, %rcx
    jge     .Linits
    vmovupd (%rsi,%rcx,8), %ymm1
    vsubpd  (%rdx,%rcx,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdi,%rcx,8)
    vmovupd %ymm1, (%r8,%rcx,8)
    vmulpd  %ymm1, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %rcx
    jmp     .Linitv
.Linits:
    cmpq    %r9, %rcx
    jge     .Linitd
    vmovsd  (%rsi,%rcx,8), %xmm1
    vsubsd  (%rdx,%rcx,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi,%rcx,8)
    vmovsd  %xmm1, (%r8,%rcx,8)
    vmulsd  %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3
    addq    $1, %rcx
    jmp     .Linits
.Linitd:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vmovsd  %xmm1, L_rr(%rbp)

    /* ---------------- iterations ---------------- */
.Lloop:
    cmpq    $0, L_it(%rbp)
    jle     .Ldone

    /* q = A(p), xmm0 = p.q */
    movq    L_pp(%rbp), %rdi
    movq    L_qp(%rbp), %rsi
    call    .Lstencil

    /* alpha = rr / (p.q) */
    vmovsd  L_rr(%rbp), %xmm1
    vdivsd  %xmm0, %xmm1, %xmm8
    vbroadcastsd %xmm8, %ymm5

    /* x += alpha*p ; r -= alpha*q ; rr_new = r.r */
    movq    L_xp(%rbp), %rax
    movq    L_pp(%rbp), %rbx
    movq    L_rp(%rbp), %rcx
    movq    L_qp(%rbp), %rdx
    movq    L_N(%rbp),  %r9
    leaq    -3(%r9), %r10
    xorq    %rsi, %rsi
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm3, %xmm3, %xmm3
.Lupdv:
    cmpq    %r10, %rsi
    jge     .Lupds
    vmovupd (%rbx,%rsi,8), %ymm1
    vmulpd  %ymm5, %ymm1, %ymm1
    vmovupd (%rax,%rsi,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rax,%rsi,8)
    vmovupd (%rdx,%rsi,8), %ymm6
    vmulpd  %ymm5, %ymm6, %ymm6
    vmovupd (%rcx,%rsi,8), %ymm7
    vsubpd  %ymm6, %ymm7, %ymm7
    vmovupd %ymm7, (%rcx,%rsi,8)
    vmulpd  %ymm7, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm0, %ymm0
    addq    $4, %rsi
    jmp     .Lupdv
.Lupds:
    cmpq    %r9, %rsi
    jge     .Lupdd
    vmovsd  (%rbx,%rsi,8), %xmm1
    vmulsd  %xmm8, %xmm1, %xmm1
    vaddsd  (%rax,%rsi,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rax,%rsi,8)
    vmovsd  (%rdx,%rsi,8), %xmm2
    vmulsd  %xmm8, %xmm2, %xmm2
    vmovsd  (%rcx,%rsi,8), %xmm6
    vsubsd  %xmm2, %xmm6, %xmm6
    vmovsd  %xmm6, (%rcx,%rsi,8)
    vmulsd  %xmm6, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm3, %xmm3
    addq    $1, %rsi
    jmp     .Lupds
.Lupdd:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1          /* xmm1 = rr_new */

    /* beta = rr_new / rr ; rr = rr_new */
    vmovsd  L_rr(%rbp), %xmm2
    vdivsd  %xmm2, %xmm1, %xmm8
    vmovsd  %xmm1, L_rr(%rbp)
    vbroadcastsd %xmm8, %ymm5

    /* p = r + beta*p */
    movq    L_rp(%rbp), %rcx
    movq    L_pp(%rbp), %rbx
    movq    L_N(%rbp),  %r9
    leaq    -3(%r9), %r10
    xorq    %rsi, %rsi
.Lpv:
    cmpq    %r10, %rsi
    jge     .Lps
    vmovupd (%rbx,%rsi,8), %ymm1
    vmulpd  %ymm5, %ymm1, %ymm1
    vaddpd  (%rcx,%rsi,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rbx,%rsi,8)
    addq    $4, %rsi
    jmp     .Lpv
.Lps:
    cmpq    %r9, %rsi
    jge     .Lpd
    vmovsd  (%rbx,%rsi,8), %xmm1
    vmulsd  %xmm8, %xmm1, %xmm1
    vaddsd  (%rcx,%rsi,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rbx,%rsi,8)
    addq    $1, %rsi
    jmp     .Lps
.Lpd:
    decq    L_it(%rbp)
    jmp     .Lloop

.Ldone:
    vmovsd  L_rr(%rbp), %xmm0
    addq    $200, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    vzeroupper
    ret

/* =====================================================================
 * .Lstencil:  out = A(in), returns dot(in,out) in xmm0
 *   rdi = in, rsi = out.  Clobbers all caller-registers; all persistent
 *   state of cg lives in the stack frame.
 *
 * Missing i/j neighbour rows are replaced by the centre row and the
 * diagonal coefficient is raised by one for each such replacement
 * (6 + #missing), which is exactly equivalent to leaving them out.
 * The k-direction boundaries are handled by scalar prologue/epilogue.
 * =====================================================================*/
.Lstencil:
    movq    %rdi, L_ui(%rbp)
    movq    %rsi, L_oi(%rbp)
    vxorpd  %xmm14, %xmm14, %xmm14        /* vector dot accumulator */
    vxorpd  %xmm15, %xmm15, %xmm15        /* scalar dot accumulator */
    movq    $0, L_i(%rbp)

.LsI:
    movq    L_ui(%rbp), %rax              /* centre plane/row base */
    movq    L_oi(%rbp), %rbx
    xorl    %edi, %edi                    /* missing count (i dir) */
    movq    L_si8(%rbp), %r13
    movq    L_i(%rbp), %r14
    testq   %r14, %r14
    jne     .LsIm1
    movq    %rax, %r8
    incl    %edi
    jmp     .LsIm2
.LsIm1:
    movq    %rax, %r8
    subq    %r13, %r8
.LsIm2:
    leaq    1(%r14), %r15
    cmpq    L_nx(%rbp), %r15
    jl      .LsIp1
    movq    %rax, %r9
    incl    %edi
    jmp     .LsIp2
.LsIp1:
    movq    %rax, %r9
    addq    %r13, %r9
.LsIp2:
    movq    $0, L_j(%rbp)

.LsJ:
    movl    %edi, %r12d                   /* total missing count */
    movq    L_sz8(%rbp), %r13
    movq    L_j(%rbp), %r14
    testq   %r14, %r14
    jne     .LsJm1
    movq    %rax, %r10
    incl    %r12d
    jmp     .LsJm2
.LsJm1:
    movq    %rax, %r10
    subq    %r13, %r10
.LsJm2:
    leaq    1(%r14), %r15
    cmpq    L_ny(%rbp), %r15
    jl      .LsJp1
    movq    %rax, %r11
    incl    %r12d
    jmp     .LsJp2
.LsJp1:
    movq    %rax, %r11
    addq    %r13, %r11
.LsJp2:
    addl    $6, %r12d                     /* d = 6 + missing */
    leaq    .Ldtab(%rip), %r13
    vmovsd  (%r13,%r12,8), %xmm1
    vbroadcastsd %xmm1, %ymm0

    /* ---- k = 0 ---- */
    vmovsd  (%rax), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm3
    vsubsd  (%r8),  %xmm3, %xmm3
    vsubsd  (%r9),  %xmm3, %xmm3
    vsubsd  (%r10), %xmm3, %xmm3
    vsubsd  (%r11), %xmm3, %xmm3
    movq    L_nz(%rbp), %rdx
    cmpq    $1, %rdx
    je      .Lsk0s
    vsubsd  8(%rax), %xmm3, %xmm3
.Lsk0s:
    vmovsd  %xmm3, (%rbx)
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm15, %xmm15
    cmpq    $1, %rdx
    je      .LsRowEnd

    /* ---- k = nz-1 ---- */
    leaq    -8(,%rdx,8), %rsi             /* (nz-1)*8 */
    vmovsd  (%rax,%rsi), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm3
    vsubsd  (%r8,%rsi),  %xmm3, %xmm3
    vsubsd  (%r9,%rsi),  %xmm3, %xmm3
    vsubsd  (%r10,%rsi), %xmm3, %xmm3
    vsubsd  (%r11,%rsi), %xmm3, %xmm3
    vsubsd  -8(%rax,%rsi), %xmm3, %xmm3
    vmovsd  %xmm3, (%rbx,%rsi)
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm15, %xmm15

    /* ---- middle k = 1 .. nz-2 ---- */
    movq    $8, %rcx
    leaq    -40(,%rdx,8), %r13            /* (nz-5)*8 */
.LsV:
    cmpq    %r13, %rcx
    jg      .LsS
    vmovupd (%rax,%rcx), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm3
    vsubpd  (%r8,%rcx),  %ymm3, %ymm3
    vsubpd  (%r9,%rcx),  %ymm3, %ymm3
    vsubpd  (%r10,%rcx), %ymm3, %ymm3
    vsubpd  (%r11,%rcx), %ymm3, %ymm3
    vsubpd  -8(%rax,%rcx), %ymm3, %ymm3
    vsubpd  8(%rax,%rcx),  %ymm3, %ymm3
    vmovupd %ymm3, (%rbx,%rcx)
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm14, %ymm14
    addq    $32, %rcx
    jmp     .LsV
.LsS:
    cmpq    %rsi, %rcx
    jge     .LsRowEnd
    vmovsd  (%rax,%rcx), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm3
    vsubsd  (%r8,%rcx),  %xmm3, %xmm3
    vsubsd  (%r9,%rcx),  %xmm3, %xmm3
    vsubsd  (%r10,%rcx), %xmm3, %xmm3
    vsubsd  (%r11,%rcx), %xmm3, %xmm3
    vsubsd  -8(%rax,%rcx), %xmm3, %xmm3
    vsubsd  8(%rax,%rcx),  %xmm3, %xmm3
    vmovsd  %xmm3, (%rbx,%rcx)
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm15, %xmm15
    addq    $8, %rcx
    jmp     .LsS

.LsRowEnd:
    movq    L_sz8(%rbp), %r13
    addq    %r13, %rax
    addq    %r13, %rbx
    addq    %r13, %r8
    addq    %r13, %r9
    incq    L_j(%rbp)
    movq    L_j(%rbp), %r14
    cmpq    L_ny(%rbp), %r14
    jl      .LsJ

    movq    L_si8(%rbp), %r13
    addq    %r13, L_ui(%rbp)
    addq    %r13, L_oi(%rbp)
    incq    L_i(%rbp)
    movq    L_i(%rbp), %r14
    cmpq    L_nx(%rbp), %r14
    jl      .LsI

    /* reduce dot product */
    vextractf128 $1, %ymm14, %xmm0
    vaddpd  %xmm14, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm15, %xmm0, %xmm0
    ret

    .size   cg, .-cg

    .section .rodata
    .align  32
.Ldtab:
    .double 0.0
    .double 1.0
    .double 2.0
    .double 3.0
    .double 4.0
    .double 5.0
    .double 6.0
    .double 7.0
    .double 8.0
    .double 9.0
    .double 10.0

    .section .note.GNU-stack,"",@progbits
