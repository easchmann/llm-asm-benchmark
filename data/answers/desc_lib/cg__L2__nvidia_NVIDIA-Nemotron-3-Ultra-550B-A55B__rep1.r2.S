.code64
.section .rodata
.align 32
six: .double 6.0

.section .text
.align 16
.type laplacian, @function
laplacian:
    /* Inputs: rdi=src, rsi=dst, rdx=nx, rcx=ny, r8=nz */
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdx, %rbx        /* nx */
    movq %rcx, %rbp        /* ny */
    movq %r8,  %r12        /* nz */

    /* stride_i = ny * nz */
    movq %rbp, %rax
    imulq %r12, %rax
    movq %rax, %r13        /* stride_i */
    movq %r12, %r14        /* stride_j = nz */

    /* precompute strides * 8 */
    leaq (%r13,%r13,7), %r8   /* stride_i * 8 */
    leaq (%r14,%r14,7), %r9   /* stride_j * 8 */

    xorq %r15, %r15        /* i = 0 */
lap_i_loop:
    cmpq %rbx, %r15
    jge lap_i_end

    xorq %r11, %r11        /* j = 0 */
lap_j_loop:
    cmpq %rbp, %r11
    jge lap_j_end

    /* base_ptr = src + (i*stride_i + j*stride_j)*8 */
    movq %r15, %rax
    imulq %r13, %rax       /* i*stride_i */
    movq %r11, %rdx
    imulq %r14, %rdx       /* j*stride_j */
    addq %rdx, %rax
    leaq (%rdi,%rax,8), %r10   /* base_ptr for src */
    leaq (%rsi,%rax,8), %r13   /* base_ptr for dst (reuse r13) */

    xorq %rcx, %rcx        /* k = 0 */
lap_k_loop:
    cmpq %r12, %rcx
    jge lap_k_end

    /* center = base_ptr + k*8 */
    leaq (%r10,%rcx,8), %rax
    leaq (%r13,%rcx,8), %rdx   /* dst address */

    movsd (%rax), %xmm0
    mulsd six(%rip), %xmm0     /* 6 * center */

    /* i-1 */
    testq %r15, %r15
    jz lap_no_im1
    movsd -8(%rax,%r8), %xmm1  /* center - stride_i*8 */
    subsd %xmm1, %xmm0
lap_no_im1:

    /* i+1 */
    movq %rbx, %rax
    decq %rax
    cmpq %r15, %rax
    jle lap_no_ip1
    movsd 8(%rax,%r8), %xmm1   /* center + stride_i*8 */
    subsd %xmm1, %xmm0
lap_no_ip1:

    /* j-1 */
    testq %r11, %r11
    jz lap_no_jm1
    movsd -8(%rax,%r9), %xmm1  /* center - stride_j*8 */
    subsd %xmm1, %xmm0
lap_no_jm1:

    /* j+1 */
    movq %rbp, %rax
    decq %rax
    cmpq %r11, %rax
    jle lap_no_jp1
    movsd 8(%rax,%r9), %xmm1   /* center + stride_j*8 */
    subsd %xmm1, %xmm0
lap_no_jp1:

    /* k-1 */
    testq %rcx, %rcx
    jz lap_no_km1
    movsd -8(%rax), %xmm1
    subsd %xmm1, %xmm0
lap_no_km1:

    /* k+1 */
    movq %r12, %rax
    decq %rax
    cmpq %rcx, %rax
    jle lap_no_kp1
    movsd 8(%rax), %xmm1
    subsd %xmm1, %xmm0
lap_no_kp1:

    movsd %xmm0, (%rdx)
    incq %rcx
    jmp lap_k_loop

lap_k_end:
    incq %r11
    jmp lap_j_loop

lap_j_end:
    incq %r15
    jmp lap_i_loop

lap_i_end:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.align 16
.type vec_sub, @function
vec_sub:
    /* rdi=dest, rsi=src1, rdx=src2, rcx=n */
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rcx, %rbx
    xorq %r12, %r12
    shrq $2, %rbx
    jz vec_sub_scalar

