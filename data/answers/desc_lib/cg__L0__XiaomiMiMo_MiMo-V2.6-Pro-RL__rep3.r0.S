/*
 *  double cg(long nx, long ny, long nz, long iters,
 *            const double *b, double *x, double *work)
 *
 *  x86-64 System V assembly, GNU assembler / AT&T syntax.
 *  SSE2 + AVX (+ AVX2 for narrowing), no external calls.
 *
 *  work is split into   r = work, p = work + n, q = work + 2*n.
 *
 *  Register map kept for the whole routine:
 *      %r14 = nx,  %r13 = ny,  %r12 = nz,  %r15 = P = ny*nz,  %rbx = n
 *  Stack (frame pointer %rbp):
 *      -56  iters        -64  b          -72 x
 *      -80  r            -88  p          -96 q
 *      -120 rr           -104..-160 scratch
 */

        .text
        .p2align 4
        .globl  cg
        .type   cg,@function
cg:
        pushq   %rbp
        movq    %rsp,%rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $176,%rsp

        movq    %rdi,%r14              /* nx                    */
        movq    %rsi,%r13              /* ny                    */
        movq    %rdx,%r12              /* nz                    */
        movq    %rcx,-56(%rbp)         /* iters                 */
        movq    %r8,-64(%rbp)          /* b                     */
        movq    %r9,-72(%rbp)          /* x                     */
        movq    16(%rbp),%rax          /* work (7th argument)   */
        movq    %rax,-80(%rbp)         /* r = work              */

        /* n = nx*ny*nz */
        movq    %r14,%rax
        imulq   %r13,%rax
        imulq   %r12,%rax
        movq    %rax,%rbx              /* n                     */

        /* P = ny*nz */
        movq    %r13,%r15
        imulq   %r12,%r15              /* P                     */

        /* p = r + n, q = p + n  (byte offsets) */
        movq    %rbx,%rcx
        salq    $3,%rcx                /* 8*n                   */
        movq    -80(%rbp),%rax
        leaq    (%rax,%rcx),%rdx
        movq    %rdx,-88(%rbp)         /* p                     */
        leaq    (%rdx,%rcx),%rdx
        movq    %rdx,-96(%rbp)         /* q                     */

        /* ------------ apply(x,q) ------------------ */
        leaq    .Lcg_ap1(%rip),%r11
        movq    -72(%rbp),%rax         /* u = x                 */
        movq    -96(%rbp),%rcx         /* v = q                 */
        jmp     .Lapply
.Lcg_ap1:

        /* ------------ r = b - q ; p = r ----------- */
        movq    %rbx,%r8
        shrq    $2,%r8
        movq    -64(%rbp),%rax
        movq    -96(%rbp),%rdx
        movq    -80(%rbp),%rsi
        movq    -88(%rbp),%rdi
        testq   %r8,%r8
        jz      .Lcg_rp_t
.Lcg_rp_v:
        vmovupd (%rax),%ymm0
        vsubpd  (%rdx),%ymm0,%ymm0
        vmovupd %ymm0,(%rsi)
        vmovupd %ymm0,(%rdi)
        addq    $32,%rax
        addq    $32,%rdx
        addq    $32,%rsi
        addq    $32,%rdi
        decq    %r8
        jnz     .Lcg_rp_v
.Lcg_rp_t:
        movq    %rbx,%r8
        andq    $3,%r8
        jz      .Lcg_rr
.Lcg_rp_s:
        vmovsd  (%rax),%xmm0
        vsubsd  (%rdx),%xmm0,%xmm0
        vmovsd  %xmm0,(%rsi)
        vmovsd  %xmm0,(%rdi)
        addq    $8,%rax
        addq    $8,%rdx
        addq    $8,%rsi
        addq    $8,%rdi
        decq    %r8
        jnz     .Lcg_rp_s

        /* ------------ rr = dot(r,r) --------------- */
.Lcg_rr:
        leaq    .Lcg_dt1(%rip),%r11
        movq    -80(%rbp),%rdi
        movq    -80(%rbp),%rsi
        movq    %rbx,%rdx
        jmp     .Ldot
