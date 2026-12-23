/* cg.S — conjugate gradient for the 7-point Laplacian with zero Dirichlet
 * boundary on an nx x ny x nz grid.
 *
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work);
 *
 * GNU assembler, AT&T syntax, System V AMD64.  Uses SSE2 + AVX (no AVX-512).
 * Scratch layout (work has 3*n doubles, n = nx*ny*nz):
 *   work[0 .. n-1]     : residual r
 *   work[n .. 2n-1]    : direction p
 *   work[2n .. 3n-1]   : A*p
 */

    .text
    .globl  cg
    .type   cg, @function
cg:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $136, %rsp                  /* locals used down to rbp-128 */

    /* Local slots (rbp-relative):
     *  -48 : nx      -56 : ny      -64 : nz     -72 : sij = ny*nz
     *  -80 : b       -88 : ap (work+2n)         -96 : rr
     * -104 : pAp   -112 : rr_new  -120 : alpha  -128 : beta
     */
    mov     %rdi, -48(%rbp)             /* nx */
    mov     %rsi, -56(%rbp)             /* ny */
    mov     %rdx, -64(%rbp)             /* nz */
    mov     %r8,  -80(%rbp)             /* b  */
    mov     %rcx, %rbx                  /* iters remaining */
    mov     %rsi, %rax
    imul    %rdx, %rax                  /* sij = ny*nz (i-stride, elements) */
    mov     %rax, -72(%rbp)
    imul    %rdi, %rax                  /* n = nx*ny*nz */
    mov     %rax, %r12                  /* n (kept for all helpers) */
    mov     16(%rbp), %r14              /* r = work */
    lea     (%r14,%r12,8), %r15         /* p = work + n */
    lea     (%r15,%r12,8), %rax         /* ap = work + 2n */
    mov     %rax, -88(%rbp)
    mov     %r9,  %r13                  /* x */

    /* ap = A * x0 */
    mov     %r13, %rdi                  /* src = x */
    mov     %rax, %rsi                  /* dst = ap */
    call    matvec

    /* r = b - ap ; p = r */
    mov     -80(%rbp), %r8              /* b */
    mov     -88(%rbp), %r9              /* ap */
    mov     %r14, %r10                  /* r */
    mov     %r15, %r11                  /* p */
    mov     %r12, %rax                  /* n */
    mov     %rax, %rcx
    shr     $2, %rcx                    /* q = n/4 blocks */
    jz      .LAt
.LAv:
    vmovupd (%r8),  %ymm0
    vmovupd (%r9),  %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r10)
    vmovupd %ymm0, (%r11)
    add     $32, %r8
    add     $32, %r9
    add     $32, %r10
    add     $32, %r11
    dec     %rcx
    jnz     .LAv
.LAt:
    and     $3, %rax
    jz      .LAd
.LAs:
    movsd   (%r8),  %xmm0
    subsd   (%r9),  %xmm0
    movsd   %xmm0, (%r10)
    movsd   %xmm0, (%r11)
    add     $8, %r8
    add     $8, %r9
    add     $8, %r10
    add     $8, %r11
    dec     %rax
    jnz     .LAs
.LAd:

    /* rr = r . r */
    mov     %r14, %rdi
    mov     %r14, %rsi
    call    dot
    movsd   %xmm0, -96(%rbp)

    /* if rr == 0, already converged */
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jp      .Lgo
    je      .Lfin
.Lgo:
    test    %rbx, %rbx
    jz      .Lfin

    /* ---------------- CG iteration loop ---------------- */
.Liter:
    /* ap = A * p */
    mov     %r15, %rdi                  /* src = p */
    mov     -88(%rbp), %rsi             /* dst = ap */
    call    matvec

    /* pAp = p . ap */
    mov     %r15, %rdi
    mov     -88(%rbp), %rsi
    call    dot
    movsd   %xmm0, -104(%rbp)

    /* alpha = rr / pAp */
    movsd   -96(%rbp),  %xmm0
    divsd   -104(%rbp), %xmm0
    movsd   %xmm0, -120(%rbp)

    /* x += alpha*p ; r -= alpha*ap */
    mov     %r13, %r8                   /* x */
    mov     %r15, %r9                   /* p */
    mov     %r14, %r10                  /* r */
    mov     -88(%rbp), %r11             /* ap */
    vmovddup    -120(%rbp), %xmm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm0
    vmovapd %ymm0, %ymm7                /* alpha broadcast */
    mov     %r12, %rax
    mov     %rax, %rcx
    shr     $2, %rcx
    jz      .LBt