vec_sub_vec_loop:
    vmovupd (%rsi,%r12,8), %ymm0
    vmovupd (%rdx,%r12,8), %ymm1
    vsubpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%r12,8)
    addq $4, %r12
    decq %rbx
    jnz vec_sub_vec_loop

vec_sub_scalar:
    movq %rcx, %rbx
    andq $3, %rbx
    jz vec_sub_end
    leaq (%r12,%r12,1), %r13  /* r13 = r12*2? wait, we need byte offset: r12*8. Better: leaq (%r12,8), %r13? Actually r12 is element index. So offset = r12*8. */
    leaq (%r12,%r12,1), %r13  /* r13 = r12*2? No, we want r12*8. Use leaq (%r12,%r12,1), %r13 then shift? Simpler: leaq (%r12,8), %r13 is not valid. Use leaq 0(%r12,8), %r13? Actually we can just compute offset in loop. */
    movq %r12, %r13
    shlq $3, %r13
vec_sub_scalar_loop:
    movsd (%rsi,%r13), %xmm0
    subsd (%rdx,%r13), %xmm0
    movsd %xmm0, (%rdi,%r13)
    addq $8, %r13
    decq %rbx
    jnz vec_sub_scalar_loop

vec_sub_end:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.align 16
.type vec_copy, @function
vec_copy:
    /* rdi=dest, rsi=src, rdx=n */
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdx, %rbx
    xorq %r12, %r12
    shrq $2, %rbx
    jz vec_copy_scalar

vec_copy_vec_loop:
    vmovupd (%rsi,%r12,8), %ymm0
    vmovupd %ymm0, (%rdi,%r12,8)
    addq $4, %r12
    decq %rbx
    jnz vec_copy_vec_loop

vec_copy_scalar:
    movq %rdx, %rbx
    andq $3, %rbx
    jz vec_copy_end
    movq %r12, %r13
    shlq $3, %r13
vec_copy_scalar_loop:
    movsd (%rsi,%r13), %xmm0
    movsd %xmm0, (%rdi,%r13)
    addq $8, %r13
    decq %rbx
    jnz vec_copy_scalar_loop

vec_copy_end:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.align 16
.type dot, @function
dot:
    /* rdi=vec1, rsi=vec2, rdx=n -> returns sum in xmm0 */
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    vxorpd %ymm4, %ymm4, %ymm4
    movq %rdx, %rbx
    xorq %r12, %r12
    shrq $2, %rbx
    jz dot_scalar

dot_vec_loop:
    vmovupd (%rdi,%r12,8), %ymm0
    vmovupd (%rsi,%r12,8), %ymm1
    vmulpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm0, %ymm4, %ymm4
    addq $4, %r12
    decq %rbx
    jnz dot_vec_loop

dot_scalar:
    vextractf128 $1, %ymm4, %xmm0
    vaddpd %xmm0, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4

    movq %rdx, %rbx
    andq $3, %rbx
    jz dot_end
    movq %r12, %r13
    shlq $3, %r13
dot_scalar_loop:
    movsd (%rdi,%r13), %xmm0
    mulsd (%rsi,%r13), %xmm0
    addsd %xmm0, %xmm4
    addq $8, %r13
    decq %rbx
    jnz dot_scalar_loop

dot_end:
    vmovapd %xmm4, %xmm0
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.align 16
.type axpy, @function
axpy:
    /* rdi=y, rsi=x, rdx=n, xmm0=alpha */
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    vbroadcastsd %xmm0, %ymm0
    movq %rdx, %rbx
    xorq %r12, %r12
    shrq $2, %rbx
    jz axpy_scalar

axpy_vec_loop:
    vmovupd (%rsi,%r12,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%rdi,%r12,8), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi,%r12,8)
    addq $4, %r12
    decq %rbx
    jnz axpy_vec_loop

axpy_scalar:
    movq %rdx, %rbx
    andq $3, %rbx
    jz axpy_end
    movq %r12, %r13
    shlq $3, %r13
