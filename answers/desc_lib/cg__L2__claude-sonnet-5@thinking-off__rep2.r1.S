/* cg.S
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * work layout: r = work + 0*n, p = work + 1*n, Ap = work + 2*n
 * where n = nx*ny*nz.
 *
 * System V AMD64 calling convention.
 * Args: rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, [rsp+8 at entry]=work
 */

    .text
    .globl cg
    .type cg,@function

/* Stack frame layout (after prologue), all relative to %rsp:
 *   0  : nx
 *   8  : ny
 *   16 : nz
 *   24 : n
 *   32 : b
 *   40 : x
 *   48 : r
 *   56 : p
 *   64 : Ap
 *   72 : iters
 *   80 : rr_old
 *   88 : rr_new
 *   96 : alpha
 *   104: beta
 *   112: scratch
 * total frame size = 128 (keep 16-aligned), plus pushed regs
 */

cg:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp
    /* 6 pushes = 48 bytes; rsp now 16-aligned minus 8 relative to entry (odd pushes count) */
    /* entry rsp was 16-aligned before call (per SysV, rsp%16==0 at call site, so after call
       return addr pushed makes it 8 mod 16 at function entry). After 6 pushes (48 bytes),
       rsp mod 16 = (8 + 48) mod 16 = 56 mod 16 = 8. So we need to sub 8 more plus frame. */
    sub     $136, %rsp     /* 128 frame + 8 padding => total sub keeps alignment: (8+48+136)=192 mod16=0 */

    /* work pointer is 7th arg, at [original_rsp + 8] where original_rsp is rsp at entry
     * (before our pushes). original_rsp = current_rsp + 136 + 48 = current_rsp + 184
     * so work = [current_rsp + 184 + 8] = [current_rsp + 192]
     */
    movq    192(%rsp), %rax    /* work */

    movq    %rdi, 0(%rsp)      /* nx */
    movq    %rsi, 8(%rsp)      /* ny */
    movq    %rdx, 16(%rsp)     /* nz */
    movq    %rcx, 72(%rsp)     /* iters */
    movq    %r8,  32(%rsp)     /* b */
    movq    %r9,  40(%rsp)     /* x */

    /* n = nx*ny*nz */
    movq    %rdi, %rbx
    imulq   %rsi, %rbx
    imulq   %rdx, %rbx
    movq    %rbx, 24(%rsp)     /* n */

    /* r = work, p = work+n, Ap = work+2n */
    movq    %rax, 48(%rsp)              /* r */
    leaq    (%rax, %rbx, 8), %rcx
    movq    %rcx, 56(%rsp)              /* p */
    leaq    (%rcx, %rbx, 8), %rdx
    movq    %rdx, 64(%rsp)              /* Ap */

    /* ----- compute Ax -> store into Ap buffer as scratch ----- */
    movq    40(%rsp), %rdi   /* x */
    movq    64(%rsp), %rsi   /* dest = Ap buffer */
    call    apply_A

    /* r = b - Ax; p = r */
    movq    24(%rsp), %rcx   /* n */
    movq    32(%rsp), %rsi   /* b */
    movq    64(%rsp), %rdx   /* Ap (=A*x) */
    movq    48(%rsp), %rdi   /* r */
    movq    56(%rsp), %r8    /* p */
    xorq    %rax, %rax
.init_rp_loop:
    cmpq    %rcx, %rax
    jge     .init_rp_done
    movsd   (%rsi, %rax, 8), %xmm0
    movsd   (%rdx, %rax, 8), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdi, %rax, 8)
    movsd   %xmm0, (%r8, %rax, 8)
    incq    %rax
    jmp     .init_rp_loop
.init_rp_done:

    /* rr_old = r^T r */
    movq    48(%rsp), %rdi
    movq    24(%rsp), %rcx
    call    dotprod
    movsd   %xmm0, 80(%rsp)   /* rr_old */

    /* main loop */
    xorq    %r15, %r15          /* iteration counter */