.LBv:
    vmovupd (%r9),  %ymm0               /* p_i */
    vmulpd  %ymm7,  %ymm0, %ymm2        /* alpha * p_i */
    vmovupd (%r8),  %ymm1               /* x_i */
    vaddpd  %ymm2,  %ymm1, %ymm1
    vmovupd %ymm1,  (%r8)               /* x_i += alpha * p_i */
    vmovupd (%r11), %ymm0               /* ap_i */
    vmulpd  %ymm7,  %ymm0, %ymm0        /* alpha * ap_i */
    vmovupd (%r10), %ymm1               /* r_i (old) */
    vsubpd  %ymm0,  %ymm1, %ymm1        /* r_i - alpha*ap_i */
    vmovupd %ymm1,  (%r10)              /* r_i = r_i - alpha*ap_i */
    add     $32, %r8
    add     $32, %r9
    add     $32, %r10
    add     $32, %r11
    dec     %rcx
    jnz     .LBv
.LBt:
    and     $3, %rax
    jz      .LBd
.LBs:
    movsd   (%r11), %xmm0               /* ap_i */
    mulsd   -120(%rbp), %xmm0           /* alpha * ap_i */
    movsd   (%r10), %xmm1               /* r_i (old) */
    subsd   %xmm0, %xmm1
    movsd   %xmm1, (%r10)               /* r -= alpha*ap */
    movsd   (%r9),  %xmm0               /* p_i */
    mulsd   -120(%rbp), %xmm0           /* alpha * p_i */
    movsd   (%r8),  %xmm1               /* x_i */
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r8)                /* x += alpha*p */
    add     $8, %r8
    add     $8, %r9
    add     $8, %r10
    add     $8, %r11
    dec     %rax
    jnz     .LBs
.LBd:

    /* rr_new = r . r */
    mov     %r14, %rdi
    mov     %r14, %rsi
    call    dot
    movsd   %xmm0, -112(%rbp)

    /* if rr_new == 0, converged (stop to avoid 0/0) */
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jp      .Lnz
    je      .Lconv
.Lnz:
    /* beta = rr_new / rr */
    movsd   -112(%rbp), %xmm0
    divsd   -96(%rbp),  %xmm0
    movsd   %xmm0, -128(%rbp)

    /* p = r + beta*p */
    mov     %r15, %r8                   /* p */
    mov     %r14, %r9                   /* r */
    vmovddup    -128(%rbp), %xmm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm0
    vmovapd %ymm0, %ymm7                /* beta broadcast */
    mov     %r12, %rax
    mov     %rax, %rcx
    shr     $2, %rcx
    jz      .LCt
.LCv:
    vmovupd (%r8),  %ymm0
    vmulpd  %ymm7, %ymm0, %ymm0
    vmovupd (%r9),  %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r8)
    add     $32, %r8
    add     $32, %r9
    dec     %rcx
    jnz     .LCv
.LCt:
    and     $3, %rax
    jz      .LCd
.LCs:
    movsd   (%r8),  %xmm0
    mulsd   -128(%rbp), %xmm0
    movsd   (%r9),  %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r8)                /* p = r + beta*p */
    add     $8, %r8
    add     $8, %r9
    dec     %rax
    jnz     .LCs
.LCd:
    movsd   -112(%rbp), %xmm0
    movsd   %xmm0, -96(%rbp)            /* rr = rr_new */

    dec     %rbx
    jnz     .Liter
    jmp     .Lfin

.Lconv:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, -96(%rbp)            /* rr = 0 */

.Lfin:
    vzeroupper
    movsd   -96(%rbp), %xmm0
    lea     -40(%rbp), %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   cg, .-cg

/* ------------------------------------------------------------------ */
/* dot: xmm0 = sum a[i]*b[i], i = 0 .. n-1 (n in %r12, set by caller). */
/*      rdi = a, rsi = b.  Clobbers rax,rcx,rdx,rdi,rsi,xmm0-4/ymm1-4. */
/* ------------------------------------------------------------------ */
    .type   dot, @function
dot:
    vxorpd  %xmm0, %xmm0, %xmm0
    mov     %r12, %rcx                  /* n */
    mov     %rcx, %rdx
    shr     $2, %rcx                    /* q = n/4 */
    jz      .Ldt
    vxorpd  %ymm1, %ymm1, %ymm1
