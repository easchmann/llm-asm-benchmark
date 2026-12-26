    .text
    .globl cg
    .type cg, @function

/*
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * rdi = nx, rsi = ny, rdx = nz, rcx = iters,
 * r8 = b, r9 = x, [rsp+8] = work
 */

/* ---- stack frame layout (relative to rbp) ----
   -8   : nx
   -16  : ny
   -24  : nz
   -32  : iters
   -40  : b
   -48  : x
   -56  : r   (work)
   -64  : p   (work + n)
   -72  : q   (work + 2n)
   -80  : n
   -88  : ny*nz
   -96  : rr
   -104 : alpha
   -112 : beta
   -120 : it
*/

cg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $152, %rsp

    movq    %rdi, -8(%rbp)          /* nx */
    movq    %rsi, -16(%rbp)         /* ny */
    movq    %rdx, -24(%rbp)         /* nz */
    movq    %rcx, -32(%rbp)         /* iters */
    movq    %r8,  -40(%rbp)         /* b */
    movq    %r9,  -48(%rbp)         /* x */

    movq    16(%rbp), %r10          /* work */

    /* n = nx*ny*nz ; nynz = ny*nz */
    movq    %rsi, %rax
    imulq   %rdx, %rax
    movq    %rax, -88(%rbp)         /* ny*nz */
    imulq   %rdi, %rax
    movq    %rax, -80(%rbp)         /* n */

    movq    %r10, -56(%rbp)         /* r = work */
    leaq    (%r10,%rax,8), %r11
    movq    %r11, -64(%rbp)         /* p = work + n */
    leaq    (%r11,%rax,8), %r11
    movq    %r11, -72(%rbp)         /* q = work + 2n */

    /* apply(x, q) */
    movq    -48(%rbp), %rsi         /* u = x */
    movq    -72(%rbp), %rdi         /* v = q */
    call    .Lapply

    /* r[i] = b[i] - q[i]; p[i] = r[i]; rr = dot(r,r) */
    movq    -40(%rbp), %rax         /* b */
    movq    -72(%rbp), %rbx         /* q */
    movq    -56(%rbp), %rcx         /* r */
    movq    -64(%rbp), %rdx         /* p */
    movq    -80(%rbp), %r8          /* n */
    xorq    %r9, %r9
    vxorpd  %xmm0, %xmm0, %xmm0     /* accumulator */
.Linit_loop:
    cmpq    %r8, %r9
    jge     .Linit_done
    vmovsd  (%rax,%r9,8), %xmm1
    vsubsd  (%rbx,%r9,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rcx,%r9,8)
    vmovsd  %xmm1, (%rdx,%r9,8)
    vmulsd  %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %r9
    jmp     .Linit_loop
.Linit_done:
    vmovsd  %xmm0, -96(%rbp)        /* rr */

    /* main loop */
    movq    $0, -120(%rbp)
.Lmain_loop:
    movq    -120(%rbp), %rax
    cmpq    -32(%rbp), %rax
    jge     .Lmain_done

    /* apply(p, q) */
    movq    -64(%rbp), %rsi
    movq    -72(%rbp), %rdi
    call    .Lapply

    /* pq = dot(n, p, q) */
    movq    -64(%rbp), %rsi
    movq    -72(%rbp), %rdi
    movq    -80(%rbp), %rdx
    call    .Ldot
    /* alpha = rr / pq */
    vmovsd  -96(%rbp), %xmm1
    vdivsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, -104(%rbp)

    /* x[i] += alpha*p[i]; r[i] -= alpha*q[i] */
    movq    -48(%rbp), %rax         /* x */
    movq    -64(%rbp), %rbx         /* p */
    movq    -56(%rbp), %rcx         /* r */
    movq    -72(%rbp), %rdx         /* q */
    movq    -80(%rbp), %r8          /* n */
    xorq    %r9, %r9
    vbroadcastsd -104(%rbp), %ymm3  /* alpha */
.Lupd_loop:
    cmpq    %r8, %r9
    jge     .Lupd_done
    vmovsd  (%rax,%r9,8), %xmm0
    vmovsd  (%rbx,%r9,8), %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax,%r9,8)
    vmovsd  (%rcx,%r9,8), %xmm0
    vmovsd  (%rdx,%r9,8), %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%r9,8)
    incq    %r9
    jmp     .Lupd_loop
.Lupd_done:

    /* rr_new = dot(n, r, r) */
    movq    -56(%rbp), %rsi
    movq    -56(%rbp), %rdi
    movq    -80(%rbp), %rdx
    call    .Ldot
    /* beta = rr_new / rr ; rr = rr_new */
    vmovsd  -96(%rbp), %xmm1
    vmovsd  %xmm0, -96(%rbp)
    vdivsd  %xmm1, %xmm0, %xmm2
    vmovsd  %xmm2, -112(%rbp)

    /* p[i] = r[i] + beta*p[i] */
    movq    -56(%rbp), %rcx         /* r */
    movq    -64(%rbp), %rbx         /* p */
    movq    -80(%rbp), %r8          /* n */
    xorq    %r9, %r9
    vmovsd  -112(%rbp), %xmm3
