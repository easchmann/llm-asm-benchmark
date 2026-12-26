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
    mov     rax, [rbp+16]          /* work */
    mov     r13, rax               /* p = work */
    lea     r14, [rax + r10*8]     /* r = work + n */
    lea     r15, [rax + r10*8*2]   /* q = work + 2*n */

    /* q = apply(x) */
    mov     rdi, rdi               /* nx */
    mov     rsi, rsi               /* ny */
    mov     rdx, rdx               /* nz */
    mov     rcx, r9                /* u = x */
    mov     r8,  r15               /* v = q */
    call    apply_internal

    /* r[i] = b[i] - q[i]; p[i] = r[i] */
    xor     eax, eax
.Linit_loop:
    cmp     rax, r10
    jge     .Linit_done
    movsd   xmm0, [r8  + rax*8]    /* b[i] */
    movsd   xmm1, [r15 + rax*8]    /* q[i] */
    subsd   xmm0, xmm1
    movsd   [r14 + rax*8], xmm0    /* r[i] */
    movsd   [r13 + rax*8], xmm0    /* p[i] */
    inc     rax
    jmp     .Linit_loop
.Linit_done:

    /* rr = dot(n, r, r) */
    mov     rdi, r10
    mov     rsi, r14
    mov     rdx, r14
    call    dot_internal
    movsd   [rbp-8], xmm0          /* store rr */

    /* main iteration loop */
    test    rcx, rcx
    jle     .Ldone

.Liter_loop:
    /* apply(nx, ny, nz, p, q) */
    mov     rdi, rdi               /* nx */
    mov     rsi, rsi               /* ny */
    mov     rdx, rdx               /* nz */
    mov     rcx, r13               /* u = p */
    mov     r8,  r15               /* v = q */
    call    apply_internal

    /* alpha = rr / dot(n, p, q) */
    mov     rdi, r10
    mov     rsi, r13
    mov     rdx, r15
    call    dot_internal
    movsd   xmm1, [rbp-8]          /* rr */
    divsd   xmm1, xmm0             /* alpha = rr / dot */
    movsd   [rbp-16], xmm1         /* store alpha */

    /* x[i] += alpha*p[i]; r[i] -= alpha*q[i] */
    movsd   xmm3, [rbp-16]         /* alpha */
    xor     eax, eax
.Lcg_update:
    cmp     rax, r10
    jge     .Lupdate_done
    movsd   xmm0, [r9  + rax*8]    /* x[i] */
    movsd   xmm2, [r13 + rax*8]    /* p[i] */
    mulsd   xmm2, xmm3             /* alpha*p[i] */
    addsd   xmm0, xmm2
    movsd   [r9  + rax*8], xmm0    /* x[i] update */

    movsd   xmm0, [r14 + rax*8]    /* r[i] */
    movsd   xmm2, [r15 + rax*8]    /* q[i] */
    mulsd   xmm2, xmm3             /* alpha*q[i] */
    subsd   xmm0, xmm2
    movsd   [r14 + rax*8], xmm0    /* r[i] update */
    inc     rax
    jmp     .Lcg_update
.Lupdate_done:

    /* rr_new = dot(n, r, r); beta = rr_new / rr; rr = rr_new */
    mov     rdi, r10
    mov     rsi, r14
    mov     rdx, r14
    call    dot_internal
    movsd   [rbp-24], xmm0         /* rr_new */
    movsd   xmm1, [rbp-8]          /* old rr */
    divsd   xmm0, xmm1             /* beta = rr_new / rr */
    movsd   [rbp-8], xmm0          /* rr = rr_new (store beta in xmm0 for now) */
    movsd   [rbp-16], xmm0         /* store beta as well (reuse alpha cell) */

    /* p[i] = r[i] + beta*p[i] */
    movsd   xmm3, [rbp-16]         /* beta */
    xor     eax, eax
.Lp_update:
    cmp     rax, r10
    jge     .Lp_done
    movsd   xmm0, [r14 + rax*8]    /* r[i] */
    movsd   xmm1, [r13 + rax*8]    /* p[i] */
    mulsd   xmm1, xmm3             /* beta*p[i] */
    addsd   xmm0, xmm1
    movsd   [r13 + rax*8], xmm0    /* p[i] = r[i] + beta*p[i] */
    inc     rax
    jmp     .Lp_update
.Lp_done:

    dec     rcx
    jnz     .Liter_loop

.Ldone:
    /* return rr */
    movsd   xmm0, [rbp-8]
    add     rsp, 24
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    pop     rbp
    ret

.size   cg, .-cg

