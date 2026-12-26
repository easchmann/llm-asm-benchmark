/* cg: conjugate gradient with 7-point Laplacian on an nx x ny x nz grid
 *
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * x86-64 System V, GNU as, AT&T syntax, SSE2/AVX/AVX2 only.
 */

    .section .rodata
    .align 32
.Lsix:
    .double 6.0
    .align 16
.Lnegmask:
    .quad 0x8000000000000000
    .quad 0

    .text
    .globl cg
    .type cg, @function

/* ------------------------------------------------------------------
 * Stack frame (offsets from %rbp):
 *   -48  nx
 *   -56  ny
 *   -64  nz
 *   -72  ny*nz*8
 *   -80  nz*8
 *   -88  n = nx*ny*nz
 *   -96  b
 *  -104  x
 *  -112  r   (= work)
 *  -120  p   (= work + n)
 *  -128  q   (= work + 2n)
 *  -136  iters
 *  -144  rr
 *  -152  alpha
 *  -160  rr_new
 * ------------------------------------------------------------------ */

cg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $136, %rsp

    movq    %rdi, -48(%rbp)         /* nx    */
    movq    %rsi, -56(%rbp)         /* ny    */
    movq    %rdx, -64(%rbp)         /* nz    */
    movq    %rcx, -136(%rbp)        /* iters */
    movq    %r8,  -96(%rbp)         /* b     */
    movq    %r9,  -104(%rbp)        /* x     */
    movq    16(%rbp), %rax          /* work  */
    movq    %rax, -112(%rbp)        /* r     */

    movq    %rsi, %rax
    imulq   %rdx, %rax
    shlq    $3, %rax
    movq    %rax, -72(%rbp)         /* ny*nz*8 */

    movq    %rdx, %rax
    shlq    $3, %rax
    movq    %rax, -80(%rbp)         /* nz*8 */

    movq    %rdi, %rax
    imulq   %rsi, %rax
    imulq   %rdx, %rax
    movq    %rax, -88(%rbp)         /* n */

    shlq    $3, %rax                /* n*8 */
    movq    -112(%rbp), %rcx
    addq    %rax, %rcx
    movq    %rcx, -120(%rbp)        /* p */
    addq    %rax, %rcx
    movq    %rcx, -128(%rbp)        /* q */

    /* r <- A(x) */
    movq    -104(%rbp), %rdi
    movq    -112(%rbp), %rsi
    call    .LapplyA

    /* r <- b - r */
    movq    -112(%rbp), %rdi
    movq    -96(%rbp), %rsi
    movq    -88(%rbp), %rdx
    call    .Lrsub

    /* p <- r */
    movq    -120(%rbp), %rdi
    movq    -112(%rbp), %rsi
    movq    -88(%rbp), %rdx
    call    .Lcopy

    /* rr <- r.r */
    movq    -112(%rbp), %rdi
    movq    -112(%rbp), %rsi
    movq    -88(%rbp), %rdx
    call    .Ldot
    vmovsd  %xmm0, -144(%rbp)

