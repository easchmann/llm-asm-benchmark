/*
 * Conjugate Gradient for 3D 7-point Laplacian
 * double cg(long nx, long ny, long nz, long iters, const double *b, double *x, double *work)
 */
.section .text
.globl cg
.type cg, @function
cg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp                 /* Space for local variables */

    /* Load arguments into callee-saved registers (we save/restore them) */
    movq    %rdi, %r12                /* nx */
    movq    %rsi, %r13                /* ny */
    movq    %rdx, %r14                /* nz */
    movq    %rcx, %r15                /* iters */
    /* b in %r8, x in %r9 */
    movq    16(%rbp), %r10            /* work (7th argument) */

    /* Compute N = nx * ny * nz */
    movq    %r12, %rax
    mulq    %r13
    mulq    %r14
    movq    %rax, %rbx                /* RBX = N */

    /* Compute strides in elements */
    movq    %r13, %rax
    imulq   %r14, %rax
    movq    %rax, -8(%rbp)            /* stride_i */
    movq    %r14, -16(%rbp)           /* stride_j */

    /* Compute base pointers */
    movq    %rbx, %rax
    shlq    $3, %rax                  /* N*8 */
    movq    %r10, %r11                /* r_base = work */
    leaq    (%r10,%rax), %rdx         /* p_base */
    leaq    (%rdx,%rax), %rcx         /* Ap_base */
    movq    %rdx, -24(%rbp)
    movq    %rcx, -32(%rbp)

    /* ------------------------------------------------------------------ */
    /* Initial residual: r = b - A*x                                      */
    /* ------------------------------------------------------------------ */
    movq    %r9, %rsi                 /* src = x */
    movq    -32(%rbp), %rdi           /* dst = Ap_base */
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11
    call    .Lstencil
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8

    /* r = b - Ap */
    movq    %rbx, %rcx
    movq    %r8, %rsi
    movq    %r11, %rdi
    movq    -32(%rbp), %rax
    vxorpd  %ymm0, %ymm0, %ymm0
.Linit_sub_vec:
    cmpq    $4, %rcx
    jb      .Linit_sub_scalar
    vmovupd (%rsi), %ymm1
    vmovupd (%rax), %ymm2
    vsubpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi)
    addq    $32, %rsi
    addq    $32, %rax
    addq    $32, %rdi
    subq    $4, %rcx
    jmp     .Linit_sub_vec
.Linit_sub_scalar:
    testq   %rcx, %rcx
    jz      .Linit_sub_done
    movsd   (%rsi), %xmm1
    subsd   (%rax), %xmm1
    movsd   %xmm1, (%rdi)
    addq    $8, %rsi
    addq    $8, %rax
    addq    $8, %rdi
    decq    %rcx
    jmp     .Linit_sub_scalar
.Linit_sub_done:

    /* p = r */
    movq    %rbx, %rcx
    movq    %r11, %rsi
    movq    -24(%rbp), %rdi
    vxorpd  %ymm0, %ymm0, %ymm0
.Lcopy_r_p_vec:
    cmpq    $4, %rcx
    jb      .Lcopy_r_p_scalar
    vmovupd (%rsi), %ymm1
    vmovupd %ymm1, (%rdi)
    addq    $32, %rsi
    addq    $32, %rdi
    subq    $4, %rcx
    jmp     .Lcopy_r_p_vec
.Lcopy_r_p_scalar:
    testq   %rcx, %rcx
    jz      .Lcopy_r_p_done
    movsd   (%rsi), %xmm1
    movsd   %xmm1, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rcx
    jmp     .Lcopy_r_p_scalar
.Lcopy_r_p_done:

    /* rr = dot(r, r) */
    movq    %rbx, %rcx
    movq    %r11, %rsi
    movq    %r11, %rdi
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11
    call    .Ldot_product
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    movsd   %xmm0, %xmm6              /* XMM6 = rr */

    testq   %r15, %r15
    jz      .Lreturn_rr

    /* ------------------------------------------------------------------ */
    /* Main iteration loop                                                */
    /* ------------------------------------------------------------------ */