.Lcg_dt1:
        vmovsd  %xmm0,-120(%rbp)       /* rr                    */

        cmpq    $0,-56(%rbp)
        je      .Lcg_done

        /* ============ main iteration ============== */
.Lcg_iter:

        /* apply(p,q) */
        leaq    .Lcg_ap2(%rip),%r11
        movq    -88(%rbp),%rax
        movq    -96(%rbp),%rcx
        jmp     .Lapply
.Lcg_ap2:

        /* dot(p,q) */
        leaq    .Lcg_dt2(%rip),%r11
        movq    -88(%rbp),%rdi
        movq    -96(%rbp),%rsi
        movq    %rbx,%rdx
        jmp     .Ldot
.Lcg_dt2:

        /* alpha = rr / dot(p,q) */
        vmovsd  -120(%rbp),%xmm1
        vdivsd  %xmm0,%xmm1,%xmm0
        vmovsd  %xmm0,-136(%rbp)
        vbroadcastsd -136(%rbp),%ymm5 /* ymm5 = alpha          */
        vmovapd %xmm0,%xmm4           /* xmm4 = alpha          */

        /* x += alpha*p ; r -= alpha*q */
        movq    %rbx,%r8
        shrq    $2,%r8
        movq    -72(%rbp),%rax         /* x                     */
        movq    -88(%rbp),%rdx         /* p                     */
        movq    -80(%rbp),%rsi         /* r                     */
        movq    -96(%rbp),%rdi         /* q                     */
        testq   %r8,%r8
        jz      .Lcg_up_t
.Lcg_up_v:
        vmovupd (%rdx),%ymm0
        vmulpd  %ymm5,%ymm0,%ymm0      /* alpha*p               */
        vmovupd (%rax),%ymm1
        vaddpd  %ymm0,%ymm1,%ymm1
        vmovupd %ymm1,(%rax)
        vmovupd (%rdi),%ymm0
        vmulpd  %ymm5,%ymm0,%ymm0      /* alpha*q               */
        vmovupd (%rsi),%ymm1
        vsubpd  %ymm0,%ymm1,%ymm1
        vmovupd %ymm1,(%rsi)
        addq    $32,%rax
        addq    $32,%rdx
        addq    $32,%rsi
        addq    $32,%rdi
        decq    %r8
        jnz     .Lcg_up_v
.Lcg_up_t:
        movq    %rbx,%r8
        andq    $3,%r8
        jz      .Lcg_rrn
.Lcg_up_s:
        vmovsd  (%rdx),%xmm0
        vmulsd  %xmm4,%xmm0,%xmm0
        vmovsd  (%rax),%xmm1
        vaddsd  %xmm0,%xmm1,%xmm1
        vmovsd  %xmm1,(%rax)
        vmovsd  (%rdi),%xmm0
        vmulsd  %xmm4,%xmm0,%xmm0
        vmovsd  (%rsi),%xmm1
        vsubsd  %xmm0,%xmm1,%xmm1
        vmovsd  %xmm1,(%rsi)
        addq    $8,%rax
        addq    $8,%rdx
        addq    $8,%rsi
        addq    $8,%rdi
        decq    %r8
        jnz     .Lcg_up_s

        /* rr_new = dot(r,r) */
.Lcg_rrn:
        leaq    .Lcg_dt3(%rip),%r11
        movq    -80(%rbp),%rdi
        movq    -80(%rbp),%rsi
        movq    %rbx,%rdx
        jmp     .Ldot
.Lcg_dt3:

        /* beta = rr_new / rr ; rr = rr_new */
        vmovsd  -120(%rbp),%xmm1
        vmovsd  %xmm0,-120(%rbp)
        vdivsd  %xmm1,%xmm0,%xmm0
        vmovsd  %xmm0,-136(%rbp)
        vbroadcastsd -136(%rbp),%ymm5 /* ymm5 = beta           */
        vmovapd %xmm0,%xmm4           /* xmm4 = beta           */

        /* p = r + beta*p */
        movq    %rbx,%r8
        shrq    $2,%r8
        movq    -80(%rbp),%rsi         /* r                     */
        movq    -88(%rbp),%rdx         /* p                     */
        testq   %r8,%r8
        jz      .Lcg_pu_t
