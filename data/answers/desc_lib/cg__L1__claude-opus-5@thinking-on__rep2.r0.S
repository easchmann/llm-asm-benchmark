/* call-id: 909635 */
/* double cg(long nx, long ny, long nz, long iters,
             const double *b, double *x, double *work)                  */

        .text
        .globl  cg
        .type   cg, @function

/* ---------------------------------------------------------------------
   stack frame (relative to %rbp):
     -8    nx
    -16    ny
    -24    nz
    -32    ny*nz
    -40    n = nx*ny*nz
    -48    b
    -56    x
    -64    r      (work)
    -72    p      (work + n)
    -80    q      (work + 2n)
    -88    rr
    -96    alpha
   -104    rr_new
   -112    srcline
   -120    dstline
   -128    iteration counter
   -136    nz*8
   -144    ny*nz*8
   --------------------------------------------------------------------- */

cg:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        pushq   %rbp
        movq    %rsp, %rbp
        subq    $320, %rsp

        movq    %rdi, -8(%rbp)          /* nx    */
        movq    %rsi, -16(%rbp)         /* ny    */
        movq    %rdx, -24(%rbp)         /* nz    */
        movq    %rcx, -128(%rbp)        /* iters */
        movq    %r8,  -48(%rbp)         /* b     */
        movq    %r9,  -56(%rbp)         /* x     */

        movq    %rsi, %rax
        imulq   %rdx, %rax              /* ny*nz */
        movq    %rax, -32(%rbp)
        movq    %rax, %rcx
        shlq    $3, %rcx
        movq    %rcx, -144(%rbp)        /* ny*nz*8 */
        movq    %rdx, %rcx
        shlq    $3, %rcx
        movq    %rcx, -136(%rbp)        /* nz*8    */
        imulq   %rdi, %rax              /* n       */
        movq    %rax, -40(%rbp)

        movq    56(%rbp), %rbx          /* work */
        movq    %rbx, -64(%rbp)         /* r = work      */
        leaq    (%rbx,%rax,8), %rcx
        movq    %rcx, -72(%rbp)         /* p = work + n  */
        leaq    (%rcx,%rax,8), %rcx
        movq    %rcx, -80(%rbp)         /* q = work + 2n */

/* ---- q = A(x) ------------------------------------------------------ */
        movq    -56(%rbp), %r12
        movq    -80(%rbp), %r13
        call    .Lapply_A

/* ---- r = b ; r -= q ----------------------------------------------- */
        movq    -64(%rbp), %rdi
        movq    -48(%rbp), %rsi
        movq    -40(%rbp), %rdx
        call    .Lcopy_vec

        movq    -64(%rbp), %rdi
        movq    -80(%rbp), %rsi
        movq    -40(%rbp), %rdx
        call    .Lsub_vec

/* ---- p = r -------------------------------------------------------- */
        movq    -72(%rbp), %rdi
        movq    -64(%rbp), %rsi
        movq    -40(%rbp), %rdx
        call    .Lcopy_vec

/* ---- rr = r.r ----------------------------------------------------- */
        movq    -64(%rbp), %rdi
        movq    %rdi, %rsi
        movq    -40(%rbp), %rdx
        call    .Ldotp
        vmovsd  %xmm0, -88(%rbp)

