/* cg.S
 * Conjugate Gradient solver for the 7-point Laplacian on an nx x ny x nz grid.
 * x86-64, AT&T syntax, GNU assembler, System V AMD64 calling convention.
 *
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 */

    .text
    .globl cg
    .type cg, @function

cg:
    /* ---- prologue ---- */
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $160, %rsp

    /* load 7th argument (work) from caller's stack:
       offset from current rsp = 160 (sub) + 48 (6 pushes) + 8 (return addr) = 216 */
    movq    216(%rsp), %rax     /* work */

    /* stack frame layout (all relative to rsp after sub $160):
         0   : b
         8   : x
         16  : work        (r_vec)
         24  : p_vec
         32  : Ap_vec
         40  : n  (nx*ny*nz, integer)
         48  : nx
         56  : ny
         64  : nz
         72  : iters
         80  : rr      (double)
         88  : rr_new  (double) (scratch)
         96  : alpha   (double)
         104 : beta    (double)
         112 : pAp     (double)
         120 : unused
    */

    movq    %rdi, 48(%rsp)      /* nx */
    movq    %rsi, 56(%rsp)      /* ny */
    movq    %rdx, 64(%rsp)      /* nz */
    movq    %rcx, 72(%rsp)      /* iters */
    movq    %r8,  0(%rsp)       /* b */
    movq    %r9,  8(%rsp)       /* x */
    movq    %rax, 16(%rsp)      /* work -> r_vec */

    /* n = nx*ny*nz */
    movq    %rdi, %rax
    imulq   %rsi, %rax
    imulq   %rdx, %rax
    movq    %rax, 40(%rsp)      /* n */

    /* p_vec = work + n ; Ap_vec = work + 2n  (in doubles, *8 bytes) */
    movq    %rax, %rbx
    shlq    $3, %rbx            /* n*8 */
    movq    16(%rsp), %rcx
    addq    %rbx, %rcx
    movq    %rcx, 24(%rsp)      /* p_vec */
    addq    %rbx, %rcx
    movq    %rcx, 32(%rsp)      /* Ap_vec */

    /* persistent regs for grid dims used by matvec routine */
    movq    48(%rsp), %rbx      /* nx */
    movq    56(%rsp), %r12      /* ny */
    movq    64(%rsp), %r13      /* nz */

    /* ---------------------------------------------------------------
       Step 1: Ap_vec = A * x   (initial residual computation)
       --------------------------------------------------------------- */
    movq    8(%rsp), %rdi       /* src = x */
    movq    32(%rsp), %rsi      /* dst = Ap_vec */
    call    matvec

    /* r_vec = b - Ap_vec ; p_vec = r_vec */
    movq    40(%rsp), %rcx      /* n */
    movq    0(%rsp), %rdi       /* b */
    movq    32(%rsp), %rsi      /* Ap_vec */
    movq    16(%rsp), %rdx      /* r_vec */
    movq    24(%rsp), %r8       /* p_vec */
.init_r_loop:
    testq   %rcx, %rcx
    jz      .init_r_done
    movsd   (%rdi), %xmm0
    movsd   (%rsi), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdx)
    movsd   %xmm0, (%r8)
    addq    $8, %rdi
    addq    $8, %rsi
    addq    $8, %rdx
    addq    $8, %r8
    decq    %rcx
    jmp     .init_r_loop
.init_r_done:

    /* rr = dot(r_vec, r_vec) */
    movq    16(%rsp), %rdi
    movq    16(%rsp), %rsi
    movq    40(%rsp), %rcx
    call    dotprod
    movsd   %xmm0, 80(%rsp)     /* rr */

    movq    72(%rsp), %r15      /* iters loop counter */
    testq   %r15, %r15
    jz      .cg_done