axpy_scalar_loop:
    movsd (%rsi,%r13), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%rdi,%r13), %xmm1
    movsd %xmm1, (%rdi,%r13)
    addq $8, %r13
    decq %rbx
    jnz axpy_scalar_loop

axpy_end:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.align 16
.type vec_r_beta_p, @function
vec_r_beta_p:
    /* rdi=p (dest and src2), rsi=r (src1), rdx=n, xmm0=beta */
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    vbroadcastsd %xmm0, %ymm0
    movq %rdx, %rbx
    xorq %r12, %r12
    shrq $2, %rbx
    jz vec_rbp_scalar

vec_rbp_vec_loop:
    vmovupd (%rsi,%r12,8), %ymm1   /* r */
    vmovupd (%rdi,%r12,8), %ymm2   /* p */
    vmulpd %ymm0, %ymm2, %ymm2     /* beta * p */
    vaddpd %ymm1, %ymm2, %ymm2     /* r + beta*p */
    vmovupd %ymm2, (%rdi,%r12,8)
    addq $4, %r12
    decq %rbx
    jnz vec_rbp_vec_loop

vec_rbp_scalar:
    movq %rdx, %rbx
    andq $3, %rbx
    jz vec_rbp_end
    movq %r12, %r13
    shlq $3, %r13
vec_rbp_scalar_loop:
    movsd (%rsi,%r13), %xmm1   /* r */
    movsd (%rdi,%r13), %xmm2   /* p */
    mulsd %xmm0, %xmm2         /* beta * p */
    addsd %xmm1, %xmm2         /* r + beta*p */
    movsd %xmm2, (%rdi,%r13)
    addq $8, %r13
    decq %rbx
    jnz vec_rbp_scalar_loop

vec_rbp_end:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.align 16
.globl cg
.type cg, @function
cg:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $40, %rsp          /* stack slots for scalars */
    movq %rsp, %rbp         /* rbp points to scalar slots */
    /* offsets: [rbp] = rTr_old, [rbp+8] = pAp, [rbp+16] = alpha, [rbp+24] = rTr_new, [rbp+32] = beta */

    movq %rdi, %rbx        /* nx */
    movq %rsi, %rbp        /* ny */
    movq %rdx, %r12        /* nz */
    movq %rcx, %r13        /* iters */
    movq %r8,  %r14        /* b */
    movq %r9,  %r15        /* x */
    /* work is 7th argument on stack */
    movq 96(%rsp), %r10    /* work */

    /* n = nx*ny*nz */
    movq %rbx, %rax
    imulq %rbp, %rax
    imulq %r12, %rax
    movq %rax, %r11        /* n */

    /* pointers */
    movq %r10, %r8                /* r = work */
    leaq (%r10,%rax,8), %r9       /* p = work + n*8 */
    leaq (%r10,%rax,16), %r10     /* Ap = work + 2*n*8 */

    /* Initial residual: r = b - A*x */
    pushq %r8
    pushq %r9
    pushq %r10
    pushq %r11
    pushq %r13
    movq %r15, %rdi        /* src = x */
    movq %r10, %rsi        /* dst = Ap */
    movq %rbx, %rdx
    movq %rbp, %rcx
    movq %r12, %r8
    call laplacian
    popq %r13
    popq %r11
    popq %r10
    popq %r9
    popq %r8

    /* r = b - Ap */
    pushq %r8
    pushq %r9
    pushq %r10
    pushq %r11
    pushq %r13
    movq %r8, %rdi         /* dest = r */
    movq %r14, %rsi        /* src1 = b */
    movq %r10, %rdx        /* src2 = Ap */
    movq %r11, %rcx        /* n */
    call vec_sub
    popq %r13
    popq %r11
    popq %r10
    popq %r9
    popq %r8

    /* p = r */
    pushq %r8
    pushq %r9
    pushq %r10
    pushq %r11
    pushq %r13
    movq %r9, %rdi         /* dest = p */
    movq %r8, %rsi         /* src = r */
    movq %r11, %rdx        /* n */
    call vec_copy
    popq %r13
    popq %r11
    popq %r10
    popq %r9
    popq %r8

    /* rTr = dot(r, r) */
    pushq %r8
    pushq %r9
    pushq %r10
    pushq %r11
    pushq %r13
    movq %r8, %rdi
    movq %r8, %rsi
    movq %r11, %rdx
    call dot
    movsd %xmm0, (%rbp)    /* rTr_old */
    popq %r13
    popq %r11
    popq %r10
    popq %r9
    popq %r8

    /* Main iteration loop */
    testq %r13, %r13
    jz cg_end