.Lcg_pu_v:
        vmovupd (%rdx),%ymm0
        vmulpd  %ymm5,%ymm0,%ymm0      /* beta*p                */
        vmovupd (%rsi),%ymm1
        vaddpd  %ymm0,%ymm1,%ymm1
        vmovupd %ymm1,(%rdx)
        addq    $32,%rdx
        addq    $32,%rsi
        decq    %r8
        jnz     .Lcg_pu_v
.Lcg_pu_t:
        movq    %rbx,%r8
        andq    $3,%r8
        jz      .Lcg_nxt
.Lcg_pu_s:
        vmovsd  (%rdx),%xmm0
        vmulsd  %xmm4,%xmm0,%xmm0
        vmovsd  (%rsi),%xmm1
        vaddsd  %xmm0,%xmm1,%xmm1
        vmovsd  %xmm1,(%rdx)
        addq    $8,%rdx
        addq    $8,%rsi
        decq    %r8
        jnz     .Lcg_pu_s

.Lcg_nxt:
        subq    $1,-56(%rbp)
        jnz     .Lcg_iter

.Lcg_done:
        vzeroupper
        vmovsd  -120(%rbp),%xmm0       /* return rr             */
        addq    $176,%rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret


/* ------------------------------------------------------------------
 *  .Lsub : v[i] -= u[i], i = 0 .. %rdx-1
 *      %rdi = v, %rsi = u, %rdx = element count
 *      returns via %r10   (clobbers rax,rcx,rdx,rdi,rsi,ymm0/xmm0)
 * ------------------------------------------------------------------ */
        .p2align 4
.Lsub:
        movq    %rdx,%rcx
        shrq    $2,%rcx
        jz      .Lsub_t
.Lsub_v:
        vmovupd (%rdi),%ymm0
        vsubpd  (%rsi),%ymm0,%ymm0
        vmovupd %ymm0,(%rdi)
        addq    $32,%rdi
        addq    $32,%rsi
        decq    %rcx
        jnz     .Lsub_v
.Lsub_t:
        movq    %rdx,%rcx
        andq    $3,%rcx
        jz      .Lsub_d
.Lsub_s:
        vmovsd  (%rdi),%xmm0
        vsubsd  (%rsi),%xmm0,%xmm0
        vmovsd  %xmm0,(%rdi)
        addq    $8,%rdi
        addq    $8,%rsi
        decq    %rcx
        jnz     .Lsub_s
.Lsub_d:
        jmp     *%r10


/* ------------------------------------------------------------------
 *  .Ldot : %xmm0 = sum_{i=0}^{%rdx-1}  a[i]*b[i]
 *      %rdi = a, %rsi = b, %rdx = element count
 *      returns via %r11   (clobbers rax,rcx,rdx,rdi,rsi,xmm/ymm)
 * ------------------------------------------------------------------ */
        .p2align 4
.Ldot:
        vxorpd  %ymm0,%ymm0,%ymm0
        vxorpd  %ymm1,%ymm1,%ymm1
        vxorpd  %ymm2,%ymm2,%ymm2
        vxorpd  %ymm3,%ymm3,%ymm3
        vxorpd  %ymm9,%ymm9,%ymm9
        movq    %rdx,%rcx
        shrq    $4,%rcx                /* 16 elements / step    */
        testq   %rcx,%rcx
        jz      .Ldot_r
