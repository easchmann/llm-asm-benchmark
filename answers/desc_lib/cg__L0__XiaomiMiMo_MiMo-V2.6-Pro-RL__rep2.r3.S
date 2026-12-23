/*
 * x86-64 GNU assembler, AT&T syntax, System V AMD64 ABI, Linux.
 *
 *   double cg(long nx, long ny, long nz, long iters,
 *             const double *b, double *x, double *work);
 *
 * b and x hold nx*ny*nz doubles; point (i,j,k) is at index
 * (i*ny + j)*nz + k.  work holds 3*nx*ny*nz scratch doubles:
 * r = work, p = work + n, q = work + 2*n, with n = nx*ny*nz.
 * No function outside this file is called.
 */

    .text

/* =============================================================
 * static double dot(long n, const double *a, const double *b)
 *   rdi = n, rsi = a, rdx = b
 * returns sum in xmm0, accumulated in strictly ascending index
 * order (same rounding order as the C reference).
 * clobbers: rcx, xmm0, xmm1, xmm2
 * =============================================================
 */
    .p2align 4
.Ldot:
    xorps %xmm0, %xmm0
    xorq  %rcx, %rcx
    testq %rdi, %rdi
    jle   .Ldot_done
.Ldot_loop:
    movsd (%rsi,%rcx,8), %xmm1
    movsd (%rdx,%rcx,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq  %rcx
    cmpq  %rdi, %rcx
    jl    .Ldot_loop
.Ldot_done:
    ret


/* =============================================================
 * static void apply(long nx, long ny, long nz,
 *                   const double *u, double *v)
 *   rdi = nx, rsi = ny, rdx = nz, rcx = u, r8 = v
 * Direct transcription of the C apply(); the centre at (i,j,k)
 * has index c = (i*ny + j)*nz + k, and the code walks the arrays
 * with a single moving pointer, using byte strides
 *   i-stride = ny*nz*8, j-stride = nz*8, k-stride = 8.
 * Subtractions are performed in the C order: i-, i+, j-, j+, k-, k+.
 * =============================================================
 */
    .p2align 4
.Lapply:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq  %rdi, %rbx              /* nx */
    movq  %rsi, %rbp              /* ny */
    movq  %rdx, %r12              /* nz */
    movq  %rcx, %r15              /* u  : walking source pointer   */
    movq  %r8 , %rdx              /* v  : walking destination ptr  */

    /* i-stride = ny*nz*8 bytes */
    movq  %rbp, %r13
    imulq %r12, %r13              /* r13 = ny*nz        */
    shlq  $3, %r13                /* r13 = +ny*nz*8     */
    movq  %r13, %rcx
    negq  %rcx                    /* rcx = -ny*nz*8     */

    /* j-stride = nz*8 bytes */
    movq  %r12, %r14
    shlq  $3, %r14                /* r14 = +nz*8        */
    movq  %r14, %r8
    negq  %r8                     /* r8  = -nz*8        */

    xorq  %r11, %r11              /* i = 0 */
.Lap_i:
    xorq  %r10, %r10              /* j = 0 */
.Lap_j:
    xorq  %r9 , %r9               /* k = 0 */
.Lap_k:

    movsd (%r15), %xmm0
    mulsd .LCsix(%rip), %xmm0     /* s = 6.0 * u[c] */

    /* if (i > 0)     s -= u[c - ny*nz] */
    testq %r11, %r11
    jz    .Lap_no_im
    movsd (%r15,%rcx), %xmm1
    subsd %xmm1, %xmm0
.Lap_no_im:

    /* if (i < nx-1)  s -= u[c + ny*nz] */
    leaq  -1(%rbx), %rax
    cmpq  %rax, %r11
    jge   .Lap_no_ip
    movsd (%r15,%r13), %xmm1
    subsd %xmm1, %xmm0
.Lap_no_ip:

    /* if (j > 0)     s -= u[c - nz] */
    testq %r10, %r10
    jz    .Lap_no_jm
    movsd (%r15,%r8), %xmm1
    subsd %xmm1, %xmm0
.Lap_no_jm:

    /* if (j < ny-1)  s -= u[c + nz] */
    leaq  -1(%rbp), %rax
    cmpq  %rax, %r10
    jge   .Lap_no_jp
    movsd (%r15,%r14), %xmm1
    subsd %xmm1, %xmm0
.Lap_no_jp:

    /* if (k > 0)     s -= u[c - 1] */
    testq %r9, %r9
    jz    .Lap_no_km
    movsd -8(%r15), %xmm1
    subsd %xmm1, %xmm0
.Lap_no_km:

    /* if (k < nz-1)  s -= u[c + 1] */
    leaq  -1(%r12), %rax
    cmpq  %rax, %r9
    jge   .Lap_no_kp
    movsd 8(%r15), %xmm1
    subsd %xmm1, %xmm0
.Lap_no_kp:

    movsd %xmm0, (%rdx)           /* v[c] = s */

    addq  $8, %r15                /* advance to c+1 */
    addq  $8, %rdx
    incq  %r9
    cmpq  %r12, %r9
    jl    .Lap_k

    incq  %r10
    cmpq  %rbp, %r10
    jl    .Lap_j

    incq  %r11
    cmpq  %rbx, %r11
    jl    .Lap_i

    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbp
    popq  %rbx
    ret


/* =============================================================
 * double cg(nx, ny, nz, iters, b, x, work)
 *   rdi = nx, rsi = ny, rdx = nz, rcx = iters,
 *   r8  = b,  r9 = x,  stack(7th arg) = work
 *
 * frame after prologue:
 *      0(%rsp) nx        8(%rsp) ny       16(%rsp) nz
 *     24(%rsp) iters    32(%rsp) b        40(%rsp) x
 *     48(%rsp) n        56(%rsp) r        64(%rsp) p
 *     72(%rsp) q        80(%rsp) rr       88(%rsp) alpha/beta
 *    work lives at 160(%rsp)
 * =============================================================
 */
    .p2align 4
    .globl cg
    .type cg, @function
cg:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $104, %rsp

    movq  %rdi,  0(%rsp)          /* nx    */
    movq  %rsi,  8(%rsp)          /* ny    */
    movq  %rdx, 16(%rsp)          /* nz    */
    movq  %rcx, 24(%rsp)          /* iters */
    movq  %r8 , 32(%rsp)          /* b     */
    movq  %r9 , 40(%rsp)          /* x     */

    /* n = nx*ny*nz */
    movq  %rdi, %rax
    imulq %rsi, %rax
    imulq %rdx, %rax
    movq  %rax, 48(%rsp)          /* n */

    /* r = work ; p = work + n ; q = work + 2*n */
    movq  160(%rsp), %rcx         /* work */
    movq  %rcx, 56(%rsp)          /* r */
    leaq  (%rcx,%rax,8), %rdx
    movq  %rdx, 64(%rsp)          /* p */
    leaq  (%rdx,%rax,8), %rsi
    movq  %rsi, 72(%rsp)          /* q */

    /* ---- apply(nx, ny, nz, x, q) ---- */
    movq   0(%rsp), %rdi
    movq   8(%rsp), %rsi
    movq  16(%rsp), %rdx
    movq  40(%rsp), %rcx          /* u = x */
    movq  72(%rsp), %r8           /* v = q */
    call  .Lapply

    /* ---- r[i] = b[i] - q[i] ; p[i] = r[i] ---- */
    movq  32(%rsp), %r8           /* b */
    movq  72(%rsp), %r9           /* q */
    movq  56(%rsp), %r10          /* r */
    movq  64(%rsp), %r11          /* p */
    movq  48(%rsp), %rdi          /* n */
    xorq  %rsi, %rsi
.Lcg_init:
    cmpq  %rdi, %rsi
    jge   .Lcg_init_done
    movsd (%r8), %xmm0
    subsd (%r9), %xmm0            /* b[i] - q[i] */
    movsd %xmm0, (%r10)
    movsd %xmm0, (%r11)
    addq  $8, %r8
    addq  $8, %r9
    addq  $8, %r10
    addq  $8, %r11
    incq  %rsi
    jmp   .Lcg_init
.Lcg_init_done:

    /* ---- rr = dot(n, r, r) ---- */
    movq  48(%rsp), %rdi
    movq  56(%rsp), %rsi
    movq  %rsi, %rdx
    call  .Ldot
    movsd %xmm0, 80(%rsp)         /* rr */

    movq  24(%rsp), %rbx          /* iters remaining */
.Lcg_iter:
    testq %rbx, %rbx
    jz    .Lcg_done
    decq  %rbx

    /* ---- apply(nx, ny, nz, p, q) ---- */
    movq   0(%rsp), %rdi
    movq   8(%rsp), %rsi
    movq  16(%rsp), %rdx
    movq  64(%rsp), %rcx          /* u = p */
    movq  72(%rsp), %r8           /* v = q */
    call  .Lapply

    /* ---- alpha = rr / dot(n, p, q) ---- */
    movq  48(%rsp), %rdi
    movq  64(%rsp), %rsi
    movq  72(%rsp), %rdx
    call  .Ldot
    movsd 80(%rsp), %xmm1         /* rr  */
    divsd  %xmm0, %xmm1           /* alpha = rr / denom */
    movsd  %xmm1, 88(%rsp)
    movsd  %xmm1, %xmm3           /* keep alpha in xmm3 */

    /* ---- x[i] += alpha*p[i] ; r[i] -= alpha*q[i] ---- */
    movq  40(%rsp), %r8           /* x */
    movq  64(%rsp), %r9           /* p */
    movq  56(%rsp), %r10          /* r */
    movq  72(%rsp), %r11          /* q */
    movq  48(%rsp), %rdi
    xorq  %rsi, %rsi
.Lcg_up1:
    cmpq  %rdi, %rsi
    jge   .Lcg_up1_done
    movsd (%r9), %xmm0            /* p[i]          */
    mulsd %xmm3, %xmm0            /* alpha * p[i]  */
    addsd (%r8), %xmm0            /* x[i] + ...    */
    movsd %xmm0, (%r8)
    movsd (%r11), %xmm1           /* q[i]          */
    mulsd %xmm3, %xmm1            /* alpha * q[i]  */
    movsd (%r10), %xmm2           /* r[i]          */
    subsd %xmm1, %xmm2            /* r[i] - ...    */
    movsd %xmm2, (%r10)
    addq  $8, %r8
    addq  $8, %r9
    addq  $8, %r10
    addq  $8, %r11
    incq  %rsi
    jmp   .Lcg_up1
.Lcg_up1_done:

    /* ---- rr_new = dot(n, r, r) ; beta = rr_new / rr ---- */
    movq  48(%rsp), %rdi
    movq  56(%rsp), %rsi
    movq  %rsi, %rdx
    call  .Ldot                   /* xmm0 = rr_new */
    movsd 80(%rsp), %xmm1         /* old rr        */
    movsd %xmm0, 80(%rsp)         /* rr = rr_new   */
    divsd  %xmm1, %xmm0           /* beta = rr_new / rr */
    movsd  %xmm0, 88(%rsp)
    movsd  %xmm0, %xmm3           /* keep beta in xmm3  */

    /* ---- p[i] = r[i] + beta*p[i] ---- */
    movq  56(%rsp), %r8           /* r */
    movq  64(%rsp), %r9           /* p */
    movq  48(%rsp), %rdi
    xorq  %rsi, %rsi
.Lcg_up2:
    cmpq  %rdi, %rsi
    jge   .Lcg_up2_done
    movsd (%r9), %xmm0            /* p[i]         */
    mulsd %xmm3, %xmm0            /* beta * p[i]  */
    addsd (%r8), %xmm0            /* r[i] + ...   */
    movsd %xmm0, (%r9)
    addq  $8, %r8
    addq  $8, %r9
    incq  %rsi
    jmp   .Lcg_up2
.Lcg_up2_done:
    jmp   .Lcg_iter

.Lcg_done:
    movsd 80(%rsp), %xmm0         /* return rr */
    addq  $104, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbp
    popq  %rbx
    ret
    .size cg, .-cg


    .section .rodata
    .align 8
.LCsix:
    .double 6.0

    .section .note.GNU-stack,"",@progbits
