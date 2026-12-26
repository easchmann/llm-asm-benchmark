/* cg.S
 *
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * SysV AMD64: rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, [stack]=work
 *
 * work: 3*n doubles -> r = work, p = work+n, Ap = work+2n   (n = nx*ny*nz)
 */

    .text
    .globl cg
    .type cg, @function

/* Info block layout, pointed to by %rbp (fixed for the whole function body):
 *  0: r ptr
 *  8: p ptr
 * 16: Ap ptr
 * 24: n
 * 32: nx
 * 40: ny
 * 48: nz
 * 56: iters
 * 64: x ptr
 * 72: b ptr
 * 80: ny*nz  (i-stride)
 * 88: nz     (j-stride)
 * 96: rr     (scratch double, current r.r)
 * 104: alpha/beta scratch double
 * 112: iteration index (loop counter), used instead of a register
 *      so it survives calls to .Lapply_A
 */
cg:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    /* 6 pushes = 48 bytes. Incoming "work" arg was at [entry_rsp+8].
       entry_rsp = rsp_now + 48, so work is currently at [rsp_now+56]. */
    mov     56(%rsp), %rax       /* work */

    sub     $128, %rsp           /* info block */
    mov     %rsp, %rbp           /* rbp = base of info block (fixed) */

    mov     %rdi, %r10           /* nx */
    mov     %rsi, %r11           /* ny */
    mov     %rdx, %r12           /* nz */
    mov     %rcx, %r13           /* iters */
    mov     %r8,  %r14           /* b */
    mov     %r9,  %r15           /* x */
    mov     %rax, %rbx           /* work base */

    mov     %r10, %rax
    imul    %r11, %rax
    imul    %r12, %rax
    mov     %rax, %rcx           /* n */

    mov     %rbx, 0(%rbp)                  /* r ptr = work */
    lea     (%rbx,%rcx,8), %rdx
    mov     %rdx, 8(%rbp)                  /* p ptr = work + n */
    lea     (%rdx,%rcx,8), %rdx
    mov     %rdx, 16(%rbp)                 /* Ap ptr = work + 2n */
    mov     %rcx, 24(%rbp)                 /* n */
    mov     %r10, 32(%rbp)                 /* nx */
    mov     %r11, 40(%rbp)                 /* ny */
    mov     %r12, 48(%rbp)                 /* nz */
    mov     %r13, 56(%rbp)                 /* iters */
    mov     %r15, 64(%rbp)                 /* x */
    mov     %r14, 72(%rbp)                 /* b */
    mov     %r11, %rax
    imul    %r12, %rax
    mov     %rax, 80(%rbp)                 /* ny*nz */
    mov     %r12, 88(%rbp)                 /* nz */

    /* ---- r = A*x (into r), then r = b - r ---- */
    mov     64(%rbp), %rsi       /* src = x */
    mov     0(%rbp), %rdi        /* dst = r */
    call    .Lapply_A

    mov     0(%rbp), %rdi        /* r */
    mov     72(%rbp), %rsi       /* b */
    mov     24(%rbp), %rcx       /* n */
    xor     %rax, %rax
.Lbmr_loop:
    cmp     %rcx, %rax
    jge     .Lbmr_done
    movsd   (%rsi,%rax,8), %xmm0
    movsd   (%rdi,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdi,%rax,8)
    inc     %rax
    jmp     .Lbmr_loop
.Lbmr_done:

    /* p = r (copy) */
    mov     0(%rbp), %rsi
    mov     8(%rbp), %rdi
    mov     24(%rbp), %rcx
    xor     %rax, %rax
.Lcopy_rp:
    cmp     %rcx, %rax
    jge     .Lcopy_rp_done
    movsd   (%rsi,%rax,8), %xmm0
    movsd   %xmm0, (%rdi,%rax,8)
    inc     %rax
    jmp     .Lcopy_rp
.Lcopy_rp_done:

    /* rr = r.r */
    mov     0(%rbp), %rsi
    mov     24(%rbp), %rcx
    xorpd   %xmm0, %xmm0
    xor     %rax, %rax