/* ---- main loop ---------------------------------------------------- */
.Lmain_loop:
        movq    -128(%rbp), %rax
        testq   %rax, %rax
        jle     .Lfinish
        decq    %rax
        movq    %rax, -128(%rbp)

        /* q = A(p) */
        movq    -72(%rbp), %r12
        movq    -80(%rbp), %r13
        call    .Lapply_A

        /* pq = p.q */
        movq    -72(%rbp), %rdi
        movq    -80(%rbp), %rsi
        movq    -40(%rbp), %rdx
        call    .Ldotp

        /* alpha = rr / pq */
        vmovsd  -88(%rbp), %xmm1
        vdivsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, -96(%rbp)

        /* x = x + alpha*p */
        movq    -56(%rbp), %rdi
        movq    -72(%rbp), %rsi
        movq    -40(%rbp), %rdx
        vmovsd  -96(%rbp), %xmm0
        call    .Laxpy

        /* r = r + (-alpha)*q */
        movq    -64(%rbp), %rdi
        movq    -80(%rbp), %rsi
        movq    -40(%rbp), %rdx
        vmovsd  -96(%rbp), %xmm0
        vxorpd  .LCneg(%rip), %xmm0, %xmm0
        call    .Laxpy

        /* rr_new = r.r */
        movq    -64(%rbp), %rdi
        movq    %rdi, %rsi
        movq    -40(%rbp), %rdx
        call    .Ldotp
        vmovsd  %xmm0, -104(%rbp)

        /* beta = rr_new / rr ; p = r + beta*p */
        vdivsd  -88(%rbp), %xmm0, %xmm0
        movq    -72(%rbp), %rdi
        movq    -64(%rbp), %rsi
        movq    -40(%rbp), %rdx
        call    .Lxpby

        vmovsd  -104(%rbp), %xmm0
        vmovsd  %xmm0, -88(%rbp)
        jmp     .Lmain_loop

.Lfinish:
        vmovsd  -88(%rbp), %xmm0
        vzeroupper
        movq    %rbp, %rsp
        popq    %rbp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

/* =====================================================================
   .Lapply_A :  dst = A(src)
        %r12 = src, %r13 = dst
        clobbers rax,rcx,rdx,rsi,rdi,r8,r9,r10,r11,r14,r15,ymm0..ymm3
   ===================================================================== */
.Lapply_A:
        xorq    %r14, %r14              /* i */
.LaA_i:
        xorq    %r15, %r15              /* j */
.LaA_j:
        /* byte offset of line (i,j,0) */
        movq    %r14, %rax
        imulq   -16(%rbp), %rax
        addq    %r15, %rax
        imulq   -24(%rbp), %rax
        shlq    $3, %rax
        leaq    (%r12,%rax), %rsi
        movq    %rsi, -112(%rbp)        /* src line */
        leaq    (%r13,%rax), %rdi
        movq    %rdi, -120(%rbp)        /* dst line */

        /* interior line?  (1 <= i <= nx-2  and  1 <= j <= ny-2) */
        testq   %r14, %r14
        jz      .LaA_slow
        movq    -8(%rbp), %rax
        decq    %rax
        cmpq    %rax, %r14
        jge     .LaA_slow
        testq   %r15, %r15
        jz      .LaA_slow
        movq    -16(%rbp), %rax
        decq    %rax
        cmpq    %rax, %r15
        jge     .LaA_slow

        /* fast fused path */
        movq    -144(%rbp), %r9         /* +ny*nz*8 */
        movq    %r9, %r8
        negq    %r8                     /* -ny*nz*8 */
        movq    -136(%rbp), %r11        /* +nz*8    */
        movq    %r11, %r10
        negq    %r10                    /* -nz*8    */
        movq    -24(%rbp), %rdx
        call    .Lfast_line
        jmp     .LaA_next

.LaA_slow:
        /* dst = 6*src */
        movq    -120(%rbp), %rdi
        movq    -112(%rbp), %rsi
        movq    -24(%rbp), %rdx
        call    .Lscale6

        /* - u[i-1,j,k] */
        testq   %r14, %r14
        jz      .Lsl_1
        movq    -120(%rbp), %rdi
        movq    -112(%rbp), %rsi
        subq    -144(%rbp), %rsi
        movq    -24(%rbp), %rdx
        call    .Lsub_vec
