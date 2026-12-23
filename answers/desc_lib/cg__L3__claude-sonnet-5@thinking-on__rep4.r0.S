/* x86-64 SysV implementation of:
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * work is split into three arrays of n = nx*ny*nz doubles:
 *   r  = work[0 .. n-1]
 *   p  = work[n .. 2n-1]
 *   Ap = work[2n .. 3n-1]
 *
 * Stack frame (pointed to by %rbp) layout, offsets in bytes:
 *   0   NX
 *   8   NY
 *   16  NZ
 *   24  N        (nx*ny*nz)
 *   32  ITERS
 *   40  BPTR     (b)
 *   48  XPTR     (x)
 *   56  RPTR     (r)
 *   64  PPTR     (p)
 *   72  APPTR    (Ap)
 *   80  RR       (current r.r, double)
 *   88  STRIDEI  (ny*nz)
 */

    .section .rodata
    .align 8
six_const:
    .double 6.0

    .section .text
    .globl cg
    .type cg, @function
cg:
    mov 8(%rsp), %r10        /* 7th argument: work, read before touching rsp */

    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $96, %rsp
    mov  %rsp, %rbp

    movq %rdi, 0(%rbp)        /* NX */
    movq %rsi, 8(%rbp)        /* NY */
    movq %rdx, 16(%rbp)       /* NZ */
    movq %rcx, 32(%rbp)       /* ITERS */
    movq %r8,  40(%rbp)       /* BPTR */
    movq %r9,  48(%rbp)       /* XPTR */

    /* n = nx*ny*nz */
    mov %rdi, %rax
    imul %rsi, %rax
    imul %rdx, %rax
    mov %rax, 24(%rbp)        /* N */

    /* stride_i = ny*nz */
    mov %rsi, %rbx
    imul %rdx, %rbx
    mov %rbx, 88(%rbp)        /* STRIDEI */

    /* set up r/p/ap pointers into work (rax still holds n) */
    mov %r10, 56(%rbp)        /* RPTR = work */
    lea (%r10,%rax,8), %rcx   /* PPTR = work + n */
    mov %rcx, 64(%rbp)
    lea (%rcx,%rax,8), %rdx   /* APPTR = PPTR + n */
    mov %rdx, 72(%rbp)

    /* Step 1: Ap = A * x */
    movq 48(%rbp), %rdi
    movq 72(%rbp), %rsi
    call .Lapply_A

    /* Step 2: r = b - Ap */
    movq 24(%rbp), %rcx
    xor %rax, %rax
    movq 40(%rbp), %r8
    movq 72(%rbp), %r9
    movq 56(%rbp), %r10
.Linit_loop:
    cmp %rcx, %rax
    jge .Linit_done
    movsd (%r8,%rax,8), %xmm0
    movsd (%r9,%rax,8), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, (%r10,%rax,8)
    inc %rax
    jmp .Linit_loop
.Linit_done:

    /* Step 3: p = r */
    movq 24(%rbp), %rcx
    xor %rax, %rax
    movq 56(%rbp), %r8
    movq 64(%rbp), %r9
.Lcopy_loop:
    cmp %rcx, %rax
    jge .Lcopy_done
    movsd (%r8,%rax,8), %xmm0
    movsd %xmm0, (%r9,%rax,8)
    inc %rax
    jmp .Lcopy_loop
.Lcopy_done:

    /* Step 4: rr = dot(r,r) */
    movq 56(%rbp), %rdi
    movq 56(%rbp), %rsi
    call .Ldot_product
    movsd %xmm0, 80(%rbp)

    movq 32(%rbp), %r15       /* loop counter: iters, r15 is never
                                  touched by the helper routines */
.Lmain_loop:
    test %r15, %r15
    jz .Lmain_done

    /* Ap = A * p */
    movq 64(%rbp), %rdi
    movq 72(%rbp), %rsi
    call .Lapply_A

    /* pAp = dot(p, Ap) */
    movq 64(%rbp), %rdi
    movq 72(%rbp), %rsi
    call .Ldot_product
    movsd %xmm0, %xmm4        /* pAp */

    /* alpha = rr / pAp */
    movsd 80(%rbp), %xmm0
    divsd %xmm4, %xmm0
    movsd %xmm0, %xmm5        /* alpha */

    /* x += alpha * p */
    movq 48(%rbp), %rdi
    movq 64(%rbp), %rsi
    movsd %xmm5, %xmm0
    call .Laxpy_add

    /* r -= alpha * Ap */
    movq 56(%rbp), %rdi
    movq 72(%rbp), %rsi
    movsd %xmm5, %xmm0
    call .Laxpy_sub

    /* new_rr = dot(r,r) */
    movq 56(%rbp), %rdi
    movq 56(%rbp), %rsi
    call .Ldot_product
    movsd %xmm0, %xmm6        /* new_rr */

    /* beta = new_rr / rr */
    movsd 80(%rbp), %xmm1
    movsd %xmm6, %xmm0
    divsd %xmm1, %xmm0        /* beta */

    /* p = r + beta * p */
    movq 64(%rbp), %rdi
    movq 56(%rbp), %rsi
    call .Lupdate_p

    /* rr = new_rr */
    movsd %xmm6, 80(%rbp)

    dec %r15
    jmp .Lmain_loop
.Lmain_done:

    movsd 80(%rbp), %xmm0     /* return value */

    mov %rbp, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

