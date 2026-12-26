/* cg.s — Conjugate Gradient iteration kernel for 3D grid */
    .text
    .globl  cg
    .type   cg, @function

/* Register usage:
   rdi = nx, rsi = ny, rdx = nz, rcx = iters,
   r8  = b, r9  = x, stack: work (at rbp+16)
   r10 = n = nx*ny*nz
   r11 = ny*nz (stride between i layers)
   r12 = nz     (stride between j layers)
   r13 = p, r14 = r, r15 = q
   rbx = loop counter for flat loops
*/

cg:
    push    rbp
    mov     rbp, rsp
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15
    sub     rsp, 24                 /* for local rr, alpha, beta */

    /* compute n = nx*ny*nz and stride ny*nz */
    mov     rax, rsi               /* ny */
    imul    rax, rdx               /* ny*nz */
    mov     r11, rax               /* r11 = ny*nz */
    mov     rax, rdi               /* nx */
    imul    rax, r11               /* nx*ny*nz */
    mov     r10, rax               /* r10 = n */

    /* work pointer */
    mov     rax, 16(%rbp)          /* work */
    mov     r13, rax               /* p = work */
    lea     r14, 0(%rax,%r10,8)    /* r = work + n */
    lea     r15, 0(%rax,%r10,16)   /* q = work + 2*n */

    /* q = apply(x) */
    mov     %rdi, %rdi             /* nx */
    mov     %rsi, %rsi             /* ny */
    mov     %rdx, %rdx             /* nz */
    mov     %r9, %rcx              /* u = x */
    mov     %r15, %r8              /* v = q */
    call    apply_internal

    /* r[i] = b[i] - q[i]; p[i] = r[i] */
    xor     %eax, %eax
.Linit_loop:
    cmp     %rax, %r10
    jge     .Linit_done
    movsd   (%r8,%rax,8), %xmm0    /* b[i] */
    movsd   (%r15,%rax,8), %xmm1   /* q[i] */
    subsd   %xmm1, %xmm0
    movsd   %xmm0, (%r14,%rax,8)   /* r[i] */
    movsd   %xmm0, (%r13,%rax,8)   /* p[i] */
    inc     %rax
    jmp     .Linit_loop
.Linit_done:

    /* rr = dot(n, r, r) */
    mov     %r10, %rdi
    mov     %r14, %rsi
    mov     %r14, %rdx
    call    dot_internal
    movsd   %xmm0, -8(%rbp)        /* store rr */

    /* main iteration loop */
    test    %rcx, %rcx
    jle     .Ldone

.Liter_loop:
    /* apply(nx, ny, nz, p, q) */
    mov     %rdi, %rdi             /* nx */
    mov     %rsi, %rsi             /* ny */
    mov     %rdx, %rdx             /* nz */
    mov     %r13, %rcx             /* u = p */
    mov     %r15, %r8              /* v = q */
    call    apply_internal

    /* alpha = rr / dot(n, p, q) */
    mov     %r10, %rdi
    mov     %r13, %rsi
    mov     %r15, %rdx
    call    dot_internal
    movsd   -8(%rbp), %xmm1        /* rr */
    divsd   %xmm0, %xmm1           /* alpha = rr / dot */
    movsd   %xmm1, -16(%rbp)       /* store alpha */

    /* x[i] += alpha*p[i]; r[i] -= alpha*q[i] */
    movsd   -16(%rbp), %xmm3       /* alpha */
    xor     %eax, %eax
.Lcg_update:
    cmp     %rax, %r10
    jge     .Lupdate_done
    movsd   (%r9,%rax,8), %xmm0    /* x[i] */
    movsd   (%r13,%rax,8), %xmm2   /* p[i] */
    mulsd   %xmm3, %xmm2           /* alpha*p[i] */
    addsd   %xmm2, %xmm0
    movsd   %xmm0, (%r9,%rax,8)    /* x[i] update */

    movsd   (%r14,%rax,8), %xmm0   /* r[i] */
    movsd   (%r15,%rax,8), %xmm2   /* q[i] */
    mulsd   %xmm3, %xmm2           /* alpha*q[i] */
    subsd   %xmm2, %xmm0
    movsd   %xmm0, (%r14,%rax,8)   /* r[i] update */
    inc     %rax
    jmp     .Lcg_update
.Lupdate_done:

    /* rr_new = dot(n, r, r); beta = rr_new / rr; rr = rr_new */
    mov     %r10, %rdi
    mov     %r14, %rsi
    mov     %r14, %rdx
    call    dot_internal
    movsd   %xmm0, -24(%rbp)       /* rr_new */
    movsd   -8(%rbp), %xmm1        /* old rr */
    divsd   %xmm1, %xmm0           /* beta = rr_new / rr */
    movsd   %xmm0, -8(%rbp)        /* rr = rr_new (store beta in xmm0 for now) */
    movsd   %xmm0, -16(%rbp)       /* store beta as well (reuse alpha cell) */

    /* p[i] = r[i] + beta*p[i] */
    movsd   -16(%rbp), %xmm3       /* beta */
    xor     %eax, %eax