.Ldv:
    vmovupd (%rdi), %ymm3
    vmovupd (%rsi), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    add     $32, %rdi
    add     $32, %rsi
    dec     %rcx
    jnz     .Ldv
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1         /* total in low lane */
    vaddsd  %xmm1, %xmm0, %xmm0
.Ldt:
    and     $3, %edx
    jz      .Ld_done
.Lds:
    movsd   (%rdi), %xmm1
    mulsd   (%rsi), %xmm1
    addsd   %xmm1, %xmm0
    add     $8, %rdi
    add     $8, %rsi
    dec     %edx
    jnz     .Lds
.Ld_done:
    vzeroupper
    ret
    .size   dot, .-dot

/* ------------------------------------------------------------------ */
/* matvec: dst = A * src  (7-point Laplacian, zero Dirichlet BC).      */
/*         rdi = src, rsi = dst; nx/ny/nz/sij read from rbp frame.     */
/*         Index of (i,j,k) is (i*sij + j*nz + k); rcx holds that      */
/*         element index, so (%rdi,%rcx,8) addresses src[idx].         */
/*         Clobbers rax,rcx,rdx,rdi,rsi,r8-r11,xmm0; saves rbx,r12,r13.*/
/* ------------------------------------------------------------------ */
    .type   matvec, @function
matvec:
    push    %rbx
    push    %r12
    push    %r13
    mov     -48(%rbp), %r8              /* nx */
    mov     -56(%rbp), %r9              /* ny */
    mov     -64(%rbp), %r10             /* nz */
    mov     -72(%rbp), %r11             /* sij = ny*nz */
    xor     %ecx, %ecx                  /* idx = 0 */
    xor     %r12d, %r12d                /* i = 0 */
.Lmv_i:
    xor     %r13d, %r13d                /* j = 0 */
.Lmv_j:
    xor     %ebx, %ebx                  /* k = 0 */
.Lmv_k:
    movsd   (%rdi,%rcx,8), %xmm0        /* u_ijk */
    mulsd   .Lsix(%rip), %xmm0          /* 6 * u_ijk */
    /* - neighbor (i-1,j,k): idx - sij */
    test    %r12, %r12
    jz      .Lmv_no_im
    mov     %rcx, %rax
    sub     %r11, %rax
    subsd   (%rdi,%rax,8), %xmm0
.Lmv_no_im:
    /* - neighbor (i+1,j,k): idx + sij, only if i+1 < nx */
    lea     1(%r12), %rax
    cmp     %r8, %rax
    je      .Lmv_no_ip
    mov     %rcx, %rax
    add     %r11, %rax
    subsd   (%rdi,%rax,8), %xmm0
.Lmv_no_ip:
    /* - neighbor (i,j-1,k): idx - nz */
    test    %r13, %r13
    jz      .Lmv_no_jm
    mov     %rcx, %rax
    sub     %r10, %rax
    subsd   (%rdi,%rax,8), %xmm0
.Lmv_no_jm:
    /* - neighbor (i,j+1,k): idx + nz, only if j+1 < ny */
    lea     1(%r13), %rax
    cmp     %r9, %rax
    je      .Lmv_no_jp
    mov     %rcx, %rax
    add     %r10, %rax
    subsd   (%rdi,%rax,8), %xmm0
.Lmv_no_jp:
    /* - neighbor (i,j,k-1) */
    test    %rbx, %rbx
    jz      .Lmv_no_km
    subsd   -8(%rdi,%rcx,8), %xmm0
.Lmv_no_km:
    /* - neighbor (i,j,k+1), only if k+1 < nz */
    lea     1(%rbx), %rax
    cmp     %r10, %rax
    je      .Lmv_no_kp
    subsd   8(%rdi,%rcx,8), %xmm0
.Lmv_no_kp:
    movsd   %xmm0, (%rsi,%rcx,8)        /* dst[idx] */
    inc     %rcx
    inc     %rbx
    cmp     %r10, %rbx
    jne     .Lmv_k
    inc     %r13
    cmp     %r9, %r13
    jne     .Lmv_j
    inc     %r12
    cmp     %r8, %r12
    jne     .Lmv_i
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size   matvec, .-matvec

    .section .rodata
    .align  8
.Lsix:
    .double 6.0

    .section .note.GNU-stack,"",@progbits
