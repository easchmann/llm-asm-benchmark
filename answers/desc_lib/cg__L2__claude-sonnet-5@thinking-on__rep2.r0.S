/* x86-64 SysV AT&T-syntax implementation of:
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * work must hold 3*n doubles (n = nx*ny*nz): used as r, p, Ap.
 */

    .section .rodata
    .align 8
.Lsix:
    .double 6.0

    .section .text
    .globl cg
    .type cg,@function

/* -------------------------------------------------------------
 * mat_vec: w = A*v  (7-point Laplacian, zero Dirichlet boundary)
 * in:  %rdi = v (const), %rsi = w (out)
 *      %r12 = nx, %r13 = ny, %r14 = nz  (read-only)
 * clobbers: rax,rcx,rdx,r8,r9,r10,r11,r15(saved/restored), xmm0,xmm1
 * preserves: rbx, r12, r13, r14, rbp, rsp, r15(restored)
 * ------------------------------------------------------------- */
mat_vec:
    push %r15

    mov  %r13, %r11
    imul %r14, %r11          /* r11 = stride_i = ny*nz */

    xor  %r8, %r8             /* i = 0 */
    xor  %rax, %rax            /* idx_i = 0 */
.Lmv_i:
    cmp  %r12, %r8
    jge  .Lmv_i_done
    xor  %r9, %r9               /* j = 0 */
    mov  %rax, %rcx               /* idx_j = idx_i */
.Lmv_j:
    cmp  %r13, %r9
    jge  .Lmv_j_done
    xor  %r10, %r10               /* k = 0 */
    mov  %rcx, %rdx                 /* idx = idx_j */
.Lmv_k:
    cmp  %r14, %r10
    jge  .Lmv_k_done

    movsd (%rdi,%rdx,8), %xmm0
    mulsd .Lsix(%rip), %xmm0

    /* i-1 */
    test %r8, %r8
    jz   .Lmv_skip_im
    mov  %rdx, %r15
    sub  %r11, %r15
    movsd (%rdi,%r15,8), %xmm1
    subsd %xmm1, %xmm0
.Lmv_skip_im:
    /* i+1 */
    lea  1(%r8), %r15
    cmp  %r12, %r15
    jge  .Lmv_skip_ip
    lea  (%rdx,%r11,1), %r15
    movsd (%rdi,%r15,8), %xmm1
    subsd %xmm1, %xmm0
.Lmv_skip_ip:
    /* j-1 */
    test %r9, %r9
    jz   .Lmv_skip_jm
    mov  %rdx, %r15
    sub  %r14, %r15
    movsd (%rdi,%r15,8), %xmm1
    subsd %xmm1, %xmm0
.Lmv_skip_jm:
    /* j+1 */
    lea  1(%r9), %r15
    cmp  %r13, %r15
    jge  .Lmv_skip_jp
    lea  (%rdx,%r14,1), %r15
    movsd (%rdi,%r15,8), %xmm1
    subsd %xmm1, %xmm0
.Lmv_skip_jp:
    /* k-1 */
    test %r10, %r10
    jz   .Lmv_skip_km
    lea  -1(%rdx), %r15
    movsd (%rdi,%r15,8), %xmm1
    subsd %xmm1, %xmm0
.Lmv_skip_km:
    /* k+1 */
    lea  1(%r10), %r15
    cmp  %r14, %r15
    jge  .Lmv_skip_kp
    lea  1(%rdx), %r15
    movsd (%rdi,%r15,8), %xmm1
    subsd %xmm1, %xmm0
.Lmv_skip_kp:

    movsd %xmm0, (%rsi,%rdx,8)

    inc  %r10
    inc  %rdx
    jmp  .Lmv_k
.Lmv_k_done:
    inc  %r9
    add  %r14, %rcx
    jmp  .Lmv_j
.Lmv_j_done:
    inc  %r8
    add  %r11, %rax
    jmp  .Lmv_i
.Lmv_i_done:
    pop  %r15
    ret

/* -------------------------------------------------------------
 * dot_prod: returns dot(u,w,n) in xmm0
 * in: %rdi = u, %rsi = w, %rdx = n
 * clobbers: rcx, xmm0, xmm1, xmm2
 * preserves: everything else
 * ------------------------------------------------------------- */
dot_prod:
    xorpd %xmm0, %xmm0
    xor   %rcx, %rcx