.main_loop:
    movq    72(%rsp), %rax
    cmpq    %rax, %r15
    jge     .main_done

    /* Ap = A*p */
    movq    56(%rsp), %rdi
    movq    64(%rsp), %rsi
    call    apply_A

    /* pAp = p^T Ap */
    movq    56(%rsp), %rdi
    movq    64(%rsp), %rsi
    movq    24(%rsp), %rcx
    call    dotprod2
    movsd   %xmm0, 112(%rsp)   /* pAp */

    /* alpha = rr_old / pAp */
    movsd   80(%rsp), %xmm0
    movsd   112(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 96(%rsp)  /* alpha */

    /* x += alpha*p ; r -= alpha*Ap */
    movq    24(%rsp), %rcx
    movq    40(%rsp), %rdi   /* x */
    movq    56(%rsp), %rsi   /* p */
    movq    48(%rsp), %rdx   /* r */
    movq    64(%rsp), %r8    /* Ap */
    movsd   96(%rsp), %xmm0  /* alpha */
    vbroadcastsd %xmm0, %ymm0
    xorq    %rax, %rax
    movq    %rcx, %r9
    andq    $-4, %r9
.upd_loop_v:
    cmpq    %r9, %rax
    jge     .upd_scalar_setup
    vmovupd (%rdi, %rax, 8), %ymm1
    vmovupd (%rsi, %rax, 8), %ymm2
    vfmadd231pd %ymm0, %ymm2, %ymm1    /* ymm1 = x + alpha*p */
    vmovupd %ymm1, (%rdi, %rax, 8)
    vmovupd (%rdx, %rax, 8), %ymm3
    vmovupd (%r8, %rax, 8), %ymm4
    vfnmadd231pd %ymm0, %ymm4, %ymm3   /* ymm3 = r - alpha*Ap */
    vmovupd %ymm3, (%rdx, %rax, 8)
    addq    $4, %rax
    jmp     .upd_loop_v
.upd_scalar_setup:
.upd_scalar_loop:
    cmpq    %rcx, %rax
    jge     .upd_scalar_done
    movsd   96(%rsp), %xmm0
    movsd   (%rdi, %rax, 8), %xmm1
    movsd   (%rsi, %rax, 8), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%rdi, %rax, 8)
    movsd   96(%rsp), %xmm0
    movsd   (%rdx, %rax, 8), %xmm3
    movsd   (%r8, %rax, 8), %xmm4
    mulsd   %xmm0, %xmm4
    subsd   %xmm4, %xmm3
    movsd   %xmm3, (%rdx, %rax, 8)
    incq    %rax
    jmp     .upd_scalar_loop
.upd_scalar_done:

    /* rr_new = r^T r */
    movq    48(%rsp), %rdi
    movq    24(%rsp), %rcx
    call    dotprod
    movsd   %xmm0, 88(%rsp)  /* rr_new */

    /* beta = rr_new / rr_old */
    movsd   88(%rsp), %xmm0
    movsd   80(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 104(%rsp)  /* beta */

    /* p = r + beta*p */
    movq    24(%rsp), %rcx
    movq    48(%rsp), %rdi
    movq    56(%rsp), %rsi
    movsd   104(%rsp), %xmm0
    vbroadcastsd %xmm0, %ymm0
    xorq    %rax, %rax
    movq    %rcx, %r9
    andq    $-4, %r9
.p_upd_v:
    cmpq    %r9, %rax
    jge     .p_upd_s
    vmovupd (%rdi, %rax, 8), %ymm1
    vmovupd (%rsi, %rax, 8), %ymm2
    vfmadd231pd %ymm0, %ymm2, %ymm1
    vmovupd %ymm1, (%rsi, %rax, 8)
    addq    $4, %rax
    jmp     .p_upd_v
.p_upd_s:
    cmpq    %rcx, %rax
    jge     .p_upd_done
    movsd   104(%rsp), %xmm0
    movsd   (%rdi, %rax, 8), %xmm1
    movsd   (%rsi, %rax, 8), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%rsi, %rax, 8)
    incq    %rax
    jmp     .p_upd_s
.p_upd_done:

    /* rr_old = rr_new */
    movsd   88(%rsp), %xmm0
    movsd   %xmm0, 80(%rsp)

    incq    %r15
    jmp     .main_loop

.main_done:
    movsd   80(%rsp), %xmm0   /* return rr_old (= r_iters^T r_iters) */

    add     $136, %rsp
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size cg, .-cg

/* ---------------------------------------------------------------
 * apply_A: dest[idx] = A * v  (7-point Laplacian with zero Dirichlet bc)
 * in: rdi = v pointer, rsi = dest pointer
 * Called from within cg's frame; cg's locals are at [rsp_at_call + 8 .. ]
 * because 'call' pushes an 8-byte return address.
 * nx at cg-frame offset 0, ny at 8, nz at 16.
 * --------------------------------------------------------------- */
    .type apply_A,@function
apply_A:
    movq    0+8(%rsp), %r8    /* nx */
    movq    8+8(%rsp), %r9    /* ny */
    movq    16+8(%rsp), %r10  /* nz */

    /* loop over i,j,k using nested loops with linear index t = (i*ny+j)*nz+k */
    xorq    %rax, %rax        /* t = linear index */
    xorq    %r11, %r11        /* i */
