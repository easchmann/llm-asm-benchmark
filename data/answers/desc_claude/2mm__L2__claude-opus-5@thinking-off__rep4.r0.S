    .text
    .globl mm2
    .type mm2, @function

/* void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
            double *tmp, const double *A, const double *B, const double *C,
            double *D)
   rdi=ni rsi=nj rdx=nk rcx=nl xmm0=alpha xmm1=beta r8=tmp r9=A
   [rsp+8]=B [rsp+16]=C [rsp+24]=D                                     */

mm2:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* stack args (after 6 pushes + saved rbp): use rbp-relative */
    mov     16(%rbp), %r10          /* B */
    mov     24(%rbp), %r11          /* C */
    mov     32(%rbp), %rax          /* D */

    /* spill to local area */
    sub     $96, %rsp
    mov     %rdi, -8(%rbp)          /* ni   (relative to rbp: use negative offsets below rbx..r15 region) */
    /* NOTE: -8..-48(%rbp) are used by the pushes.  Use the sub'ed area instead. */
    /* Recompute: after pushes rsp = rbp-48 ; after sub rsp = rbp-144.
       Local slots: rbp-56 .. rbp-144 are free. */
    mov     %rdi, -56(%rbp)         /* ni */
    mov     %rsi, -64(%rbp)         /* nj */
    mov     %rdx, -72(%rbp)         /* nk */
    mov     %rcx, -80(%rbp)         /* nl */
    mov     %r8,  -88(%rbp)         /* tmp */
    mov     %r9,  -96(%rbp)         /* A */
    mov     %r10, -104(%rbp)        /* B */
    mov     %r11, -112(%rbp)        /* C */
    mov     %rax, -120(%rbp)        /* D */
    vmovsd  %xmm0, -128(%rbp)       /* alpha */
    vmovsd  %xmm1, -136(%rbp)       /* beta */

/* ================= Phase 1: tmp = alpha * A * B ================= */

    mov     -96(%rbp), %r12         /* Arow = A */
    mov     -88(%rbp), %r13         /* Trow = tmp */
    xor     %rbx, %rbx              /* i = 0 */

.Lp1_i:
    cmp     -56(%rbp), %rbx
    jge     .Lp1_done

    /* ---- zero tmp row (nj doubles) ---- */
    mov     -64(%rbp), %rcx         /* nj */
    xor     %rax, %rax
    vxorpd  %ymm0, %ymm0, %ymm0
    mov     %rcx, %rdx
    and     $-4, %rdx               /* nj4 */
.Lzero4:
    cmp     %rdx, %rax
    jge     .Lzero1c
    vmovupd %ymm0, (%r13,%rax,8)
    add     $4, %rax
    jmp     .Lzero4
.Lzero1c:
    cmp     %rcx, %rax
    jge     .Lzero_done
    vmovsd  %xmm0, (%r13,%rax,8)
    inc     %rax
    jmp     .Lzero1c
.Lzero_done:

    /* ---- for k in 0..nk-1 : tmp_row += (alpha*A[i][k]) * B_row_k ---- */
    mov     -104(%rbp), %r14        /* Brow = B */
    xor     %r15, %r15              /* k = 0 */
.Lp1_k:
    cmp     -72(%rbp), %r15
    jge     .Lp1_k_done

    vmovsd  -128(%rbp), %xmm1       /* alpha */
    vmulsd  (%r12,%r15,8), %xmm1, %xmm1   /* s = alpha * A[i][k] */
    vbroadcastsd %xmm1, %ymm2
    /* also keep scalar in xmm1 */

    mov     -64(%rbp), %rcx         /* nj */
    mov     %rcx, %rdx
    and     $-8, %rdx               /* nj8 */
    xor     %rax, %rax
.Lp1_j8:
    cmp     %rdx, %rax
    jge     .Lp1_j4
    vmovupd (%r14,%rax,8), %ymm3
    vmovupd 32(%r14,%rax,8), %ymm4
    vmovupd (%r13,%rax,8), %ymm5
    vmovupd 32(%r13,%rax,8), %ymm6
    vfmadd231pd %ymm2, %ymm3, %ymm5
    vfmadd231pd %ymm2, %ymm4, %ymm6
    vmovupd %ymm5, (%r13,%rax,8)
    vmovupd %ymm6, 32(%r13,%rax,8)
    add     $8, %rax
    jmp     .Lp1_j8
.Lp1_j4:
    mov     %rcx, %rdx
    and     $-4, %rdx
.Lp1_j4l:
    cmp     %rdx, %rax
    jge     .Lp1_j1
    vmovupd (%r14,%rax,8), %ymm3
    vmovupd (%r13,%rax,8), %ymm5
    vfmadd231pd %ymm2, %ymm3, %ymm5
    vmovupd %ymm5, (%r13,%rax,8)
    add     $4, %rax
    jmp     .Lp1_j4l