.Liter_loop:
    /* 1. Ap = A * p */
    movq    -24(%rbp), %rsi
    movq    -32(%rbp), %rdi
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11
    call    .Lstencil
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8

    /* 2. pAp = dot(p, Ap) */
    movq    %rbx, %rcx
    movq    -24(%rbp), %rsi
    movq    -32(%rbp), %rdi
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11
    call    .Ldot_product
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    movsd   %xmm0, %xmm7              /* pAp */

    /* 3. alpha = rr / pAp */
    movsd   %xmm6, %xmm0
    divsd   %xmm7, %xmm0
    movsd   %xmm0, %xmm7              /* alpha */

    /* 4. x += alpha * p */
    movq    %rbx, %rcx
    movq    -24(%rbp), %rsi
    movq    %r9, %rdi
    movsd   %xmm7, -40(%rbp)
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11
    call    .Laxpy
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8

    /* 5. r -= alpha * Ap */
    movq    %rbx, %rcx
    movq    -32(%rbp), %rsi
    movq    %r11, %rdi
    movsd   %xmm7, %xmm0
    mulsd   .LCneg1(%rip), %xmm0
    movsd   %xmm0, -40(%rbp)
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11
    call    .Laxpy
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8

    /* 6. rr_new = dot(r, r) */
    movq    %rbx, %rcx
    movq    %r11, %rsi
    movq    %r11, %rdi
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11
    call    .Ldot_product
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    movsd   %xmm0, %xmm8              /* rr_new */

    /* 7. beta = rr_new / rr */
    movsd   %xmm6, %xmm0
    divsd   %xmm0, %xmm8
    movsd   %xmm8, %xmm7              /* beta */

    /* 8. p = r + beta * p */
    movq    %rbx, %rcx
    movq    %r11, %rsi
    movq    -24(%rbp), %rdi
    movsd   %xmm7, -40(%rbp)
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11
    call    .Lscale_add
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8

    /* 9. rr = rr_new */
    movsd   %xmm8, %xmm6

    decq    %r15
    jnz     .Liter_loop

.Lreturn_rr:
    movsd   %xmm6, %xmm0

    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

/* ---------------------------------------------------------------------- */
/* Stencil multiplication: dst = A * src                                  */
/* Arguments: RSI=src, RDI=dst, uses R12=nx, R13=ny, R14=nz, RBX=N,     */
/*            -8(%rbp)=stride_i, -16(%rbp)=stride_j                       */
/* Clobbers: RAX, RCX, RDX, R8, R9, R10, R11, XMM0-XMM1                  */
/* ---------------------------------------------------------------------- */
.Lstencil:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    -8(%rbp), %r8             /* stride_i */
    movq    -16(%rbp), %r9            /* stride_j */

    xorq    %rax, %rax                /* i = 0 */
.Lstencil_i_loop:
    cmpq    %r12, %rax
    jge     .Lstencil_i_done

    movq    %rax, %r10
    imulq   %r8, %r10                 /* i * stride_i */

    xorq    %rcx, %rcx                /* j = 0 */
.Lstencil_j_loop:
    cmpq    %r13, %rcx
    jge     .Lstencil_j_done

    movq    %rcx, %r11
    imulq   %r9, %r11                 /* j * stride_j */
    addq    %r10, %r11                /* i*stride_i + j*stride_j */

    xorq    %rdx, %rdx                /* k = 0 */