.Ldot_loop:
    cmp   %rdx, %rcx
    jge   .Ldot_done
    movsd (%rdi,%rcx,8), %xmm1
    movsd (%rsi,%rcx,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc   %rcx
    jmp   .Ldot_loop
.Ldot_done:
    ret

/* -------------------------------------------------------------
 * cg
 * ------------------------------------------------------------- */
cg:
    push %rbp
    mov  %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $48, %rsp

    /* args: rdi=nx rsi=ny rdx=nz rcx=iters r8=b r9=x  [16(%rbp)]=work */
    mov  %rdi, %r12          /* nx */
    mov  %rsi, %r13           /* ny */
    mov  %rdx, %r14            /* nz */
    mov  %rcx, %r15             /* iters counter */
    mov  %r8, -48(%rbp)          /* b_ptr */
    mov  %r9, -56(%rbp)           /* x_ptr */

    mov  %r12, %rbx
    imul %r13, %rbx
    imul %r14, %rbx            /* rbx = n = nx*ny*nz */

    mov  16(%rbp), %rax         /* work */
    mov  %rax, -64(%rbp)          /* r_ptr  = work           */
    lea  (%rax,%rbx,8), %rcx       /* p_ptr  = work + n       */
    mov  %rcx, -72(%rbp)
    lea  (%rcx,%rbx,8), %rdx          /* ap_ptr = work + 2n      */
    mov  %rdx, -80(%rbp)

    /* Ax0 -> ap_ptr (temp) */
    mov  -56(%rbp), %rdi
    mov  -80(%rbp), %rsi
    call mat_vec

    /* r = b - Ax0 ; p = r */
    mov  -48(%rbp), %r8
    mov  -80(%rbp), %r9
    mov  -64(%rbp), %r10
    mov  -72(%rbp), %r11
    xor  %rax, %rax
.Linit_loop:
    cmp  %rbx, %rax
    jge  .Linit_done
    movsd (%r8,%rax,8), %xmm0
    movsd (%r9,%rax,8), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, (%r10,%rax,8)
    movsd %xmm0, (%r11,%rax,8)
    inc  %rax
    jmp  .Linit_loop
.Linit_done:

    mov  -64(%rbp), %rdi
    mov  -64(%rbp), %rsi
    mov  %rbx, %rdx
    call dot_prod
    movsd %xmm0, %xmm3        /* xmm3 = rr (persistent) */

    test %r15, %r15
    jz   .Lloop_end
.Lloop_start:
    /* Ap = A*p */
    mov  -72(%rbp), %rdi
    mov  -80(%rbp), %rsi
    call mat_vec

    /* pAp = dot(p,Ap) */
    mov  -72(%rbp), %rdi
    mov  -80(%rbp), %rsi
    mov  %rbx, %rdx
    call dot_prod
    movsd %xmm3, %xmm4
    divsd %xmm0, %xmm4         /* xmm4 = alpha = rr/pAp */

    /* x += alpha*p ; r -= alpha*Ap */
    mov  -56(%rbp), %r8
    mov  -72(%rbp), %r9
    mov  -64(%rbp), %r10
    mov  -80(%rbp), %r11
    xor  %rax, %rax
.Lupdate_loop:
    cmp  %rbx, %rax
    jge  .Lupdate_done
    movsd (%r9,%rax,8), %xmm1
    mulsd %xmm4, %xmm1
    movsd (%r8,%rax,8), %xmm5
    addsd %xmm1, %xmm5
    movsd %xmm5, (%r8,%rax,8)

    movsd (%r11,%rax,8), %xmm1
    mulsd %xmm4, %xmm1
    movsd (%r10,%rax,8), %xmm5
    subsd %xmm1, %xmm5
    movsd %xmm5, (%r10,%rax,8)

    inc  %rax
    jmp  .Lupdate_loop
.Lupdate_done:

    /* rr_new = dot(r,r) ; beta = rr_new/rr ; rr = rr_new */
    mov  -64(%rbp), %rdi
    mov  -64(%rbp), %rsi
    mov  %rbx, %rdx
    call dot_prod
    movsd %xmm0, %xmm6
    divsd %xmm3, %xmm0          /* xmm0 = beta */
    movsd %xmm6, %xmm3           /* xmm3 = rr_new */

    /* p = r + beta*p */
    mov  -64(%rbp), %r8
    mov  -72(%rbp), %r9
    xor  %rax, %rax
.Lp_update_loop:
    cmp  %rbx, %rax
    jge  .Lp_update_done
    movsd (%r9,%rax,8), %xmm1
    mulsd %xmm0, %xmm1
    movsd (%r8,%rax,8), %xmm5
    addsd %xmm1, %xmm5
    movsd %xmm5, (%r9,%rax,8)
    inc  %rax
    jmp  .Lp_update_loop
.Lp_update_done:

    dec  %r15
    jnz  .Lloop_start
.Lloop_end:

    movsd %xmm3, %xmm0           /* return value */

    add  $48, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret

    .size cg, .-cg