.Lp1_j1:
    cmp     %rcx, %rax
    jge     .Lp1_j_done
    vmovsd  (%r14,%rax,8), %xmm3
    vmovsd  (%r13,%rax,8), %xmm5
    vfmadd231sd %xmm1, %xmm3, %xmm5
    vmovsd  %xmm5, (%r13,%rax,8)
    inc     %rax
    jmp     .Lp1_j1
.Lp1_j_done:

    mov     -64(%rbp), %rax         /* nj */
    lea     (%r14,%rax,8), %r14     /* Brow += nj */
    inc     %r15
    jmp     .Lp1_k
.Lp1_k_done:

    mov     -72(%rbp), %rax         /* nk */
    lea     (%r12,%rax,8), %r12     /* Arow += nk */
    mov     -64(%rbp), %rax         /* nj */
    lea     (%r13,%rax,8), %r13     /* Trow += nj */
    inc     %rbx
    jmp     .Lp1_i
.Lp1_done:

/* ================= Phase 2: D = tmp * C + beta * D ================= */

    mov     -88(%rbp), %r13         /* Trow = tmp */
    mov     -120(%rbp), %r12        /* Drow = D */
    xor     %rbx, %rbx              /* i = 0 */

.Lp2_i:
    cmp     -56(%rbp), %rbx
    jge     .Lp2_done

    /* ---- D row *= beta ---- */
    vmovsd  -136(%rbp), %xmm1
    vbroadcastsd %xmm1, %ymm2
    mov     -80(%rbp), %rcx         /* nl */
    mov     %rcx, %rdx
    and     $-4, %rdx
    xor     %rax, %rax
.Lp2_b4:
    cmp     %rdx, %rax
    jge     .Lp2_b1
    vmovupd (%r12,%rax,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r12,%rax,8)
    add     $4, %rax
    jmp     .Lp2_b4
.Lp2_b1:
    cmp     %rcx, %rax
    jge     .Lp2_b_done
    vmovsd  (%r12,%rax,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%r12,%rax,8)
    inc     %rax
    jmp     .Lp2_b1
.Lp2_b_done:

    /* ---- for j in 0..nj-1 : D_row += tmp[i][j] * C_row_j ---- */
    mov     -112(%rbp), %r14        /* Crow = C */
    xor     %r15, %r15              /* j = 0 */
.Lp2_j:
    cmp     -64(%rbp), %r15
    jge     .Lp2_j_done

    vmovsd  (%r13,%r15,8), %xmm1    /* t = tmp[i][j] */
    vbroadcastsd %xmm1, %ymm2

    mov     -80(%rbp), %rcx         /* nl */
    mov     %rcx, %rdx
    and     $-8, %rdx
    xor     %rax, %rax
.Lp2_l8:
    cmp     %rdx, %rax
    jge     .Lp2_l4
    vmovupd (%r14,%rax,8), %ymm3
    vmovupd 32(%r14,%rax,8), %ymm4
    vmovupd (%r12,%rax,8), %ymm5
    vmovupd 32(%r12,%rax,8), %ymm6
    vfmadd231pd %ymm2, %ymm3, %ymm5
    vfmadd231pd %ymm2, %ymm4, %ymm6
    vmovupd %ymm5, (%r12,%rax,8)
    vmovupd %ymm6, 32(%r12,%rax,8)
    add     $8, %rax
    jmp     .Lp2_l8
.Lp2_l4:
    mov     %rcx, %rdx
    and     $-4, %rdx
.Lp2_l4l:
    cmp     %rdx, %rax
    jge     .Lp2_l1
    vmovupd (%r14,%rax,8), %ymm3
    vmovupd (%r12,%rax,8), %ymm5
    vfmadd231pd %ymm2, %ymm3, %ymm5
    vmovupd %ymm5, (%r12,%rax,8)
    add     $4, %rax
    jmp     .Lp2_l4l
.Lp2_l1:
    cmp     %rcx, %rax
    jge     .Lp2_l_done
    vmovsd  (%r14,%rax,8), %xmm3
    vmovsd  (%r12,%rax,8), %xmm5
    vfmadd231sd %xmm1, %xmm3, %xmm5
    vmovsd  %xmm5, (%r12,%rax,8)
    inc     %rax
    jmp     .Lp2_l1
.Lp2_l_done:

    mov     -80(%rbp), %rax         /* nl */
    lea     (%r14,%rax,8), %r14     /* Crow += nl */
    inc     %r15
    jmp     .Lp2_j
.Lp2_j_done:

    mov     -64(%rbp), %rax         /* nj */
    lea     (%r13,%rax,8), %r13     /* Trow += nj */
    mov     -80(%rbp), %rax         /* nl */
    lea     (%r12,%rax,8), %r12     /* Drow += nl */
    inc     %rbx
    jmp     .Lp2_i
.Lp2_done:

    vzeroupper
    add     $96, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