/* ------------------------------------------------------------
   apply_internal:
   rdi = nx, rsi = ny, rdx = nz, rcx = u, r8 = v
   Uses r9, r10, r11, r12 as scratch.
------------------------------------------------------------ */
apply_internal:
    push    rbp
    mov     rbp, rsp
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15
    sub     rsp, 8

    mov     r9,  rdi               /* nx */
    mov     r10, rsi               /* ny */
    mov     r11, rdx               /* nz */
    mov     r12, rcx               /* u */
    mov     r13, r8                /* v */

    /* strides */
    mov     rax, r10               /* ny */
    imul    rax, r11               /* ny*nz */
    mov     r14, rax               /* stride_i = ny*nz */
    mov     r15, r11               /* stride_j = nz */

    xor     r8, r8                 /* i = 0 */
.Li_loop:
    cmp     r8, r9
    jge     .Li_end
    xor     rbx, rbx               /* j = 0 */
.Lj_loop:
    cmp     rbx, r10
    jge     .Lj_end
    xor     rcx, rcx               /* k = 0 */
.Lk_loop:
    cmp     rcx, r11
    jge     .Lk_end

    /* index c = (i*ny + j)*nz + k */
    mov     rax, r8
    imul    rax, r10
    add     rax, rbx
    imul    rax, r11
    add     rax, rcx
    mov     rdx, rax               /* rdx = c */

    /* s = 6.0 * u[c] */
    movsd   xmm0, [r12 + rdx*8]
    mulsd   xmm0, [rip + .Lsix]

    /* subtract neighbors */
    /* i > 0: u[c - ny*nz] */
    cmp     r8, 0
    jle     .Lskip_i_minus
    mov     rax, rdx
    sub     rax, r14               /* c - ny*nz */
    movsd   xmm1, [r12 + rax*8]
    subsd   xmm0, xmm1
.Lskip_i_minus:

    /* i < nx-1: u[c + ny*nz] */
    mov     rax, r9
    dec     rax                     /* nx-1 */
    cmp     r8, rax
    jge     .Lskip_i_plus
    mov     rax, rdx
    add     rax, r14               /* c + ny*nz */
    movsd   xmm1, [r12 + rax*8]
    subsd   xmm0, xmm1
.Lskip_i_plus:

    /* j > 0: u[c - nz] */
    cmp     rbx, 0
    jle     .Lskip_j_minus
    mov     rax, rdx
    sub     rax, r15               /* c - nz */
    movsd   xmm1, [r12 + rax*8]
    subsd   xmm0, xmm1
.Lskip_j_minus:

    /* j < ny-1: u[c + nz] */
    mov     rax, r10
    dec     rax                     /* ny-1 */
    cmp     rbx, rax
    jge     .Lskip_j_plus
    mov     rax, rdx
    add     rax, r15               /* c + nz */
    movsd   xmm1, [r12 + rax*8]
    subsd   xmm0, xmm1
.Lskip_j_plus:

    /* k > 0: u[c - 1] */
    cmp     rcx, 0
    jle     .Lskip_k_minus
    mov     rax, rdx
    dec     rax
    movsd   xmm1, [r12 + rax*8]
    subsd   xmm0, xmm1
.Lskip_k_minus:

    /* k < nz-1: u[c + 1] */
    mov     rax, r11
    dec     rax                     /* nz-1 */
    cmp     rcx, rax
    jge     .Lskip_k_plus
    mov     rax, rdx
    inc     rax
    movsd   xmm1, [r12 + rax*8]
    subsd   xmm0, xmm1
.Lskip_k_plus:

    /* v[c] = s */
    movsd   [r13 + rdx*8], xmm0

    inc     rcx
    jmp     .Lk_loop
.Lk_end:
    inc     rbx
    jmp     .Lj_loop
.Lj_end:
    inc     r8
    jmp     .Li_loop
.Li_end:

    add     rsp, 8
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    pop     rbp
    ret

/* ------------------------------------------------------------
   dot_internal:
   rdi = n, rsi = a, rdx = b  → returns xmm0 = sum
------------------------------------------------------------ */
dot_internal:
    xorpd   xmm0, xmm0
    xor     eax, eax
.Ldot_loop:
    cmp     rax, rdi
    jge     .Ldot_done
    movsd   xmm1, [rsi + rax*8]
    mulsd   xmm1, [rdx + rax*8]
    addsd   xmm0, xmm1
    inc     rax
    jmp     .Ldot_loop
.Ldot_done:
    ret

    .section .rodata
.Lsix:  .double 6.0