.Lmain_loop:
    movq    -136(%rbp), %rax
    testq   %rax, %rax
    jle     .Ldone

    /* q <- A(p) */
    movq    -120(%rbp), %rdi
    movq    -128(%rbp), %rsi
    call    .LapplyA

    /* pq <- p.q */
    movq    -120(%rbp), %rdi
    movq    -128(%rbp), %rsi
    movq    -88(%rbp), %rdx
    call    .Ldot

    /* alpha = rr / pq */
    vmovsd  -144(%rbp), %xmm1
    vdivsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, -152(%rbp)

    /* x <- x + alpha*p */
    movq    -104(%rbp), %rdi
    movq    -120(%rbp), %rsi
    movq    -88(%rbp), %rdx
    vmovsd  -152(%rbp), %xmm0
    call    .Laxpy

    /* r <- r + (-alpha)*q */
    movq    -112(%rbp), %rdi
    movq    -128(%rbp), %rsi
    movq    -88(%rbp), %rdx
    vmovsd  -152(%rbp), %xmm0
    vxorpd  .Lnegmask(%rip), %xmm0, %xmm0
    call    .Laxpy

    /* rr_new <- r.r */
    movq    -112(%rbp), %rdi
    movq    -112(%rbp), %rsi
    movq    -88(%rbp), %rdx
    call    .Ldot
    vmovsd  %xmm0, -160(%rbp)

    /* beta = rr_new / rr ; p <- r + beta*p */
    vdivsd  -144(%rbp), %xmm0, %xmm0
    movq    -120(%rbp), %rdi
    movq    -112(%rbp), %rsi
    movq    -88(%rbp), %rdx
    call    .Lxpay

    vmovsd  -160(%rbp), %xmm0
    vmovsd  %xmm0, -144(%rbp)

    decq    -136(%rbp)
    jmp     .Lmain_loop

.Ldone:
    vmovsd  -144(%rbp), %xmm0
    vzeroupper
    addq    $136, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size cg, .-cg

/* ------------------------------------------------------------------
 * .LapplyA : dst <- A(src)
 *   %rdi = src base, %rsi = dst base
 *   clobbers rax,rcx,rdx,rsi,rdi,r8-r15,rbx, ymm0-ymm8
 *   preserves rbp
 * ------------------------------------------------------------------ */
.LapplyA:
    movq    %rdi, %r12              /* src base */
    movq    %rsi, %r13              /* dst base */
    vbroadcastsd .Lsix(%rip), %ymm8
    xorq    %rbx, %rbx              /* i */
    xorq    %r15, %r15              /* byte offset of current line */
.LA_i:
    xorq    %r14, %r14              /* j */
.LA_j:
    leaq    (%r12,%r15), %rsi       /* src line */
    leaq    (%r13,%r15), %rdi       /* dst line */
    movq    -64(%rbp), %rdx         /* nz */

    /* i-1 neighbour */
    movq    %rsi, %r8
    vxorpd  %ymm4, %ymm4, %ymm4
    testq   %rbx, %rbx
    je      .LA_s1
    subq    -72(%rbp), %r8
    vpcmpeqd %ymm4, %ymm4, %ymm4
.LA_s1:
    /* i+1 neighbour */
    movq    %rsi, %r9
    vxorpd  %ymm5, %ymm5, %ymm5
    movq    -48(%rbp), %rax
    decq    %rax
    cmpq    %rax, %rbx
    jge     .LA_s2
    addq    -72(%rbp), %r9
    vpcmpeqd %ymm5, %ymm5, %ymm5
.LA_s2:
    /* j-1 neighbour */
    movq    %rsi, %r10
    vxorpd  %ymm6, %ymm6, %ymm6
    testq   %r14, %r14
    je      .LA_s3
    subq    -80(%rbp), %r10
    vpcmpeqd %ymm6, %ymm6, %ymm6
.LA_s3:
    /* j+1 neighbour */
    movq    %rsi, %r11
    vxorpd  %ymm7, %ymm7, %ymm7
    movq    -56(%rbp), %rax
    decq    %rax
    cmpq    %rax, %r14
    jge     .LA_s4
    addq    -80(%rbp), %r11
    vpcmpeqd %ymm7, %ymm7, %ymm7
.LA_s4:
    call    .Lline

    movq    -80(%rbp), %rax
    addq    %rax, %r15
    incq    %r14
    cmpq    -56(%rbp), %r14
    jl      .LA_j
    incq    %rbx
    cmpq    -48(%rbp), %rbx
    jl      .LA_i
    ret