.Lstencil_k_loop:
    cmpq    %r14, %rdx
    jge     .Lstencil_k_done

    movq    %r11, %rbx
    addq    %rdx, %rbx                /* linear index */

    vmovsd  (%rsi,%rbx,8), %xmm0
    vmulsd  .LCsix(%rip), %xmm0, %xmm0

    testq   %rax, %rax
    jz      .Lstencil_no_im1
    movq    %rbx, %r10
    subq    %r8, %r10
    vmovsd  (%rsi,%r10,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.Lstencil_no_im1:

    movq    %rax, %r10
    incq    %r10
    cmpq    %r12, %r10
    jge     .Lstencil_no_ip1
    movq    %rbx, %r10
    addq    %r8, %r10
    vmovsd  (%rsi,%r10,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.Lstencil_no_ip1:

    testq   %rcx, %rcx
    jz      .Lstencil_no_jm1
    movq    %rbx, %r10
    subq    %r9, %r10
    vmovsd  (%rsi,%r10,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.Lstencil_no_jm1:

    movq    %rcx, %r10
    incq    %r10
    cmpq    %r13, %r10
    jge     .Lstencil_no_jp1
    movq    %rbx, %r10
    addq    %r9, %r10
    vmovsd  (%rsi,%r10,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.Lstencil_no_jp1:

    testq   %rdx, %rdx
    jz      .Lstencil_no_km1
    vmovsd  -8(%rsi,%rbx,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.Lstencil_no_km1:

    movq    %rdx, %r10
    incq    %r10
    cmpq    %r14, %r10
    jge     .Lstencil_no_kp1
    vmovsd  8(%rsi,%rbx,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.Lstencil_no_kp1:

    vmovsd  %xmm0, (%rdi,%rbx,8)

    incq    %rdx
    jmp     .Lstencil_k_loop
.Lstencil_k_done:
    incq    %rcx
    jmp     .Lstencil_j_loop
.Lstencil_j_done:
    incq    %rax
    jmp     .Lstencil_i_loop
.Lstencil_i_done:

    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

/* ---------------------------------------------------------------------- */
/* Dot product: returns sum of (src1[i] * src2[i]) in XMM0                */
/* Arguments: RCX = count, RSI = src1, RDI = src2                         */
/* Fixed: horizontal add per chunk to handle remainder correctly          */
/* ---------------------------------------------------------------------- */
.Ldot_product:
    vxorpd  %xmm0, %xmm0, %xmm0       /* scalar accumulator */
.Ldot_vec:
    cmpq    $4, %rcx
    jb      .Ldot_scalar
    vmovupd (%rsi), %ymm1
    vmovupd (%rdi), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    /* horizontal add of ymm1 */
    vextractf128 $1, %ymm1, %xmm3
    vaddpd  %xmm3, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    addq    $32, %rsi
    addq    $32, %rdi
    subq    $4, %rcx
    jmp     .Ldot_vec
.Ldot_scalar:
    testq   %rcx, %rcx
    jz      .Ldot_done
    movsd   (%rsi), %xmm1
    mulsd   (%rdi), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rcx
    jmp     .Ldot_scalar
.Ldot_done:
    ret

/* ---------------------------------------------------------------------- */
/* AXPY: dst += alpha * src                                               */
/* Arguments: RCX = count, RSI = src, RDI = dst, alpha at -40(%rbp)       */
/* ---------------------------------------------------------------------- */
.Laxpy:
    movsd   -40(%rbp), %xmm0
    vbroadcastsd %xmm0, %ymm0
.Laxpy_vec:
    cmpq    $4, %rcx
    jb      .Laxpy_scalar
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%rdi), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi)
    addq    $32, %rsi
    addq    $32, %rdi
    subq    $4, %rcx
    jmp     .Laxpy_vec
.Laxpy_scalar:
    testq   %rcx, %rcx
    jz      .Laxpy_done
    movsd   (%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%rdi), %xmm1
    movsd   %xmm1, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rcx
    jmp     .Laxpy_scalar
.Laxpy_done:
    ret

/* ---------------------------------------------------------------------- */
/* Scale-add: dst = src1 + beta * dst                                     */
/* Arguments: RCX = count, RSI = src1, RDI = dst (in/out), beta at -40(%rbp) */
/* ---------------------------------------------------------------------- */
.Lscale_add:
    movsd   -40(%rbp), %xmm0
    vbroadcastsd %xmm0, %ymm0
.Lsa_vec:
    cmpq    $4, %rcx
    jb      .Lsa_scalar
    vmovupd (%rsi), %ymm1
    vmovupd (%rdi), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi)
    addq    $32, %rsi
    addq    $32, %rdi
    subq    $4, %rcx
    jmp     .Lsa_vec
.Lsa_scalar:
    testq   %rcx, %rcx
    jz      .Lsa_done
    movsd   (%rsi), %xmm1
    movsd   (%rdi), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rcx
    jmp     .Lsa_scalar
.Lsa_done:
    ret

/* Constants */
.section .rodata
.align 8
.LCsix:      .double 6.0
.LCneg1:     .double -1.0
.section .text