cg_loop:
    /* Ap = A * p */
    pushq %r8
    pushq %r9
    pushq %r10
    pushq %r11
    pushq %r13
    movq %r9, %rdi         /* src = p */
    movq %r10, %rsi        /* dst = Ap */
    movq %rbx, %rdx
    movq %rbp, %rcx
    movq %r12, %r8
    call laplacian
    popq %r13
    popq %r11
    popq %r10
    popq %r9
    popq %r8

    /* pAp = dot(p, Ap) */
    pushq %r8
    pushq %r9
    pushq %r10
    pushq %r11
    pushq %r13
    movq %r9, %rdi
    movq %r10, %rsi
    movq %r11, %rdx
    call dot
    movsd %xmm0, 8(%rbp)   /* pAp */
    popq %r13
    popq %r11
    popq %r10
    popq %r9
    popq %r8

    /* alpha = rTr_old / pAp */
    movsd (%rbp), %xmm0
    divsd 8(%rbp), %xmm0
    movsd %xmm0, 16(%rbp)  /* alpha */

    /* x = x + alpha * p */
    pushq %r8
    pushq %r9
    pushq %r10
    pushq %r11
    pushq %r13
    movq %r15, %rdi        /* x */
    movq %r9, %rsi         /* p */
    movq %r11, %rdx
    movsd 16(%rbp), %xmm0
    call axpy
    popq %r13
    popq %r11
    popq %r10
    popq %r9
    popq %r8

    /* r = r - alpha * Ap */
    pushq %r8
    pushq %r9
    pushq %r10
    pushq %r11
    pushq %r13
    movq %r8, %rdi         /* r */
    movq %r10, %rsi        /* Ap */
    movq %r11, %rdx
    movsd 16(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    subsd %xmm0, %xmm1     /* xmm1 = -alpha */
    movapd %xmm1, %xmm0
    call axpy
    popq %r13
    popq %r11
    popq %r10
    popq %r9
    popq %r8

    /* rTr_new = dot(r, r) */
    pushq %r8
    pushq %r9
    pushq %r10
    pushq %r11
    pushq %r13
    movq %r8, %rdi
    movq %r8, %rsi
    movq %r11, %rdx
    call dot
    movsd %xmm0, 24(%rbp)  /* rTr_new */
    popq %r13
    popq %r11
    popq %r10
    popq %r9
    popq %r8

    /* beta = rTr_new / rTr_old */
    movsd 24(%rbp), %xmm0
    divsd (%rbp), %xmm0
    movsd %xmm0, 32(%rbp)  /* beta */

    /* p = r + beta * p */
    pushq %r8
    pushq %r9
    pushq %r10
    pushq %r11
    pushq %r13
    movq %r9, %rdi         /* p */
    movq %r8, %rsi         /* r */
    movq %r11, %rdx
    movsd 32(%rbp), %xmm0
    call vec_r_beta_p
    popq %r13
    popq %r11
    popq %r10
    popq %r9
    popq %r8

    /* rTr_old = rTr_new */
    movsd 24(%rbp), %xmm0
    movsd %xmm0, (%rbp)

    decq %r13
    jnz cg_loop

cg_end:
    /* return rTr_old in xmm0 */
    movsd (%rbp), %xmm0

    addq $40, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size cg, .-cg