.Lrr0_loop:
    cmp     %rcx, %rax
    jge     .Lrr0_done
    movsd   (%rsi,%rax,8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    inc     %rax
    jmp     .Lrr0_loop
.Lrr0_done:
    movsd   %xmm0, 96(%rbp)       /* rr */

    movq    $0, 112(%rbp)         /* iteration index, in memory (not a reg) */

.Literloop:
    mov     112(%rbp), %rax
    cmp     56(%rbp), %rax
    jge     .Litdone

    /* Ap = A * p */
    mov     8(%rbp), %rsi         /* p */
    mov     16(%rbp), %rdi        /* Ap */
    call    .Lapply_A

    /* pAp = p . Ap */
    mov     8(%rbp), %rsi
    mov     16(%rbp), %rdi
    mov     24(%rbp), %rcx
    xorpd   %xmm0, %xmm0
    xor     %rax, %rax
.Lpap_loop:
    cmp     %rcx, %rax
    jge     .Lpap_done
    movsd   (%rsi,%rax,8), %xmm1
    movsd   (%rdi,%rax,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    inc     %rax
    jmp     .Lpap_loop
.Lpap_done:
    /* xmm0 = pAp */
    movsd   96(%rbp), %xmm1        /* rr */
    divsd   %xmm0, %xmm1           /* xmm1 = alpha = rr / pAp */
    movsd   %xmm1, 104(%rbp)       /* stash alpha */

    /* x += alpha * p ; r -= alpha * Ap */
    mov     64(%rbp), %rdi        /* x */
    mov     8(%rbp), %rsi         /* p */
    mov     0(%rbp), %rdx         /* r */
    mov     16(%rbp), %rcx        /* Ap */
    mov     24(%rbp), %r8         /* n */
    movsd   104(%rbp), %xmm3      /* alpha */
    xor     %rax, %rax
.Lupdate_loop:
    cmp     %r8, %rax
    jge     .Lupdate_done
    movsd   (%rsi,%rax,8), %xmm0  /* p[i] */
    mulsd   %xmm3, %xmm0
    movsd   (%rdi,%rax,8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%rdi,%rax,8)  /* x[i] += alpha*p[i] */

    movsd   (%rcx,%rax,8), %xmm0  /* Ap[i] */
    mulsd   %xmm3, %xmm0
    movsd   (%rdx,%rax,8), %xmm1
    subsd   %xmm0, %xmm1
    movsd   %xmm1, (%rdx,%rax,8)  /* r[i] -= alpha*Ap[i] */
    inc     %rax
    jmp     .Lupdate_loop
.Lupdate_done:

    /* rr_new = r.r */
    mov     0(%rbp), %rsi
    mov     24(%rbp), %rcx
    xorpd   %xmm0, %xmm0
    xor     %rax, %rax
.Lrrnew_loop:
    cmp     %rcx, %rax
    jge     .Lrrnew_done
    movsd   (%rsi,%rax,8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    inc     %rax
    jmp     .Lrrnew_loop
.Lrrnew_done:
    /* xmm0 = rr_new */
    movsd   96(%rbp), %xmm1        /* rr old */
    movsd   %xmm0, %xmm2
    divsd   %xmm1, %xmm2           /* beta = rr_new / rr_old */
    movsd   %xmm2, 104(%rbp)       /* stash beta */
    movsd   %xmm0, 96(%rbp)        /* rr = rr_new */

    /* p = r + beta * p */
    mov     0(%rbp), %rsi          /* r */
    mov     8(%rbp), %rdi          /* p */
    mov     24(%rbp), %rcx         /* n */
    movsd   104(%rbp), %xmm3       /* beta */
    xor     %rax, %rax
.Lpupdate_loop:
    cmp     %rcx, %rax
    jge     .Lpupdate_done
    movsd   (%rdi,%rax,8), %xmm0   /* p[i] */
    mulsd   %xmm3, %xmm0
    movsd   (%rsi,%rax,8), %xmm1   /* r[i] */
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdi,%rax,8)
    inc     %rax
    jmp     .Lpupdate_loop
.Lpupdate_done:

    mov     112(%rbp), %rax
    inc     %rax
    mov     %rax, 112(%rbp)
    jmp     .Literloop

.Litdone:
    movsd   96(%rbp), %xmm0         /* return rr */

    add     $128, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

/* ---------------------------------------------------------------
 * .Lapply_A: dst[idx] = 6*src[idx] - sum of up to 6 neighbors
 * Input: %rsi = src ptr, %rdi = dst ptr
 * Reads nx,ny,nz,strides from info block pointed to by %rbp (unchanged
 * across this call).
 * This routine must NOT clobber %rbp, %rbx (not used here), and must
 * preserve any registers the caller expects to survive - since the
 * caller now keeps all persistent state in memory (info block) rather
 * than in r12/r13/r14/r15, we are free to clobber those here. We still
 * save/restore them per the SysV ABI (callee-saved) since this is an
 * internal label, not a separate function, but to be safe and simple,
 * explicitly preserve r12-r15 anyway using the stack.
 * --------------------------------------------------------------- */
.Lapply_A:
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     32(%rbp), %r8         /* nx */
    mov     40(%rbp), %r9         /* ny */
    mov     48(%rbp), %r10        /* nz */
    mov     80(%rbp), %r11        /* ny*nz (i-stride) */

    xor     %rax, %rax            /* i */
.LA_i:
    cmp     %r8, %rax
    jge     .LA_i_end
    xor     %rcx, %rcx            /* j */
.LA_j:
    cmp     %r9, %rcx
    jge     .LA_j_end
    xor     %rdx, %rdx            /* k */
    /* base = i*(ny*nz) + j*nz */
    mov     %rax, %r14
    imul    %r11, %r14
    mov     %rcx, %r15
    imul    %r10, %r15
    add     %r15, %r14            /* r14 = base index for (i,j,0) */
.LA_k:
    cmp     %r10, %rdx
    jge     .LA_k_end
    lea     (%r14,%rdx), %r15     /* idx */

    movsd   (%rsi,%r15,8), %xmm0
    movsd   .Lconst_six(%rip), %xmm1
    mulsd   %xmm1, %xmm0          /* 6*center */

    /* neighbor i-1 : idx - ny*nz, valid if i>0 */
    test    %rax, %rax
    jz      .LA_skip_im1
    mov     %r15, %r12
    sub     %r11, %r12
    movsd   (%rsi,%r12,8), %xmm2
    subsd   %xmm2, %xmm0
.LA_skip_im1:

    /* neighbor i+1 : idx + ny*nz, valid if i < nx-1 */
    lea     1(%rax), %r13
    cmp     %r8, %r13
    jge     .LA_skip_ip1
    mov     %r15, %r12
    add     %r11, %r12
    movsd   (%rsi,%r12,8), %xmm2
    subsd   %xmm2, %xmm0
.LA_skip_ip1:

    /* neighbor j-1 : idx - nz, valid if j>0 */
    test    %rcx, %rcx
    jz      .LA_skip_jm1
    mov     %r15, %r12
    sub     %r10, %r12
    movsd   (%rsi,%r12,8), %xmm2
    subsd   %xmm2, %xmm0
.LA_skip_jm1:

    /* neighbor j+1 : idx + nz, valid if j < ny-1 */
    lea     1(%rcx), %r13
    cmp     %r9, %r13
    jge     .LA_skip_jp1
    mov     %r15, %r12
    add     %r10, %r12
    movsd   (%rsi,%r12,8), %xmm2
    subsd   %xmm2, %xmm0
.LA_skip_jp1:

    /* neighbor k-1 : idx - 1, valid if k>0 */
    test    %rdx, %rdx
    jz      .LA_skip_km1
    lea     -1(%r15), %r12
    movsd   (%rsi,%r12,8), %xmm2
    subsd   %xmm2, %xmm0
.LA_skip_km1:

    /* neighbor k+1 : idx + 1, valid if k < nz-1 */
    lea     1(%rdx), %r13
    cmp     %r10, %r13
    jge     .LA_skip_kp1
    lea     1(%r15), %r12
    movsd   (%rsi,%r12,8), %xmm2
    subsd   %xmm2, %xmm0
.LA_skip_kp1:

    movsd   %xmm0, (%rdi,%r15,8)

    inc     %rdx
    jmp     .LA_k
.LA_k_end:
    inc     %rcx
    jmp     .LA_j
.LA_j_end:
    inc     %rax
    jmp     .LA_i
.LA_i_end:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    ret

    .section .rodata
    .align 8
.Lconst_six:
    .double 6.0