.aA_i:
    cmpq    %r8, %r11
    jge     .aA_done
    xorq    %rbx, %rbx        /* j */
.aA_j:
    cmpq    %r9, %rbx
    jge     .aA_i_next
    xorq    %rcx, %rcx        /* k */
.aA_k:
    cmpq    %r10, %rcx
    jge     .aA_j_next

    /* center */
    movsd   (%rdi, %rax, 8), %xmm0
    movsd   .Lsix(%rip), %xmm1
    mulsd   %xmm1, %xmm0       /* 6*center */

    /* i-1 */
    testq   %r11, %r11
    jz      .aA_skip_im1
    movq    %r9, %rdx
    imulq   %r10, %rdx         /* ny*nz */
    movq    %rax, %r12
    subq    %rdx, %r12
    movsd   (%rdi, %r12, 8), %xmm2
    subsd   %xmm2, %xmm0
.aA_skip_im1:
    /* i+1 */
    movq    %r11, %r12
    incq    %r12
    cmpq    %r8, %r12
    jge     .aA_skip_ip1
    movq    %r9, %rdx
    imulq   %r10, %rdx
    movq    %rax, %r12
    addq    %rdx, %r12
    movsd   (%rdi, %r12, 8), %xmm2
    subsd   %xmm2, %xmm0
.aA_skip_ip1:
    /* j-1 */
    testq   %rbx, %rbx
    jz      .aA_skip_jm1
    movq    %rax, %r12
    subq    %r10, %r12
    movsd   (%rdi, %r12, 8), %xmm2
    subsd   %xmm2, %xmm0
.aA_skip_jm1:
    /* j+1 */
    movq    %rbx, %r12
    incq    %r12
    cmpq    %r9, %r12
    jge     .aA_skip_jp1
    movq    %rax, %r12
    addq    %r10, %r12
    movsd   (%rdi, %r12, 8), %xmm2
    subsd   %xmm2, %xmm0
.aA_skip_jp1:
    /* k-1 */
    testq   %rcx, %rcx
    jz      .aA_skip_km1
    movq    %rax, %r12
    decq    %r12
    movsd   (%rdi, %r12, 8), %xmm2
    subsd   %xmm2, %xmm0
.aA_skip_km1:
    /* k+1 */
    movq    %rcx, %r12
    incq    %r12
    cmpq    %r10, %r12
    jge     .aA_skip_kp1
    movq    %rax, %r12
    incq    %r12
    movsd   (%rdi, %r12, 8), %xmm2
    subsd   %xmm2, %xmm0
.aA_skip_kp1:

    movsd   %xmm0, (%rsi, %rax, 8)

    incq    %rax
    incq    %rcx
    jmp     .aA_k
.aA_j_next:
    incq    %rbx
    jmp     .aA_j
.aA_i_next:
    incq    %r11
    jmp     .aA_i
.aA_done:
    ret
    .size apply_A, .-apply_A

/* ---------------------------------------------------------------
 * dotprod: compute dot(v,v) for vector at rdi, length rcx -> xmm0
 * --------------------------------------------------------------- */
    .type dotprod,@function
dotprod:
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
    movq    %rcx, %r8
    andq    $-4, %r8
.dp_v:
    cmpq    %r8, %rax
    jge     .dp_tail
    vmovupd (%rdi, %rax, 8), %ymm1
    vfmadd231pd %ymm1, %ymm1, %ymm0
    addq    $4, %rax
    jmp     .dp_v
.dp_tail:
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
.dp_s:
    cmpq    %rcx, %rax
    jge     .dp_done
    movsd   (%rdi, %rax, 8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    jmp     .dp_s
.dp_done:
    ret
    .size dotprod, .-dotprod

/* ---------------------------------------------------------------
 * dotprod2: compute dot(a,b): a at rdi, b at rsi, length rcx -> xmm0
 * --------------------------------------------------------------- */
    .type dotprod2,@function
dotprod2:
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
    movq    %rcx, %r8
    andq    $-4, %r8
.dp2_v:
    cmpq    %r8, %rax
    jge     .dp2_tail
    vmovupd (%rdi, %rax, 8), %ymm1
    vmovupd (%rsi, %rax, 8), %ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm0
    addq    $4, %rax
    jmp     .dp2_v
.dp2_tail:
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
.dp2_s:
    cmpq    %rcx, %rax
    jge     .dp2_done
    movsd   (%rdi, %rax, 8), %xmm1
    movsd   (%rsi, %rax, 8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    jmp     .dp2_s
.dp2_done:
    ret
    .size dotprod2, .-dotprod2

    .section .rodata
    .align 8
.Lsix:
    .double 6.0
