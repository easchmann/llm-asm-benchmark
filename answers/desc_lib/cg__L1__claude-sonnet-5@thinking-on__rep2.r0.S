/* x86-64 AT&T syntax implementation of the conjugate-gradient routine
 * described in the problem statement.
 *
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * Calling convention of internal helper labels is private to this file;
 * none of them call any external function.
 */

    .section .rodata
    .align 8
six_const:
    .double 6.0

    .text
    .globl cg
    .type cg, @function

/* ---------------------------------------------------------------------
 * Stack frame (relative to %rbp, 128 bytes, fully used):
 *   0   nx
 *   8   ny
 *  16   nz
 *  24   iters (remaining)
 *  32   b
 *  40   x
 *  48   n (= nx*ny*nz)
 *  56   r_ptr  (work + 0*n)
 *  64   p_ptr  (work + 1*n)
 *  72   q_ptr  (work + 2*n)
 *  80   rr
 *  88   strideI_bytes (= ny*nz*8)
 *  96   strideJ_bytes (= nz*8)
 * 104   work (temp, original pointer)
 * 112   temp (pq / rr_new)
 * 120   temp (alpha)
 * --------------------------------------------------------------------- */

cg:
    movq 8(%rsp), %rax          /* 7th argument: work, before any pushes */
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp
    subq $128, %rsp
    movq %rsp, %rbp

    movq %rax, 104(%rbp)        /* work */
    movq %rdi, 0(%rbp)          /* nx */
    movq %rsi, 8(%rbp)          /* ny */
    movq %rdx, 16(%rbp)         /* nz */
    movq %rcx, 24(%rbp)         /* iters */
    movq %r8,  32(%rbp)         /* b */
    movq %r9,  40(%rbp)         /* x */

    /* n = nx*ny*nz */
    movq 0(%rbp), %rax
    imulq 8(%rbp), %rax
    imulq 16(%rbp), %rax
    movq %rax, 48(%rbp)

    /* strideJ_bytes = nz*8 */
    movq 16(%rbp), %rax
    shlq $3, %rax
    movq %rax, 96(%rbp)

    /* strideI_bytes = ny*nz*8 */
    movq 8(%rbp), %rax
    imulq 16(%rbp), %rax
    shlq $3, %rax
    movq %rax, 88(%rbp)

    /* r_ptr, p_ptr, q_ptr from work */
    movq 104(%rbp), %rax
    movq %rax, 56(%rbp)
    movq 48(%rbp), %rcx
    leaq (%rax,%rcx,8), %rax
    movq %rax, 64(%rbp)
    leaq (%rax,%rcx,8), %rax
    movq %rax, 72(%rbp)

    /* r = A(x) */
    movq 40(%rbp), %rdi
    movq 56(%rbp), %rsi
    call apply_A

    /* r = b - r */
    movq 32(%rbp), %rdi
    movq 56(%rbp), %rsi
    movq 48(%rbp), %rdx
    call rev_sub

    /* p = r */
    movq 64(%rbp), %rdi
    movq 56(%rbp), %rsi
    movq 48(%rbp), %rdx
    call copy_vec

    /* rr = dot(r,r) */
    movq 56(%rbp), %rdi
    movq 56(%rbp), %rsi
    movq 48(%rbp), %rdx
    call dot_prod
    movsd %xmm0, 80(%rbp)