/* ------------------------------------------------------------------
 * .Lline : compute one line (fixed i,j) of A(src) into dst
 *   %rdi = dst line, %rsi = src line, %rdx = nz
 *   %r8,%r9,%r10,%r11 = planar neighbour lines (or = src if absent)
 *   ymm4..ymm7 = presence masks for r8..r11 (all ones / all zero)
 *   ymm8 = broadcast 6.0
 *   clobbers rax,rcx, ymm0-ymm3
 * ------------------------------------------------------------------ */
.Lline:
    cmpq    $1, %rdx
    jne     .Lline_main
    xorq    %rax, %rax
    call    .Lelem
    vmovsd  %xmm0, (%rdi)
    ret

.Lline_main:
    movq    %rdx, %rcx
    subq    $2, %rcx                /* number of interior points */
    jle     .Lline_ends
    movq    $8, %rax                /* byte offset of k = 1 */
.Lline_v:
    cmpq    $4, %rcx
    jb      .Lline_s
    vmovupd (%rsi,%rax), %ymm0
    vmulpd  %ymm8, %ymm0, %ymm0
    vmovupd (%r8,%rax), %ymm1
    vandpd  %ymm4, %ymm1, %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
    vmovupd (%r9,%rax), %ymm2
    vandpd  %ymm5, %ymm2, %ymm2
    vsubpd  %ymm2, %ymm0, %ymm0
    vmovupd (%r10,%rax), %ymm1
    vandpd  %ymm6, %ymm1, %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
    vmovupd (%r11,%rax), %ymm2
    vandpd  %ymm7, %ymm2, %ymm2
    vsubpd  %ymm2, %ymm0, %ymm0
    vmovupd -8(%rsi,%rax), %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%rsi,%rax), %ymm2
    vsubpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rax)
    addq    $32, %rax
    subq    $4, %rcx
    jmp     .Lline_v
.Lline_s:
    testq   %rcx, %rcx
    je      .Lline_ends
.Lline_sl:
    call    .Lelem
    vmovsd  -8(%rsi,%rax), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  8(%rsi,%rax), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rax)
    addq    $8, %rax
    decq    %rcx
    jne     .Lline_sl

.Lline_ends:
    /* k = 0 (nz >= 2 here) */
    xorq    %rax, %rax
    call    .Lelem
    vmovsd  8(%rsi), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)
    /* k = nz-1 */
    movq    %rdx, %rax
    decq    %rax
    shlq    $3, %rax
    call    .Lelem
    vmovsd  -8(%rsi,%rax), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rax)
    ret

/* .Lelem : xmm0 = 6*src[off] - masked planar neighbours, off = %rax bytes */
.Lelem:
    vmovsd  (%rsi,%rax), %xmm0
    vmulsd  %xmm8, %xmm0, %xmm0
    vmovsd  (%r8,%rax), %xmm1
    vandpd  %xmm4, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%r9,%rax), %xmm1
    vandpd  %xmm5, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%r10,%rax), %xmm1
    vandpd  %xmm6, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%r11,%rax), %xmm1
    vandpd  %xmm7, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    ret

/* ------------------------------------------------------------------
 * .Lrsub : dst[i] <- src[i] - dst[i]
 *   %rdi = dst, %rsi = src, %rdx = count
 * ------------------------------------------------------------------ */
.Lrsub:
    testq   %rdx, %rdx
    jle     .Lrsub_ret
    movq    %rdx, %rcx
    shrq    $2, %rcx
    je      .Lrsub_tail
.Lrsub_l:
    vmovupd (%rsi), %ymm0
    vmovupd (%rdi), %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %rcx
    jne     .Lrsub_l
.Lrsub_tail:
    andq    $3, %rdx
    je      .Lrsub_ret
.Lrsub_t:
    vmovsd  (%rsi), %xmm0
    vmovsd  (%rdi), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rdx
    jne     .Lrsub_t
.Lrsub_ret:
    ret

/* ------------------------------------------------------------------
 * .Lcopy : dst[i] <- src[i]
 * ------------------------------------------------------------------ */
