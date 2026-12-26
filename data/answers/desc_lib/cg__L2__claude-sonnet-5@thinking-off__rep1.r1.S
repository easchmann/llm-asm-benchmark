/* cg.S - Conjugate Gradient method for 7-point Laplacian on nx x ny x nz grid
 *
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * SysV AMD64: rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, [stack]=work
 *
 * work layout: three arrays of n=nx*ny*nz doubles: r, p, Ap
 */

    .text
    .globl cg
    .type cg, @function

cg:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    /* after 6 pushes (48 bytes), return addr at [rsp+48], work arg at [rsp+56] */
    movq    56(%rsp), %r10     /* work base */

    movq    %rdi, %r12         /* nx */
    movq    %rsi, %r13         /* ny */
    movq    %rdx, %r14         /* nz */
    movq    %rcx, %r15         /* iters */
    movq    %r8,  %rbx         /* b */
    movq    %r9,  %rbp         /* x */

    /* n = nx*ny*nz */
    movq    %r12, %rax
    imulq   %r13, %rax
    imulq   %r14, %rax

    leaq    (%r10), %r9            /* r_ptr */
    leaq    (%r10,%rax,8), %r8     /* p_ptr */
    leaq    (%r8,%rax,8), %rdx     /* Ap_ptr */

    subq    $64, %rsp
    /* local frame (relative to current rsp):
       0  : r_ptr
       8  : p_ptr
       16 : Ap_ptr
       24 : n
       32 : rsold (double)
       40 : iter counter
    */
    movq    %r9,  0(%rsp)
    movq    %r8,  8(%rsp)
    movq    %rdx, 16(%rsp)
    movq    %rax, 24(%rsp)

    /* ---- Ap = A*x ---- */
    movq    %rbp, %rsi
    movq    16(%rsp), %rdi
    call    apply_laplacian

    /* r = b - Ap ; p = r */
    movq    24(%rsp), %rcx
    movq    %rbx, %rsi
    movq    16(%rsp), %rdx
    movq    0(%rsp), %rdi
    movq    8(%rsp), %r8
    xorq    %rax, %rax
.vinit:
    cmpq    %rcx, %rax
    jge     .vinit_done
    movq    %rcx, %r9
    subq    %rax, %r9
    cmpq    $4, %r9
    jl      .vinit_s
    vmovupd (%rsi,%rax,8), %ymm0
    vmovupd (%rdx,%rax,8), %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rax,8)
    vmovupd %ymm0, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .vinit
.vinit_s:
    vmovsd  (%rsi,%rax,8), %xmm0
    vmovsd  (%rdx,%rax,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rax,8)
    vmovsd  %xmm0, (%r8,%rax,8)
    incq    %rax
    jmp     .vinit
.vinit_done:
    vzeroupper

    movq    24(%rsp), %rcx
    movq    0(%rsp), %rsi
    movq    0(%rsp), %rdx
    call    dotprod
    movsd   %xmm0, 32(%rsp)

    movq    %r15, 40(%rsp)
    cmpq    $0, %r15
    jle     .alldone

.loop:
    movq    8(%rsp), %rsi
    movq    16(%rsp), %rdi
    call    apply_laplacian

    movq    24(%rsp), %rcx
    movq    8(%rsp), %rsi
    movq    16(%rsp), %rdx
    call    dotprod
    /* xmm0 = pAp */
    movsd   32(%rsp), %xmm1       /* rsold */
    divsd   %xmm0, %xmm1          /* xmm1 = alpha = rsold/pAp */
    movsd   %xmm1, %xmm5
    vzeroupper
    vbroadcastsd %xmm5, %ymm3

    movq    24(%rsp), %rcx
    movq    %rbp, %rdi
    movq    8(%rsp), %rsi
    movq    0(%rsp), %rdx
    movq    16(%rsp), %r8
    xorq    %rax, %rax