.Lsl_1:
        /* - u[i+1,j,k] */
        movq    -8(%rbp), %rax
        decq    %rax
        cmpq    %rax, %r14
        jge     .Lsl_2
        movq    -120(%rbp), %rdi
        movq    -112(%rbp), %rsi
        addq    -144(%rbp), %rsi
        movq    -24(%rbp), %rdx
        call    .Lsub_vec
.Lsl_2:
        /* - u[i,j-1,k] */
        testq   %r15, %r15
        jz      .Lsl_3
        movq    -120(%rbp), %rdi
        movq    -112(%rbp), %rsi
        subq    -136(%rbp), %rsi
        movq    -24(%rbp), %rdx
        call    .Lsub_vec
.Lsl_3:
        /* - u[i,j+1,k] */
        movq    -16(%rbp), %rax
        decq    %rax
        cmpq    %rax, %r15
        jge     .Lsl_4
        movq    -120(%rbp), %rdi
        movq    -112(%rbp), %rsi
        addq    -136(%rbp), %rsi
        movq    -24(%rbp), %rdx
        call    .Lsub_vec
.Lsl_4:
        /* - u[i,j,k-1] for k = 1..nz-1 */
        movq    -24(%rbp), %rdx
        decq    %rdx
        jle     .LaA_next
        movq    -120(%rbp), %rdi
        addq    $8, %rdi
        movq    -112(%rbp), %rsi
        call    .Lsub_vec
        /* - u[i,j,k+1] for k = 0..nz-2 */
        movq    -120(%rbp), %rdi
        movq    -112(%rbp), %rsi
        addq    $8, %rsi
        movq    -24(%rbp), %rdx
        decq    %rdx
        call    .Lsub_vec

.LaA_next:
        incq    %r15
        cmpq    -16(%rbp), %r15
        jl      .LaA_j
        incq    %r14
        cmpq    -8(%rbp), %r14
        jl      .LaA_i
        ret

/* =====================================================================
   .Lfast_line : one interior line, all i/j neighbours present
        %rdi = dst line, %rsi = src line, %rdx = nz
        %r8 = -ny*nz*8, %r9 = +ny*nz*8, %r10 = -nz*8, %r11 = +nz*8
        clobbers rax,rcx,rdx,rsi,rdi,ymm0,ymm3
   ===================================================================== */
.Lfast_line:
        vbroadcastsd .LC6(%rip), %ymm3

        /* k = 0 */
        vmulsd  (%rsi), %xmm3, %xmm0
        vsubsd  (%rsi,%r8), %xmm0, %xmm0
        vsubsd  (%rsi,%r9), %xmm0, %xmm0
        vsubsd  (%rsi,%r10), %xmm0, %xmm0
        vsubsd  (%rsi,%r11), %xmm0, %xmm0
        cmpq    $1, %rdx
        je      .Lfl_st0
        vsubsd  8(%rsi), %xmm0, %xmm0
.Lfl_st0:
        vmovsd  %xmm0, (%rdi)
        cmpq    $1, %rdx
        je      .Lfl_done

        /* k = nz-1 */
        leaq    -8(,%rdx,8), %rax
        leaq    (%rsi,%rax), %rcx
        vmulsd  (%rcx), %xmm3, %xmm0
        vsubsd  (%rcx,%r8), %xmm0, %xmm0
        vsubsd  (%rcx,%r9), %xmm0, %xmm0
        vsubsd  (%rcx,%r10), %xmm0, %xmm0
        vsubsd  (%rcx,%r11), %xmm0, %xmm0
        vsubsd  -8(%rcx), %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi,%rax)

        /* k = 1 .. nz-2 */
        subq    $2, %rdx
        jle     .Lfl_done
        addq    $8, %rsi
        addq    $8, %rdi