.Ldot_16:
        vmovupd (%rdi),%ymm4
        vmulpd  (%rsi),%ymm4,%ymm4
        vaddpd  %ymm4,%ymm0,%ymm0
        vmovupd 32(%rdi),%ymm4
        vmulpd  32(%rsi),%ymm4,%ymm4
        vaddpd  %ymm4,%ymm1,%ymm1
        vmovupd 64(%rdi),%ymm4
        vmulpd  64(%rsi),%ymm4,%ymm4
        vaddpd  %ymm4,%ymm2,%ymm2
        vmovupd 96(%rdi),%ymm4
        vmulpd  96(%rsi),%ymm4,%ymm4
        vaddpd  %ymm4,%ymm3,%ymm3
        addq    $128,%rdi
        addq    $128,%rsi
        decq    %rcx
        jnz     .Ldot_16
.Ldot_r:
        movq    %rdx,%rcx
        andq    $15,%rcx               /* remaining elements    */
        movq    %rcx,%rdx
        shrq    $2,%rdx
        testq   %rdx,%rdx
        jz      .Ldot_l
.Ldot_4:
        vmovupd (%rdi),%ymm4
        vmulpd  (%rsi),%ymm4,%ymm4
        vaddpd  %ymm4,%ymm0,%ymm0
        addq    $32,%rdi
        addq    $32,%rsi
        decq    %rdx
        jnz     .Ldot_4
.Ldot_l:
        movq    %rcx,%rdx
        andq    $3,%rdx
        testq   %rdx,%rdx
        jz      .Ldot_sum
.Ldot_s:
        vmovsd  (%rdi),%xmm4
        vmulsd  (%rsi),%xmm4,%xmm4
        vaddsd  %xmm4,%xmm9,%xmm9
        addq    $8,%rdi
        addq    $8,%rsi
        decq    %rdx
        jnz     .Ldot_s
.Ldot_sum:
        vaddpd  %ymm1,%ymm0,%ymm0
        vaddpd  %ymm3,%ymm2,%ymm2
        vaddpd  %ymm2,%ymm0,%ymm0
        vextractf128 $1,%ymm0,%xmm1
        vaddpd  %xmm1,%xmm0,%xmm0
        vpermilpd $1,%xmm0,%xmm1
        vaddsd  %xmm1,%xmm0,%xmm0
        vaddsd  %xmm9,%xmm0,%xmm0
        jmp     *%r11


/* ------------------------------------------------------------------
 *  .Lapply : v[c] = 6*u[c] - (six possible neighbours)
 *      %rax = u base, %rcx = v base, returns via %r11
 *      uses nx = %r14, ny = %r13, nz = %r12, P = %r15, n = %rbx
 *
 *  Inner loop order reproduces the C expression exactly:
 *      6*u ; -u[c-P] ; -u[c+P] ; -u[c-Z] ; -u[c+Z] ; -u[c-1] ; -u[c+1]
 * ------------------------------------------------------------------ */
        .p2align 4
.Lapply:
        movq    %rax,%r8               /* u base                */
        movq    %rcx,%r9               /* v base                */

        /* ---- 1) v = 6.0*u ----------------------- */
        vbroadcastsd .Lc6(%rip),%ymm6
        movq    %rbx,%rdx
        movq    %rdx,%rcx
        shrq    $2,%rcx
        movq    %r8,%rsi
        movq    %r9,%rdi
        testq   %rcx,%rcx
        jz      .Lap_1t
.Lap_1v:
        vmovupd (%rsi),%ymm0
        vmulpd  %ymm6,%ymm0,%ymm0
        vmovupd %ymm0,(%rdi)
        addq    $32,%rsi
        addq    $32,%rdi
        decq    %rcx
        jnz     .Lap_1v
.Lap_1t:
        movq    %rdx,%rcx
        andq    $3,%rcx
        jz      .Lap_2
.Lap_1s:
        vmovsd  (%rsi),%xmm0
        vmulsd  .Lc6(%rip),%xmm0,%xmm0
        vmovsd  %xmm0,(%rdi)
        addq    $8,%rsi
        addq    $8,%rdi
        decq    %rcx
        jnz     .Lap_1s

        /* ---- 2) i neighbours (planes) ----------- */