/* ---- helper: apply_A ----
 * rdi = src pointer, rsi = dst pointer
 * dst[idx] = 6*src[idx] - (sum of in-range 6-neighbors of src)
 * clobbers: rax,rbx,rcx,r8,r9,r10,r11,r12,r14, xmm0,xmm1,xmm2
 */
.Lapply_A:
    mov 0(%rbp), %rax        /* nx */
    mov 8(%rbp), %rbx        /* ny */
    mov 16(%rbp), %rcx       /* nz */
    mov 88(%rbp), %r12       /* stride_i = ny*nz */
    xor %r8, %r8
    xor %r11, %r11
.Lapply_i:
    cmp %rax, %r8
    jge .Lapply_done
    xor %r9, %r9
.Lapply_j:
    cmp %rbx, %r9
    jge .Lapply_i_end
    xor %r10, %r10
.Lapply_k:
    cmp %rcx, %r10
    jge .Lapply_j_end

    movsd six_const(%rip), %xmm0
    movsd (%rdi,%r11,8), %xmm1
    mulsd %xmm1, %xmm0

    test %r8, %r8
    jz .Lno_up
    mov %r11, %r14
    sub %r12, %r14
    movsd (%rdi,%r14,8), %xmm2
    subsd %xmm2, %xmm0
.Lno_up:
    lea 1(%r8), %r14
    cmp %rax, %r14
    jge .Lno_down
    mov %r11, %r14
    add %r12, %r14
    movsd (%rdi,%r14,8), %xmm2
    subsd %xmm2, %xmm0
.Lno_down:
    test %r9, %r9
    jz .Lno_left
    mov %r11, %r14
    sub %rcx, %r14
    movsd (%rdi,%r14,8), %xmm2
    subsd %xmm2, %xmm0
.Lno_left:
    lea 1(%r9), %r14
    cmp %rbx, %r14
    jge .Lno_right
    mov %r11, %r14
    add %rcx, %r14
    movsd (%rdi,%r14,8), %xmm2
    subsd %xmm2, %xmm0
.Lno_right:
    test %r10, %r10
    jz .Lno_back
    lea -1(%r11), %r14
    movsd (%rdi,%r14,8), %xmm2
    subsd %xmm2, %xmm0
.Lno_back:
    lea 1(%r10), %r14
    cmp %rcx, %r14
    jge .Lno_front
    lea 1(%r11), %r14
    movsd (%rdi,%r14,8), %xmm2
    subsd %xmm2, %xmm0
.Lno_front:

    movsd %xmm0, (%rsi,%r11,8)

    inc %r10
    inc %r11
    jmp .Lapply_k
.Lapply_j_end:
    inc %r9
    jmp .Lapply_j
.Lapply_i_end:
    inc %r8
    jmp .Lapply_i
.Lapply_done:
    ret

/* ---- helper: dot_product ----
 * rdi = u, rsi = v, result = sum u[i]*v[i] in xmm0
 * clobbers: rax,rcx, xmm0,xmm1,xmm2
 */
.Ldot_product:
    mov 24(%rbp), %rcx
    xorpd %xmm0, %xmm0
    xor %rax, %rax
.Ldot_loop:
    cmp %rcx, %rax
    jge .Ldot_done
    movsd (%rdi,%rax,8), %xmm1
    movsd (%rsi,%rax,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    jmp .Ldot_loop
.Ldot_done:
    ret

/* ---- helper: axpy_add ----
 * dst[i] += alpha*src[i];  rdi=dst, rsi=src, xmm0=alpha
 * clobbers: rax,rcx, xmm1,xmm2
 */
.Laxpy_add:
    mov 24(%rbp), %rcx
    xor %rax, %rax
.Laxpy_add_loop:
    cmp %rcx, %rax
    jge .Laxpy_add_done
    movsd (%rsi,%rax,8), %xmm1
    mulsd %xmm0, %xmm1
    movsd (%rdi,%rax,8), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rdi,%rax,8)
    inc %rax
    jmp .Laxpy_add_loop
.Laxpy_add_done:
    ret

/* ---- helper: axpy_sub ----
 * dst[i] -= alpha*src[i];  rdi=dst, rsi=src, xmm0=alpha
 * clobbers: rax,rcx, xmm1,xmm2
 */
.Laxpy_sub:
    mov 24(%rbp), %rcx
    xor %rax, %rax
.Laxpy_sub_loop:
    cmp %rcx, %rax
    jge .Laxpy_sub_done
    movsd (%rsi,%rax,8), %xmm1
    mulsd %xmm0, %xmm1
    movsd (%rdi,%rax,8), %xmm2
    subsd %xmm1, %xmm2
    movsd %xmm2, (%rdi,%rax,8)
    inc %rax
    jmp .Laxpy_sub_loop
.Laxpy_sub_done:
    ret

/* ---- helper: update_p ----
 * p[i] = r[i] + beta*p[i];  rdi=p, rsi=r, xmm0=beta
 * clobbers: rax,rcx, xmm1,xmm2
 */
.Lupdate_p:
    mov 24(%rbp), %rcx
    xor %rax, %rax
.Lupdatep_loop:
    cmp %rcx, %rax
    jge .Lupdatep_done
    movsd (%rdi,%rax,8), %xmm1
    mulsd %xmm0, %xmm1
    movsd (%rsi,%rax,8), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rdi,%rax,8)
    inc %rax
    jmp .Lupdatep_loop
.Lupdatep_done:
    ret

    .size cg, .-cg