.Lfl_v4:
        cmpq    $4, %rdx
        jb      .Lfl_tail
        vmulpd  (%rsi), %ymm3, %ymm0
        vsubpd  (%rsi,%r8), %ymm0, %ymm0
        vsubpd  (%rsi,%r9), %ymm0, %ymm0
        vsubpd  (%rsi,%r10), %ymm0, %ymm0
        vsubpd  (%rsi,%r11), %ymm0, %ymm0
        vsubpd  -8(%rsi), %ymm0, %ymm0
        vsubpd  8(%rsi), %ymm0, %ymm0
        vmovupd %ymm0, (%rdi)
        addq    $32, %rsi
        addq    $32, %rdi
        subq    $4, %rdx
        jmp     .Lfl_v4
.Lfl_tail:
        testq   %rdx, %rdx
        jz      .Lfl_done
.Lfl_s1:
        vmulsd  (%rsi), %xmm3, %xmm0
        vsubsd  (%rsi,%r8), %xmm0, %xmm0
        vsubsd  (%rsi,%r9), %xmm0, %xmm0
        vsubsd  (%rsi,%r10), %xmm0, %xmm0
        vsubsd  (%rsi,%r11), %xmm0, %xmm0
        vsubsd  -8(%rsi), %xmm0, %xmm0
        vsubsd  8(%rsi), %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rsi
        addq    $8, %rdi
        decq    %rdx
        jnz     .Lfl_s1
.Lfl_done:
        ret

/* =====================================================================
   .Lscale6 : dst[i] = 6 * src[i]
        rdi = dst, rsi = src, rdx = count
   ===================================================================== */
.Lscale6:
        vbroadcastsd .LC6(%rip), %ymm1
        xorq    %rax, %rax
        movq    %rdx, %rcx
        andq    $-4, %rcx
        jz      .Ls6_tail
.Ls6_v:
        vmulpd  (%rsi,%rax,8), %ymm1, %ymm0
        vmovupd %ymm0, (%rdi,%rax,8)
        addq    $4, %rax
        cmpq    %rcx, %rax
        jb      .Ls6_v
.Ls6_tail:
        cmpq    %rdx, %rax
        jae     .Ls6_done
.Ls6_s:
        vmulsd  (%rsi,%rax,8), %xmm1, %xmm0
        vmovsd  %xmm0, (%rdi,%rax,8)
        incq    %rax
        cmpq    %rdx, %rax
        jb      .Ls6_s
.Ls6_done:
        ret

/* =====================================================================
   .Lsub_vec : dst[i] -= src[i]
        rdi = dst, rsi = src, rdx = count
   ===================================================================== */
.Lsub_vec:
        xorq    %rax, %rax
        movq    %rdx, %rcx
        andq    $-4, %rcx
        jz      .Lsv_tail
.Lsv_v:
        vmovupd (%rdi,%rax,8), %ymm0
        vsubpd  (%rsi,%rax,8), %ymm0, %ymm0
        vmovupd %ymm0, (%rdi,%rax,8)
        addq    $4, %rax
        cmpq    %rcx, %rax
        jb      .Lsv_v
.Lsv_tail:
        cmpq    %rdx, %rax
        jae     .Lsv_done
.Lsv_s:
        vmovsd  (%rdi,%rax,8), %xmm0
        vsubsd  (%rsi,%rax,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi,%rax,8)
        incq    %rax
        cmpq    %rdx, %rax
        jb      .Lsv_s
.Lsv_done:
        ret

/* =====================================================================
   .Lcopy_vec : dst[i] = src[i]
        rdi = dst, rsi = src, rdx = count
   ===================================================================== */
.Lcopy_vec:
        xorq    %rax, %rax
        movq    %rdx, %rcx
        andq    $-4, %rcx
        jz      .Lcv_tail
.Lcv_v:
        vmovupd (%rsi,%rax,8), %ymm0
        vmovupd %ymm0, (%rdi,%rax,8)
        addq    $4, %rax
        cmpq    %rcx, %rax
        jb      .Lcv_v
.Lcv_tail:
        cmpq    %rdx, %rax
        jae     .Lcv_done
