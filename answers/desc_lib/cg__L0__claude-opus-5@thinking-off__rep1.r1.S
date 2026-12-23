    .text
    .globl cg
    .type cg, @function

/*
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * rdi = nx, rsi = ny, rdx = nz, rcx = iters,
 * r8 = b, r9 = x, stack = work
 *
 * Frame setup:
 *   push rbp; mov rsp,rbp         -> work at 16(%rbp)
 *   push rbx,r12,r13,r14,r15      -> 5 pushes (40 bytes)
 *   sub $168, %rsp                -> locals live at -48(%rbp) .. -208(%rbp)
 *
 * Locals (all strictly below the saved registers):
 *   -48  : nx
 *   -56  : ny
 *   -64  : nz
 *   -72  : iters
 *   -80  : b
 *   -88  : x
 *   -96  : r   (work)
 *   -104 : p   (work + n)
 *   -112 : q   (work + 2n)
 *   -120 : n
 *   -128 : ny*nz
 *   -136 : rr
 *   -144 : alpha
 *   -152 : beta
 *   -160 : it
 */

cg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx                    /* -8(%rbp)  */
    pushq   %r12                    /* -16(%rbp) */
    pushq   %r13                    /* -24(%rbp) */
    pushq   %r14                    /* -32(%rbp) */
    pushq   %r15                    /* -40(%rbp) */
    subq    $176, %rsp

    movq    %rdi, -48(%rbp)         /* nx */
    movq    %rsi, -56(%rbp)         /* ny */
    movq    %rdx, -64(%rbp)         /* nz */
    movq    %rcx, -72(%rbp)         /* iters */
    movq    %r8,  -80(%rbp)         /* b */
    movq    %r9,  -88(%rbp)         /* x */

    movq    16(%rbp), %r10          /* work */

    /* n = nx*ny*nz ; nynz = ny*nz */
    movq    %rsi, %rax
    imulq   %rdx, %rax
    movq    %rax, -128(%rbp)        /* ny*nz */
    imulq   %rdi, %rax
    movq    %rax, -120(%rbp)        /* n */

    movq    %r10, -96(%rbp)         /* r = work */
    leaq    (%r10,%rax,8), %r11
    movq    %r11, -104(%rbp)        /* p = work + n */
    leaq    (%r11,%rax,8), %r11
    movq    %r11, -112(%rbp)        /* q = work + 2n */

    /* apply(x, q) */
    movq    -88(%rbp), %rsi         /* u = x */
    movq    -112(%rbp), %rdi        /* v = q */
    call    .Lapply

    /* r[i] = b[i] - q[i]; p[i] = r[i]; rr = dot(r,r) */
    movq    -80(%rbp), %rax         /* b */
    movq    -112(%rbp), %rbx        /* q */
    movq    -96(%rbp), %rcx         /* r */
    movq    -104(%rbp), %rdx        /* p */
    movq    -120(%rbp), %r8         /* n */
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
    vmovsd  %xmm0, -136(%rbp)       /* rr */

    /* main loop */
    movq    $0, -160(%rbp)
.Lmain_loop:
    movq    -160(%rbp), %rax
    cmpq    -72(%rbp), %rax
    jge     .Lmain_done

    /* apply(p, q) */
    movq    -104(%rbp), %rsi
    movq    -112(%rbp), %rdi
    call    .Lapply

    /* pq = dot(n, p, q) */
    movq    -104(%rbp), %rsi
    movq    -112(%rbp), %rdi
    movq    -120(%rbp), %rdx
    call    .Ldot
    /* alpha = rr / pq */
    vmovsd  -136(%rbp), %xmm1
    vdivsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, -144(%rbp)

    /* x[i] += alpha*p[i]; r[i] -= alpha*q[i] */
    movq    -88(%rbp), %rax         /* x */
    movq    -104(%rbp), %rbx        /* p */
    movq    -96(%rbp), %rcx         /* r */
    movq    -112(%rbp), %rdx        /* q */
    movq    -120(%rbp), %r8         /* n */
    xorq    %r9, %r9
    vmovsd  -144(%rbp), %xmm3       /* alpha */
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
    movq    -96(%rbp), %rsi
    movq    -96(%rbp), %rdi
    movq    -120(%rbp), %rdx
    call    .Ldot
    /* beta = rr_new / rr ; rr = rr_new */
    vmovsd  -136(%rbp), %xmm1
    vmovsd  %xmm0, -136(%rbp)
    vdivsd  %xmm1, %xmm0, %xmm2
    vmovsd  %xmm2, -152(%rbp)

    /* p[i] = r[i] + beta*p[i] */
    movq    -96(%rbp), %rcx         /* r */
    movq    -104(%rbp), %rbx        /* p */
    movq    -120(%rbp), %r8         /* n */
    xorq    %r9, %r9
    vmovsd  -152(%rbp), %xmm3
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

    incq    -160(%rbp)
    jmp     .Lmain_loop

.Lmain_done:
    vmovsd  -136(%rbp), %xmm0
    vzeroupper
    addq    $176, %rsp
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
    movq    -48(%rbp),  %r10        /* nx */
    movq    -56(%rbp),  %r11        /* ny */
    movq    -64(%rbp),  %r12        /* nz */
    movq    -128(%rbp), %r13        /* nynz */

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