main_loop:
    movq 24(%rbp), %rax
    cmpq $0, %rax
    jle main_loop_end

    /* q = A(p) */
    movq 64(%rbp), %rdi
    movq 72(%rbp), %rsi
    call apply_A

    /* pq = dot(p,q) */
    movq 64(%rbp), %rdi
    movq 72(%rbp), %rsi
    movq 48(%rbp), %rdx
    call dot_prod
    movsd %xmm0, 112(%rbp)

    /* alpha = rr / pq */
    movsd 80(%rbp), %xmm0
    movsd 112(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 120(%rbp)

    /* x += alpha*p */
    movq 40(%rbp), %rdi
    movq 64(%rbp), %rsi
    movq 48(%rbp), %rdx
    movsd 120(%rbp), %xmm0
    call axpy_add

    /* r -= alpha*q */
    movsd 120(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    subsd %xmm0, %xmm1          /* xmm1 = -alpha */
    movq 56(%rbp), %rdi
    movq 72(%rbp), %rsi
    movq 48(%rbp), %rdx
    movsd %xmm1, %xmm0
    call axpy_add

    /* rr_new = dot(r,r) */
    movq 56(%rbp), %rdi
    movq 56(%rbp), %rsi
    movq 48(%rbp), %rdx
    call dot_prod
    movsd %xmm0, 112(%rbp)

    /* beta = rr_new / rr */
    movsd 112(%rbp), %xmm0
    movsd 80(%rbp), %xmm1
    divsd %xmm1, %xmm0

    /* p = beta*p + r */
    movq 64(%rbp), %rdi
    movq 56(%rbp), %rsi
    movq 48(%rbp), %rdx
    call scale_add

    /* rr = rr_new */
    movsd 112(%rbp), %xmm0
    movsd %xmm0, 80(%rbp)

    /* iters-- */
    movq 24(%rbp), %rax
    decq %rax
    movq %rax, 24(%rbp)

    jmp main_loop

main_loop_end:
    movsd 80(%rbp), %xmm0

    addq $128, %rsp
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

/* ---------------------------------------------------------------------
 * apply_A: dst = A(src)
 *   %rdi = src pointer, %rsi = dst pointer
 *   reads nx,ny,nz,strideI_bytes,strideJ_bytes from the frame at %rbp
 *   clobbers: rax,rcx,rdx,r8,r9,r10,r11,r12,r13,r14,r15,xmm0,xmm1,rdi,rsi
 * --------------------------------------------------------------------- */
apply_A:
    movq 0(%rbp), %r8           /* nx */
    movq 8(%rbp), %r9            /* ny */
    movq 16(%rbp), %r10          /* nz */
    movq 88(%rbp), %r11          /* strideI_bytes */
    movq 96(%rbp), %r12          /* strideJ_bytes */
    movq %r11, %r15
    negq %r15                    /* -strideI_bytes */
    movq %r12, %r14
    negq %r14                    /* -strideJ_bytes */

    xorq %rax, %rax              /* i = 0 */
iloop:
    xorq %rcx, %rcx              /* j = 0 */
jloop:
    xorq %rdx, %rdx              /* k = 0 */
kloop:
    movsd (%rdi), %xmm0
    mulsd six_const(%rip), %xmm0

    testq %rdx, %rdx
    jz kneg_done
    movsd -8(%rdi), %xmm1
    subsd %xmm1, %xmm0
kneg_done:
    leaq 1(%rdx), %r13
    cmpq %r10, %r13
    jge kpos_done
    movsd 8(%rdi), %xmm1
    subsd %xmm1, %xmm0
kpos_done:
    testq %rcx, %rcx
    jz jneg_done
    movsd (%rdi,%r14,1), %xmm1
    subsd %xmm1, %xmm0
jneg_done:
    leaq 1(%rcx), %r13
    cmpq %r9, %r13
    jge jpos_done
    movsd (%rdi,%r12,1), %xmm1
    subsd %xmm1, %xmm0
jpos_done:
    testq %rax, %rax
    jz ineg_done
    movsd (%rdi,%r15,1), %xmm1
    subsd %xmm1, %xmm0
ineg_done:
    leaq 1(%rax), %r13
    cmpq %r8, %r13
    jge ipos_done
    movsd (%rdi,%r11,1), %xmm1
    subsd %xmm1, %xmm0
ipos_done:
    movsd %xmm0, (%rsi)

    addq $8, %rdi
    addq $8, %rsi
    incq %rdx
    cmpq %r10, %rdx
    jl kloop

    incq %rcx
    cmpq %r9, %rcx
    jl jloop

    incq %rax
    cmpq %r8, %rax
    jl iloop

    ret

/* dot_prod: %rdi=u, %rsi=v, %rdx=n -> %xmm0 = sum(u[t]*v[t]) */
dot_prod:
    xorpd %xmm0, %xmm0
    xorq %rcx, %rcx
1:
    cmpq %rdx, %rcx
    jge 2f
    movsd (%rdi,%rcx,8), %xmm1
    mulsd (%rsi,%rcx,8), %xmm1
    addsd %xmm1, %xmm0
    incq %rcx
    jmp 1b
2:
    ret

/* copy_vec: %rdi=dst, %rsi=src, %rdx=n -> dst[t] = src[t] */
copy_vec:
    xorq %rcx, %rcx
1:
    cmpq %rdx, %rcx
    jge 2f
    movsd (%rsi,%rcx,8), %xmm0
    movsd %xmm0, (%rdi,%rcx,8)
    incq %rcx
    jmp 1b
2:
    ret

/* rev_sub: %rdi=b, %rsi=r, %rdx=n -> r[t] = b[t] - r[t] */
rev_sub:
    xorq %rcx, %rcx
1:
    cmpq %rdx, %rcx
    jge 2f
    movsd (%rdi,%rcx,8), %xmm0
    subsd (%rsi,%rcx,8), %xmm0
    movsd %xmm0, (%rsi,%rcx,8)
    incq %rcx
    jmp 1b
2:
    ret

/* axpy_add: %rdi=dst, %rsi=src, %rdx=n, %xmm0=scalar
 *   dst[t] += scalar*src[t]
 */
axpy_add:
    xorq %rcx, %rcx
1:
    cmpq %rdx, %rcx
    jge 2f
    movsd (%rsi,%rcx,8), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%rdi,%rcx,8), %xmm1
    movsd %xmm1, (%rdi,%rcx,8)
    incq %rcx
    jmp 1b
2:
    ret

/* scale_add: %rdi=dst, %rsi=src, %rdx=n, %xmm0=scalar
 *   dst[t] = scalar*dst[t] + src[t]
 */
scale_add:
    xorq %rcx, %rcx
1:
    cmpq %rdx, %rcx
    jge 2f
    movsd (%rdi,%rcx,8), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%rsi,%rcx,8), %xmm1
    movsd %xmm1, (%rdi,%rcx,8)
    incq %rcx
    jmp 1b
2:
    ret

    .size cg, .-cg