.axpy:
    cmpq    %rcx, %rax
    jge     .axpy_done
    movq    %rcx, %r9
    subq    %rax, %r9
    cmpq    $4, %r9
    jl      .axpy_s
    vmovupd (%rdi,%rax,8), %ymm0
    vmovupd (%rsi,%rax,8), %ymm1
    vfmadd231pd %ymm3, %ymm1, %ymm0
    vmovupd %ymm0, (%rdi,%rax,8)
    vmovupd (%rdx,%rax,8), %ymm0
    vmovupd (%r8,%rax,8), %ymm2
    vfnmadd231pd %ymm3, %ymm2, %ymm0
    vmovupd %ymm0, (%rdx,%rax,8)
    addq    $4, %rax
    jmp     .axpy
.axpy_s:
    vmovsd  (%rdi,%rax,8), %xmm0
    vmovsd  (%rsi,%rax,8), %xmm1
    vfmadd231sd %xmm5, %xmm1, %xmm0
    vmovsd  %xmm0, (%rdi,%rax,8)
    vmovsd  (%rdx,%rax,8), %xmm0
    vmovsd  (%r8,%rax,8), %xmm2
    vfnmadd231sd %xmm5, %xmm2, %xmm0
    vmovsd  %xmm0, (%rdx,%rax,8)
    incq    %rax
    jmp     .axpy
.axpy_done:
    vzeroupper

    movq    24(%rsp), %rcx
    movq    0(%rsp), %rsi
    movq    0(%rsp), %rdx
    call    dotprod
    movsd   %xmm0, %xmm6            /* rsnew */
    movsd   32(%rsp), %xmm1         /* rsold */
    movsd   %xmm6, %xmm0
    divsd   %xmm1, %xmm0            /* beta = rsnew/rsold */
    movsd   %xmm0, %xmm5
    vzeroupper
    vbroadcastsd %xmm5, %ymm3

    movq    24(%rsp), %rcx
    movq    0(%rsp), %rdx
    movq    8(%rsp), %rdi
    xorq    %rax, %rax
.pupd:
    cmpq    %rcx, %rax
    jge     .pupd_done
    movq    %rcx, %r9
    subq    %rax, %r9
    cmpq    $4, %r9
    jl      .pupd_s
    vmovupd (%rdx,%rax,8), %ymm0
    vmovupd (%rdi,%rax,8), %ymm1
    vfmadd231pd %ymm3, %ymm1, %ymm0
    vmovupd %ymm0, (%rdi,%rax,8)
    addq    $4, %rax
    jmp     .pupd
.pupd_s:
    vmovsd  (%rdx,%rax,8), %xmm0
    vmovsd  (%rdi,%rax,8), %xmm1
    vfmadd231sd %xmm5, %xmm1, %xmm0
    vmovsd  %xmm0, (%rdi,%rax,8)
    incq    %rax
    jmp     .pupd
.pupd_done:
    vzeroupper

    movsd   %xmm6, 32(%rsp)

    decq    40(%rsp)
    movq    40(%rsp), %rax
    testq   %rax, %rax
    jg      .loop

.alldone:
    movsd   32(%rsp), %xmm0

    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size cg, .-cg


/* -------------------------------------------------------------------------
 * apply_laplacian: dst = A * src
 *   Input: rsi = src, rdi = dst
 *   Globals (must not clobber): r12=nx, r13=ny, r14=nz, r15=iters,
 *                                rbx=b, rbp=x
 * -------------------------------------------------------------------------
 */
    .type apply_laplacian, @function
apply_laplacian:
    pushq   %rsi              /* [rsp+8] saved src */
    pushq   %rdi              /* [rsp+0] saved dst */

    xorq    %r8, %r8          /* i */
.ap_i:
    cmpq    %r12, %r8
    jge     .ap_i_end

    xorq    %r9, %r9          /* j */
.ap_j:
    cmpq    %r13, %r9
    jge     .ap_j_end

    xorq    %r10, %r10        /* k */
