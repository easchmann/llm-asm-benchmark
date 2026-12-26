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

/* Stack scratch layout (relative to our local rsp after prologue):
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
 * 80: ny*nz  (stride for i)
 * 88: nz     (stride for j)
 */
cg:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    /* at this point, 6 pushes = 48 bytes; incoming stack arg "work" was at
       [entry_rsp+8]; entry_rsp = rsp_now + 48; so work is at [rsp_now+56] */
    mov     56(%rsp), %rax       /* work */
    sub     $96, %rsp            /* scratch area, keep alignment reasonable */
    /* after sub, work moved: it was at old_rsp+56 = (new_rsp+96)+56 = new_rsp+152 */

    mov     %rax, %rbx           /* rbx = work base (still valid, loaded above) */

    mov     %rdi, %r10           /* nx */
    mov     %rsi, %r11           /* ny */
    mov     %rdx, %r12           /* nz */
    mov     %rcx, %r13           /* iters */
    mov     %r8,  %r14           /* b */
    mov     %r9,  %r15           /* x */

    mov     %r10, %rax
    imul    %r11, %rax
    imul    %r12, %rax
    mov     %rax, %rcx           /* n */

    mov     %rbx, 0(%rsp)                  /* r ptr = work */
    lea     (%rbx,%rcx,8), %rdx
    mov     %rdx, 8(%rsp)                  /* p ptr = work + n */
    lea     (%rdx,%rcx,8), %rdx
    mov     %rdx, 16(%rsp)                 /* Ap ptr = work + 2n */
    mov     %rcx, 24(%rsp)                 /* n */
    mov     %r10, 32(%rsp)                 /* nx */
    mov     %r11, 40(%rsp)                 /* ny */
    mov     %r12, 48(%rsp)                 /* nz */
    mov     %r13, 56(%rsp)                 /* iters */
    mov     %r15, 64(%rsp)                 /* x */
    mov     %r14, 72(%rsp)                 /* b */
    mov     %r11, %rax
    imul    %r12, %rax
    mov     %rax, 80(%rsp)                 /* ny*nz */
    mov     %r12, 88(%rsp)                 /* nz */

    /* ---- r = b - A*x : apply A to x, store into r, then r = b - r ---- */
    mov     64(%rsp), %rsi       /* src = x */
    mov     0(%rsp), %rdi        /* dst = r */
    call    .Lapply_A

    /* r = b - r  (elementwise) */
    mov     0(%rsp), %rdi        /* r */
    mov     72(%rsp), %rsi       /* b */
    mov     24(%rsp), %rcx       /* n */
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
    mov     0(%rsp), %rsi
    mov     8(%rsp), %rdi
    mov     24(%rsp), %rcx
    xor     %rax, %rax
.Lcopy_rp:
    cmp     %rcx, %rax
    jge     .Lcopy_rp_done
    movsd   (%rsi,%rax,8), %xmm0
    movsd   %xmm0, (%rdi,%rax,8)
    inc     %rax
    jmp     .Lcopy_rp
.Lcopy_rp_done:

    /* rr = r.r  -> store as double in xmm-preserving stack slot; use 96(%rsp) area?
       We already used 0..95. Extend scratch: we'll store rr in xmm7 across loop
       iterations is unsafe across calls; store in memory at 96(%rsp). Need more
       stack space: add extra 16 bytes. */
    sub     $16, %rsp
    /* shift our known offsets: everything we stored is now at (orig_offset+16) */
    /* To avoid confusion, recompute addresses via a base pointer we saved: */
    /* Simplest: keep a dedicated register for the "info block" base. */
    lea     16(%rsp), %rbp        /* rbp = base of our info block now */

    /* recompute pointers from rbp-relative offsets (shifted by 16 from before) */
    /* r ptr    at rbp+0
       p ptr    at rbp+8
       Ap ptr   at rbp+16
       n        at rbp+24
       nx       at rbp+32
       ny       at rbp+40
       nz       at rbp+48
       iters    at rbp+56
       x        at rbp+64
       b        at rbp+72
       ny*nz    at rbp+80
       nz       at rbp+88
       rr       at rbp-16 (in the newly added 16 bytes, i.e. %rsp+0)
    */
    mov     (%rbp), %rsi
    mov     24(%rbp), %rcx
    movsd   (%rsi), %xmm0
    xor     %xmm0, %xmm0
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
    movsd   %xmm0, 0(%rsp)        /* rr stored at %rsp (== rbp-16) */

    mov     56(%rbp), %r13        /* iters counter */
    xor     %r12, %r12            /* iteration index */

.Literloop:
    cmp     %r13, %r12
    jge     .Litdone

    /* Ap = A * p */
    mov     8(%rbp), %rsi         /* p */
    mov     16(%rbp), %rdi        /* Ap */
    push    %rbp
    call    .Lapply_A
    pop     %rbp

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
    movsd   0(%rsp), %xmm1        /* rr */
    divsd   %xmm0, %xmm1          /* xmm1 = alpha = rr / pAp */
    movsd   %xmm1, 8(%rsp)        /* stash alpha at %rsp+8 */

    /* x += alpha * p ; r -= alpha * Ap */
    mov     64(%rbp), %rdi        /* x */
    mov     8(%rbp), %rsi         /* p */
    mov     (%rbp), %rdx          /* r */
    mov     16(%rbp), %rcx        /* Ap */
    mov     24(%rbp), %r8         /* n */
    movsd   8(%rsp), %xmm3        /* alpha */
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
    mov     (%rbp), %rsi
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
    movsd   0(%rsp), %xmm1        /* rr old */
    movsd   %xmm0, %xmm2
    divsd   %xmm1, %xmm2          /* beta = rr_new / rr_old */
    movsd   %xmm2, 8(%rsp)        /* stash beta */
    movsd   %xmm0, 0(%rsp)        /* rr = rr_new */

    /* p = r + beta * p */
    mov     (%rbp), %rsi          /* r */
    mov     8(%rbp), %rdi         /* p */
    mov     24(%rbp), %rcx        /* n */
    movsd   8(%rsp), %xmm3        /* beta */
    xor     %rax, %rax
.Lpupdate_loop:
    cmp     %rcx, %rax
    jge     .Lpupdate_done
    movsd   (%rdi,%rax,8), %xmm0  /* p[i] */
    mulsd   %xmm3, %xmm0
    movsd   (%rsi,%rax,8), %xmm1  /* r[i] */
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdi,%rax,8)
    inc     %rax
    jmp     .Lpupdate_loop
.Lpupdate_done:

    inc     %r12
    jmp     .Literloop

.Litdone:
    movsd   0(%rsp), %xmm0         /* return rr */

    add     $16, %rsp
    add     $96, %rsp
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
 * Reads nx,ny,nz,strides from [%rbp+32],[%rbp+40],[%rbp+48],[%rbp+80],[%rbp+88]
 * Clobbers: rax,rcx,rdx,r8,r9,r10,r11,xmm0-xmm3
 * Preserves: rbp, rsi(src)/rdi(dst) kept stable via local copies, rbx not used
 * --------------------------------------------------------------- */
.Lapply_A:
    mov     32(%rbp), %r8         /* nx */
    mov     40(%rbp), %r9         /* ny */
    mov     48(%rbp), %r10        /* nz */
    mov     80(%rbp), %r11        /* ny*nz (i-stride) */
    /* nz itself (j-stride) read as needed from 88(%rbp) */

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
    ret

    .section .rodata
    .align 8
.Lconst_six:
    .double 6.0