.Lp_loop:
    cmpq    %r8, %r9
    jge     .Lp_done
    vmovsd  (%rbx,%r9,8), %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    vaddsd  (%rcx,%r9,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx,%r9,8)
    incq    %r9
    jmp     .Lp_loop
.Lp_done:

    incq    -120(%rbp)
    jmp     .Lmain_loop

.Lmain_done:
    vmovsd  -96(%rbp), %xmm0
    vzeroupper
    addq    $152, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

/* ---------------------------------------------------------------
 * .Ldot : rdi = a, rsi = b, rdx = n  ->  xmm0 = sum a[i]*b[i]
 * Strictly sequential accumulation to match the reference exactly.
 * --------------------------------------------------------------- */
.Ldot:
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rax, %rax
.Ldot_loop:
    cmpq    %rdx, %rax
    jge     .Ldot_done
    vmovsd  (%rdi,%rax,8), %xmm1
    vmulsd  (%rsi,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .Ldot_loop
.Ldot_done:
    ret

/* ---------------------------------------------------------------
 * .Lapply : rsi = u (input), rdi = v (output)
 * Uses nx, ny, nz, ny*nz from the frame.
 * Clobbers rax, rbx, rcx, rdx, r8..r15, xmm0-xmm7, ymm0-ymm7.
 *
 * s = 6*u[c]
 *     - (i>0    ? u[c-nynz] : 0)
 *     - (i<nx-1 ? u[c+nynz] : 0)
 *     - (j>0    ? u[c-nz]   : 0)
 *     - (j<ny-1 ? u[c+nz]   : 0)
 *     - (k>0    ? u[c-1]    : 0)
 *     - (k<nz-1 ? u[c+1]    : 0)
 * --------------------------------------------------------------- */
.Lapply:
    movq    -8(%rbp),  %r10         /* nx */
    movq    -16(%rbp), %r11         /* ny */
    movq    -24(%rbp), %r12         /* nz */
    movq    -88(%rbp), %r13         /* nynz */

    vmovsd  .LC6(%rip), %xmm7       /* 6.0 */

    xorq    %r14, %r14              /* i = 0 */
.Lap_i:
    cmpq    %r10, %r14
    jge     .Lap_done

    xorq    %r15, %r15              /* j = 0 */
.Lap_j:
    cmpq    %r11, %r15
    jge     .Lap_i_next

    /* base = (i*ny + j)*nz */
    movq    %r14, %rax
    imulq   %r11, %rax
    addq    %r15, %rax
    imulq   %r12, %rax              /* rax = base index */

    /* byte pointers: rbx = &u[base], rcx = &v[base] */
    leaq    (%rsi,%rax,8), %rbx
    leaq    (%rdi,%rax,8), %rcx

    xorq    %rdx, %rdx              /* k = 0 */
.Lap_k:
    cmpq    %r12, %rdx
    jge     .Lap_j_next

    vmulsd  (%rbx,%rdx,8), %xmm7, %xmm0   /* s = 6*u[c] */

    /* i > 0 : subtract u[c - nynz] */
    testq   %r14, %r14
    jle     .Lap_no_im
    movq    %rdx, %rax
    subq    %r13, %rax
    vsubsd  (%rbx,%rax,8), %xmm0, %xmm0
.Lap_no_im:
    /* i < nx-1 : subtract u[c + nynz] */
    movq    %r10, %rax
    decq    %rax
    cmpq    %rax, %r14
    jge     .Lap_no_ip
    movq    %rdx, %rax
    addq    %r13, %rax
    vsubsd  (%rbx,%rax,8), %xmm0, %xmm0
.Lap_no_ip:
    /* j > 0 : subtract u[c - nz] */
    testq   %r15, %r15
    jle     .Lap_no_jm
    movq    %rdx, %rax
    subq    %r12, %rax
    vsubsd  (%rbx,%rax,8), %xmm0, %xmm0
.Lap_no_jm:
    /* j < ny-1 : subtract u[c + nz] */
    movq    %r11, %rax
    decq    %rax
    cmpq    %rax, %r15
    jge     .Lap_no_jp
    movq    %rdx, %rax
    addq    %r12, %rax
    vsubsd  (%rbx,%rax,8), %xmm0, %xmm0
.Lap_no_jp:
    /* k > 0 : subtract u[c - 1] */
    testq   %rdx, %rdx
    jle     .Lap_no_km
    movq    %rdx, %rax
    decq    %rax
    vsubsd  (%rbx,%rax,8), %xmm0, %xmm0
.Lap_no_km:
    /* k < nz-1 : subtract u[c + 1] */
    movq    %r12, %rax
    decq    %rax
    cmpq    %rax, %rdx
    jge     .Lap_no_kp
    movq    %rdx, %rax
    incq    %rax
    vsubsd  (%rbx,%rax,8), %xmm0, %xmm0
.Lap_no_kp:

    vmovsd  %xmm0, (%rcx,%rdx,8)
    incq    %rdx
    jmp     .Lap_k

.Lap_j_next:
    incq    %r15
    jmp     .Lap_j

.Lap_i_next:
    incq    %r14
    jmp     .Lap_i

.Lap_done:
    ret

    .size cg, .-cg

    .section .rodata
    .align 8
.LC6:
    .double 6.0