.Lcv_s:
        vmovsd  (%rsi,%rax,8), %xmm0
        vmovsd  %xmm0, (%rdi,%rax,8)
        incq    %rax
        cmpq    %rdx, %rax
        jb      .Lcv_s
.Lcv_done:
        ret

/* =====================================================================
   .Laxpy : dst[i] = dst[i] + s*src[i]
        rdi = dst, rsi = src, rdx = count, xmm0 = s
   ===================================================================== */
.Laxpy:
        vbroadcastsd %xmm0, %ymm2
        xorq    %rax, %rax
        movq    %rdx, %rcx
        andq    $-4, %rcx
        jz      .Lax_tail
.Lax_v:
        vmovupd (%rsi,%rax,8), %ymm1
        vmulpd  %ymm2, %ymm1, %ymm1
        vaddpd  (%rdi,%rax,8), %ymm1, %ymm1
        vmovupd %ymm1, (%rdi,%rax,8)
        addq    $4, %rax
        cmpq    %rcx, %rax
        jb      .Lax_v
.Lax_tail:
        cmpq    %rdx, %rax
        jae     .Lax_done
.Lax_s:
        vmovsd  (%rsi,%rax,8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  (%rdi,%rax,8), %xmm1, %xmm1
        vmovsd  %xmm1, (%rdi,%rax,8)
        incq    %rax
        cmpq    %rdx, %rax
        jb      .Lax_s
.Lax_done:
        ret

/* =====================================================================
   .Lxpby : dst[i] = src[i] + s*dst[i]
        rdi = dst, rsi = src, rdx = count, xmm0 = s
   ===================================================================== */
.Lxpby:
        vbroadcastsd %xmm0, %ymm2
        xorq    %rax, %rax
        movq    %rdx, %rcx
        andq    $-4, %rcx
        jz      .Lxp_tail
.Lxp_v:
        vmovupd (%rdi,%rax,8), %ymm1
        vmulpd  %ymm2, %ymm1, %ymm1
        vaddpd  (%rsi,%rax,8), %ymm1, %ymm1
        vmovupd %ymm1, (%rdi,%rax,8)
        addq    $4, %rax
        cmpq    %rcx, %rax
        jb      .Lxp_v
.Lxp_tail:
        cmpq    %rdx, %rax
        jae     .Lxp_done
.Lxp_s:
        vmovsd  (%rdi,%rax,8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  (%rsi,%rax,8), %xmm1, %xmm1
        vmovsd  %xmm1, (%rdi,%rax,8)
        incq    %rax
        cmpq    %rdx, %rax
        jb      .Lxp_s
.Lxp_done:
        ret

/* =====================================================================
   .Ldotp : returns a.b in xmm0
        rdi = a, rsi = b, rdx = count
   ===================================================================== */
.Ldotp:
        vxorpd  %ymm0, %ymm0, %ymm0
        xorq    %rax, %rax
        movq    %rdx, %rcx
        andq    $-4, %rcx
        jz      .Ldp_hsum
.Ldp_v:
        vmovupd (%rdi,%rax,8), %ymm1
        vmulpd  (%rsi,%rax,8), %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    $4, %rax
        cmpq    %rcx, %rax
        jb      .Ldp_v
.Ldp_hsum:
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0
        cmpq    %rdx, %rax
        jae     .Ldp_done
.Ldp_s:
        vmovsd  (%rdi,%rax,8), %xmm1
        vmulsd  (%rsi,%rax,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        incq    %rax
        cmpq    %rdx, %rax
        jb      .Ldp_s
.Ldp_done:
        ret

        .size   cg, .-cg

        .section .rodata.cst16,"a",@progbits
        .align  16
.LC6:
        .quad   0x4018000000000000      /* 6.0 */
        .quad   0x4018000000000000
        .align  16
.LCneg:
        .quad   0x8000000000000000
        .quad   0x0000000000000000