.Lcopy:
    testq   %rdx, %rdx
    jle     .Lcopy_ret
    movq    %rdx, %rcx
    shrq    $2, %rcx
    je      .Lcopy_tail
.Lcopy_l:
    vmovupd (%rsi), %ymm0
    vmovupd %ymm0, (%rdi)
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %rcx
    jne     .Lcopy_l
.Lcopy_tail:
    andq    $3, %rdx
    je      .Lcopy_ret
.Lcopy_t:
    vmovsd  (%rsi), %xmm0
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rdx
    jne     .Lcopy_t
.Lcopy_ret:
    ret

/* ------------------------------------------------------------------
 * .Ldot : xmm0 <- sum a[i]*b[i]
 *   %rdi = a, %rsi = b, %rdx = count
 * ------------------------------------------------------------------ */
.Ldot:
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm2, %ymm2, %ymm2
    testq   %rdx, %rdx
    jle     .Ldot_ret
    movq    %rdx, %rcx
    shrq    $3, %rcx
    je      .Ldot_4
.Ldot_l8:
    vmovupd (%rdi), %ymm1
    vmulpd  (%rsi), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 32(%rdi), %ymm3
    vmulpd  32(%rsi), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $64, %rdi
    addq    $64, %rsi
    decq    %rcx
    jne     .Ldot_l8
.Ldot_4:
    vaddpd  %ymm2, %ymm0, %ymm0
    andq    $7, %rdx
    movq    %rdx, %rcx
    shrq    $2, %rcx
    je      .Ldot_hs
    vmovupd (%rdi), %ymm1
    vmulpd  (%rsi), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rdi
    addq    $32, %rsi
.Ldot_hs:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    andq    $3, %rdx
    je      .Ldot_ret
.Ldot_t:
    vmovsd  (%rdi), %xmm1
    vmulsd  (%rsi), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rdx
    jne     .Ldot_t
.Ldot_ret:
    ret

/* ------------------------------------------------------------------
 * .Laxpy : y[i] <- y[i] + alpha*x[i]
 *   %rdi = y, %rsi = x, %rdx = count, xmm0 = alpha
 * ------------------------------------------------------------------ */
.Laxpy:
    testq   %rdx, %rdx
    jle     .Laxpy_ret
    vbroadcastsd %xmm0, %ymm3
    movq    %rdx, %rcx
    shrq    $2, %rcx
    je      .Laxpy_tail
.Laxpy_l:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm3, %ymm1, %ymm1
    vaddpd  (%rdi), %ymm1, %ymm1
    vmovupd %ymm1, (%rdi)
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %rcx
    jne     .Laxpy_l
.Laxpy_tail:
    andq    $3, %rdx
    je      .Laxpy_ret
.Laxpy_t:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%rdi), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rdx
    jne     .Laxpy_t
.Laxpy_ret:
    ret

/* ------------------------------------------------------------------
 * .Lxpay : p[i] <- r[i] + beta*p[i]
 *   %rdi = p, %rsi = r, %rdx = count, xmm0 = beta
 * ------------------------------------------------------------------ */
.Lxpay:
    testq   %rdx, %rdx
    jle     .Lxpay_ret
    vbroadcastsd %xmm0, %ymm3
    movq    %rdx, %rcx
    shrq    $2, %rcx
    je      .Lxpay_tail
.Lxpay_l:
    vmovupd (%rdi), %ymm1
    vmulpd  %ymm3, %ymm1, %ymm1
    vaddpd  (%rsi), %ymm1, %ymm1
    vmovupd %ymm1, (%rdi)
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %rcx
    jne     .Lxpay_l
.Lxpay_tail:
    andq    $3, %rdx
    je      .Lxpay_ret
.Lxpay_t:
    vmovsd  (%rdi), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%rsi), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rdx
    jne     .Lxpay_t
.Lxpay_ret:
    ret

    .section .note.GNU-stack,"",@progbits