.Lap_2:
        movq    %rbx,%rdx
        subq    %r15,%rdx              /* n - P                 */
        jle     .Lap_j                 /* nx == 1 -> nothing    */
        movq    %r15,%rax
        salq    $3,%rax                /* PB = 8*P              */
        leaq    (%r9,%rax),%rdi        /* v + P                 */
        movq    %r8,%rsi               /* u                     */
        leaq    .Lap_2b(%rip),%r10
        jmp     .Lsub
.Lap_2b:
        movq    %rbx,%rdx
        subq    %r15,%rdx
        movq    %r15,%rax
        salq    $3,%rax
        movq    %r9,%rdi               /* v                     */
        leaq    (%r8,%rax),%rsi        /* u + P                 */
        leaq    .Lap_j(%rip),%r10
        jmp     .Lsub

        /* ---- 3) j neighbours (rows) ------------- */
.Lap_j:
        movq    %r13,%rax
        subq    $1,%rax                /* ny-1                  */
        jle     .Lap_k                 /* ny == 1 -> nothing    */
        imulq   %r12,%rax              /* (ny-1)*nz elements    */
        movq    %rax,-104(%rbp)        /* count                 */
        movq    %r12,%rax
        salq    $3,%rax
        movq    %rax,-112(%rbp)        /* ZB = 8*nz             */
        movq    %r14,-128(%rbp)        /* i counter             */
        movq    %r8,-136(%rbp)         /* u plane pointer       */
        movq    %r9,-144(%rbp)         /* v plane pointer       */
.Lap_jl:
        movq    -144(%rbp),%rdi
        addq    -112(%rbp),%rdi        /* v + Z                 */
        movq    -136(%rbp),%rsi        /* u                     */
        movq    -104(%rbp),%rdx
        leaq    .Lap_jl2(%rip),%r10
        jmp     .Lsub
.Lap_jl2:
        movq    -144(%rbp),%rdi        /* v                     */
        movq    -136(%rbp),%rsi
        addq    -112(%rbp),%rsi        /* u + Z                 */
        movq    -104(%rbp),%rdx
        leaq    .Lap_jl3(%rip),%r10
        jmp     .Lsub
.Lap_jl3:
        movq    %r15,%rax
        salq    $3,%rax
        addq    %rax,-136(%rbp)        /* next i plane (u)      */
        addq    %rax,-144(%rbp)        /* next i plane (v)      */
        subq    $1,-128(%rbp)
        jnz     .Lap_jl

        /* ---- 4) k neighbours (lines) ------------ */
.Lap_k:
        movq    %r12,%rax
        subq    $1,%rax                /* nz-1                  */
        jle     .Lap_end               /* nz == 1 -> nothing    */
        movq    %rax,-104(%rbp)        /* count                 */
        movq    %r12,%rax
        salq    $3,%rax
        movq    %rax,-112(%rbp)        /* ZB                    */
        movq    %r14,%rax
        imulq   %r13,%rax              /* nx*ny = #planes       */
        movq    %rax,-128(%rbp)
        movq    %r8,-136(%rbp)
        movq    %r9,-144(%rbp)
.Lap_kl:
        movq    -144(%rbp),%rdi
        addq    $8,%rdi                /* v[c]   (c = k=1..)    */
        movq    -136(%rbp),%rsi        /* u[c-1]                */
        movq    -104(%rbp),%rdx
        leaq    .Lap_kl2(%rip),%r10
        jmp     .Lsub
.Lap_kl2:
        movq    -144(%rbp),%rdi        /* v[c]  (c = k=0..)     */
        movq    -136(%rbp),%rsi
        addq    $8,%rsi                /* u[c+1]                */
        movq    -104(%rbp),%rdx
        leaq    .Lap_kl3(%rip),%r10
        jmp     .Lsub
.Lap_kl3:
        movq    -112(%rbp),%rax
        addq    %rax,-136(%rbp)        /* next plane (u)        */
        addq    %rax,-144(%rbp)        /* next plane (v)        */
        subq    $1,-128(%rbp)
        jnz     .Lap_kl

.Lap_end:
        jmp     *%r11                  /* return to caller      */


        .section .rodata
        .p2align 3
.Lc6:
        .double 6.0