.main_loop:
    testq   %r15, %r15
    jz      .cg_done

    /* Ap_vec = A * p_vec */
    movq    24(%rsp), %rdi
    movq    32(%rsp), %rsi
    call    matvec

    /* pAp = dot(p_vec, Ap_vec) */
    movq    24(%rsp), %rdi
    movq    32(%rsp), %rsi
    movq    40(%rsp), %rcx
    call    dotprod
    movsd   %xmm0, 112(%rsp)    /* pAp */

    /* alpha = rr / pAp */
    movsd   80(%rsp), %xmm0
    movsd   112(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 96(%rsp)     /* alpha */

    /* x += alpha * p ;  r -= alpha * Ap */
    movq    40(%rsp), %rcx
    movq    8(%rsp), %rdi        /* x */
    movq    24(%rsp), %rsi       /* p */
    movq    16(%rsp), %rdx       /* r */
    movq    32(%rsp), %r8        /* Ap */
    movsd   96(%rsp), %xmm2      /* alpha */
.update_xr_loop:
    testq   %rcx, %rcx
    jz      .update_xr_done
    movsd   (%rsi), %xmm1        /* p_i */
    movsd   %xmm2, %xmm3
    mulsd   %xmm1, %xmm3         /* alpha*p_i */
    movsd   (%rdi), %xmm0
    addsd   %xmm3, %xmm0
    movsd   %xmm0, (%rdi)        /* x_i += alpha*p_i */

    movsd   (%r8), %xmm4         /* Ap_i */
    movsd   %xmm2, %xmm5
    mulsd   %xmm4, %xmm5         /* alpha*Ap_i */
    movsd   (%rdx), %xmm0
    subsd   %xmm5, %xmm0
    movsd   %xmm0, (%rdx)        /* r_i -= alpha*Ap_i */

    addq    $8, %rdi
    addq    $8, %rsi
    addq    $8, %rdx
    addq    $8, %r8
    decq    %rcx
    jmp     .update_xr_loop
.update_xr_done:

    /* rr_new = dot(r,r) */
    movq    16(%rsp), %rdi
    movq    16(%rsp), %rsi
    movq    40(%rsp), %rcx
    call    dotprod
    movsd   %xmm0, 88(%rsp)      /* rr_new */

    /* beta = rr_new / rr */
    movsd   88(%rsp), %xmm0
    movsd   80(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 104(%rsp)     /* beta */

    /* p = r + beta * p */
    movq    40(%rsp), %rcx
    movq    16(%rsp), %rdi        /* r */
    movq    24(%rsp), %rsi        /* p */
    movsd   104(%rsp), %xmm2      /* beta */
.update_p_loop:
    testq   %rcx, %rcx
    jz      .update_p_done
    movsd   (%rsi), %xmm1
    mulsd   %xmm2, %xmm1          /* beta*p_i */
    movsd   (%rdi), %xmm0
    addsd   %xmm1, %xmm0          /* r_i + beta*p_i */
    movsd   %xmm0, (%rsi)
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rcx
    jmp     .update_p_loop
.update_p_done:

    /* rr = rr_new */
    movsd   88(%rsp), %xmm0
    movsd   %xmm0, 80(%rsp)

    decq    %r15
    jmp     .main_loop

.cg_done:
    movsd   80(%rsp), %xmm0      /* return rr */

    add     $160, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size cg, .-cg

/* =====================================================================
   dotprod: xmm0 = sum_{i=0}^{rcx-1} rdi[i] * rsi[i]   (doubles)
   Clobbers: rax, rdi, rsi, rcx, xmm0-xmm2.
   ===================================================================== */
    .type dotprod, @function
dotprod:
    xorpd   %xmm0, %xmm0
.dot_loop:
    testq   %rcx, %rcx
    jz      .dot_ret
    movsd   (%rdi), %xmm1
    movsd   (%rsi), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rcx
    jmp     .dot_loop
.dot_ret:
    ret
    .size dotprod, .-dotprod

/* =====================================================================
   matvec: dst[idx] = 6*src[idx] - sum of up to 6 neighbors (0 outside grid)
   Input: rdi = src pointer, rsi = dst pointer
   Uses rbx=nx, r12=ny, r13=nz (set by caller before any call).
   Clobbers: rax,rcx,rdx,rdi,rsi,r8,r9,r10,r11,xmm0-xmm2
   ===================================================================== */
    .type matvec, @function
matvec:
    movq    %r13, %r10
    imulq   %r12, %r10
    shlq    $3, %r10            /* r10 = stride_i_bytes = ny*nz*8 */
    movq    %r13, %r11
    shlq    $3, %r11            /* r11 = stride_j_bytes = nz*8 */

    movq    %rdi, %r8           /* p_cur starts at src */
    movq    %rsi, %r9           /* q_cur starts at dst */

    xorq    %rax, %rax          /* i = 0 */
.mv_i_loop:
    cmpq    %rbx, %rax
    jge     .mv_i_done

    xorq    %rcx, %rcx          /* j = 0 */
.mv_j_loop:
    cmpq    %r12, %rcx
    jge     .mv_j_done

    xorq    %rdx, %rdx          /* k = 0 */
.mv_k_loop:
    cmpq    %r13, %rdx
    jge     .mv_k_done

    movsd   (%r8), %xmm0
    movsd   .mv_six(%rip), %xmm1
    mulsd   %xmm0, %xmm1        /* 6*src[idx] */

    /* i-1 */
    testq   %rax, %rax
    jz      .mv_skip_im
    movq    %r8, %rdi
    subq    %r10, %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm2, %xmm1
.mv_skip_im:
    /* i+1 */
    movq    %rax, %rdi
    incq    %rdi
    cmpq    %rbx, %rdi
    jge     .mv_skip_ip
    movq    %r8, %rdi
    addq    %r10, %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm2, %xmm1
.mv_skip_ip:
    /* j-1 */
    testq   %rcx, %rcx
    jz      .mv_skip_jm
    movq    %r8, %rdi
    subq    %r11, %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm2, %xmm1
.mv_skip_jm:
    /* j+1 */
    movq    %rcx, %rdi
    incq    %rdi
    cmpq    %r12, %rdi
    jge     .mv_skip_jp
    movq    %r8, %rdi
    addq    %r11, %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm2, %xmm1
.mv_skip_jp:
    /* k-1 */
    testq   %rdx, %rdx
    jz      .mv_skip_km
    movq    %r8, %rdi
    subq    $8, %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm2, %xmm1
.mv_skip_km:
    /* k+1 */
    movq    %rdx, %rdi
    incq    %rdi
    cmpq    %r13, %rdi
    jge     .mv_skip_kp
    movq    %r8, %rdi
    addq    $8, %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm2, %xmm1
.mv_skip_kp:

    movsd   %xmm1, (%r9)

    addq    $8, %r8
    addq    $8, %r9
    incq    %rdx
    jmp     .mv_k_loop
.mv_k_done:

    incq    %rcx
    jmp     .mv_j_loop
.mv_j_done:

    incq    %rax
    jmp     .mv_i_loop
.mv_i_done:
    ret
    .size matvec, .-matvec

    .section .rodata
    .align 8
.mv_six:
    .double 6.0