.ap_k:
    cmpq    %r14, %r10
    jge     .ap_k_end

    /* idx = (i*ny+j)*nz+k */
    movq    %r8, %r11
    imulq   %r13, %r11
    addq    %r9, %r11
    imulq   %r14, %r11
    addq    %r10, %r11

    movq    0(%rsp), %rdi     /* dst (saved) */
    movq    8(%rsp), %rsi     /* src (saved) */

    vmovsd  (%rsi,%r11,8), %xmm0
    vmulsd  cg_const_six(%rip), %xmm0, %xmm0   /* 6*center */

    /* i-1 */
    testq   %r8, %r8
    jz      1f
    movq    %r11, %rax
    subq    %r13, %rax
    imulq   %r14, %rax
    /* wrong: need to recompute properly, see below */
1:

    /* Correct neighbor computation from scratch using i,j,k */
    /* i-1 */
    testq   %r8, %r8
    jz      10f
    movq    %r8, %rax
    decq    %rax
    imulq   %r13, %rax
    addq    %r9, %rax
    imulq   %r14, %rax
    addq    %r10, %rax
    vmovsd  (%rsi,%rax,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
10:
    /* i+1 */
    movq    %r8, %rax
    incq    %rax
    cmpq    %r12, %rax
    jge     20f
    imulq   %r13, %rax
    addq    %r9, %rax
    imulq   %r14, %rax
    addq    %r10, %rax
    vmovsd  (%rsi,%rax,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
20:
    /* j-1 */
    testq   %r9, %r9
    jz      30f
    movq    %r8, %rax
    imulq   %r13, %rax
    movq    %r9, %rcx
    decq    %rcx
    addq    %rcx, %rax
    imulq   %r14, %rax
    addq    %r10, %rax
    vmovsd  (%rsi,%rax,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
30:
    /* j+1 */
    movq    %r9, %rcx
    incq    %rcx
    cmpq    %r13, %rcx
    jge     40f
    movq    %r8, %rax
    imulq   %r13, %rax
    addq    %rcx, %rax
    imulq   %r14, %rax
    addq    %r10, %rax
    vmovsd  (%rsi,%rax,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
40:
    /* k-1 */
    testq   %r10, %r10
    jz      50f
    movq    %r11, %rax
    decq    %rax
    vmovsd  (%rsi,%rax,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
50:
    /* k+1 */
    movq    %r10, %rcx
    incq    %rcx
    cmpq    %r14, %rcx
    jge     60f
    movq    %r11, %rax
    incq    %rax
    vmovsd  (%rsi,%rax,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
60:
    vmovsd  %xmm0, (%rdi,%r11,8)

    incq    %r10
    jmp     .ap_k
.ap_k_end:
    incq    %r9
    jmp     .ap_j
.ap_j_end:
    incq    %r8
    jmp     .ap_i
.ap_i_end:
    addq    $16, %rsp
    ret

    .size apply_laplacian, .-apply_laplacian


/* -------------------------------------------------------------------------
 * dotprod: rcx = n, rsi = ptr1, rdx = ptr2 -> xmm0 = sum(ptr1[i]*ptr2[i])
 * -------------------------------------------------------------------------
 */
    .type dotprod, @function
dotprod:
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
.dp_loop:
    cmpq    %rcx, %rax
    jge     .dp_reduce
    movq    %rcx, %r9
    subq    %rax, %r9
    cmpq    $4, %r9
    jl      .dp_s
    vmovupd (%rsi,%rax,8), %ymm1
    vmovupd (%rdx,%rax,8), %ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm0
    addq    $4, %rax
    jmp     .dp_loop
.dp_s:
    vmovsd  (%rsi,%rax,8), %xmm1
    vmovsd  (%rdx,%rax,8), %xmm2
    vfmadd231sd %xmm2, %xmm1, %xmm0
    incq    %rax
    jmp     .dp_loop
.dp_reduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

    .size dotprod, .-dotprod

    .section .rodata
    .align 8
cg_const_six:
    .double 6.0