.Lp_update:
    cmp     %rax, %r10
    jge     .Lp_done
    movsd   (%r14,%rax,8), %xmm0   /* r[i] */
    movsd   (%r13,%rax,8), %xmm1   /* p[i] */
    mulsd   %xmm3, %xmm1           /* beta*p[i] */
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r13,%rax,8)   /* p[i] = r[i] + beta*p[i] */
    inc     %rax
    jmp     .Lp_update
.Lp_done:

    dec     %rcx
    jnz     .Liter_loop

.Ldone:
    /* return rr */
    movsd   -8(%rbp), %xmm0
    add     $24, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.size   cg, .-cg

/* ------------------------------------------------------------
   apply_internal:
   rdi = nx, rsi = ny, rdx = nz, rcx = u, r8 = v
   Uses r9, r10, r11, r12 as scratch.
------------------------------------------------------------ */
apply_internal:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp

    mov     %rdi, %r9               /* nx */
    mov     %rsi, %r10              /* ny */
    mov     %rdx, %r11              /* nz */
    mov     %rcx, %r12              /* u */
    mov     %r8, %r13               /* v */

    /* strides */
    mov     %r10, %rax              /* ny */
    imul    %r11, %rax              /* ny*nz */
    mov     %rax, %r14              /* stride_i = ny*nz */
    mov     %r11, %r15              /* stride_j = nz */

    xor     %r8, %r8                /* i = 0 */
.Li_loop:
    cmp     %r8, %r9
    jge     .Li_end
    xor     %rbx, %rbx              /* j = 0 */
.Lj_loop:
    cmp     %rbx, %r10
    jge     .Lj_end
    xor     %rcx, %rcx              /* k = 0 */
.Lk_loop:
    cmp     %rcx, %r11
    jge     .Lk_end

    /* index c = (i*ny + j)*nz + k */
    mov     %r8, %rax
    imul    %r10, %rax
    add     %rbx, %rax
    imul    %r11, %rax
    add     %rcx, %rax
    mov     %rax, %rdx              /* rdx = c */

    /* s = 6.0 * u[c] */
    movsd   (%r12,%rdx,8), %xmm0
    mulsd   .Lsix(%rip), %xmm0

    /* subtract neighbors */
    /* i > 0: u[c - ny*nz] */
    test    %r8, %r8
    jle     .Lskip_i_minus
    mov     %rdx, %rax
    sub     %r14, %rax              /* c - ny*nz */
    movsd   (%r12,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.Lskip_i_minus:

    /* i < nx-1: u[c + ny*nz] */
    mov     %r9, %rax
    dec     %rax                     /* nx-1 */
    cmp     %r8, %rax
    jle     .Lskip_i_plus
    mov     %rdx, %rax
    add     %r14, %rax              /* c + ny*nz */
    movsd   (%r12,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.Lskip_i_plus:

    /* j > 0: u[c - nz] */
    test    %rbx, %rbx
    jle     .Lskip_j_minus
    mov     %rdx, %rax
    sub     %r15, %rax              /* c - nz */
    movsd   (%r12,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.Lskip_j_minus:

    /* j < ny-1: u[c + nz] */
    mov     %r10, %rax
    dec     %rax                     /* ny-1 */
    cmp     %rbx, %rax
    jle     .Lskip_j_plus
    mov     %rdx, %rax
    add     %r15, %rax              /* c + nz */
    movsd   (%r12,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.Lskip_j_plus:

    /* k > 0: u[c - 1] */
    test    %rcx, %rcx
    jle     .Lskip_k_minus
    mov     %rdx, %rax
    dec     %rax
    movsd   (%r12,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.Lskip_k_minus:

    /* k < nz-1: u[c + 1] */
    mov     %r11, %rax
    dec     %rax                     /* nz-1 */
    cmp     %rcx, %rax
    jle     .Lskip_k_plus
    mov     %rdx, %rax
    inc     %rax
    movsd   (%r12,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.Lskip_k_plus:

    /* v[c] = s */
    movsd   %xmm0, (%r13,%rdx,8)

    inc     %rcx
    jmp     .Lk_loop
.Lk_end:
    inc     %rbx
    jmp     .Lj_loop
.Lj_end:
    inc     %r8
    jmp     .Li_loop
.Li_end:

    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

/* ------------------------------------------------------------
   dot_internal:
   rdi = n, rsi = a, rdx = b  → returns xmm0 = sum
------------------------------------------------------------ */
dot_internal:
    xorpd   %xmm0, %xmm0
    xor     %eax, %eax
.Ldot_loop:
    cmp     %rax, %rdi
    jge     .Ldot_done
    movsd   (%rsi,%rax,8), %xmm1
    mulsd   (%rdx,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
    inc     %rax
    jmp     .Ldot_loop
.Ldot_done:
    ret

    .section .rodata
.Lsix:  .double 6.0
