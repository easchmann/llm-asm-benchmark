/* call-id: 050228 */
/* double cg(long nx, long ny, long nz, long iters,
             const double *b, double *x, double *work)            */

        .text
        .globl  cg
        .type   cg, @function

/* ---- stack frame (all offsets below the 5 pushed callee regs) ----
   -48 nx     -56 ny     -64 nz     -72 iters
   -80 b      -88 x      -96 n      -104 r
   -112 p     -120 Ap    -128 rr    -136 pAp
   -144 alpha -152 rrnew -160 beta
*/

cg:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $176, %rsp

        movq    %rdi, -48(%rbp)         /* nx    */
        movq    %rsi, -56(%rbp)         /* ny    */
        movq    %rdx, -64(%rbp)         /* nz    */
        movq    %rcx, -72(%rbp)         /* iters */
        movq    %r8,  -80(%rbp)         /* b     */
        movq    %r9,  -88(%rbp)         /* x     */

        /* n = nx*ny*nz */
        movq    %rdi, %rax
        imulq   %rsi, %rax
        imulq   %rdx, %rax
        movq    %rax, -96(%rbp)

        /* r = work, p = work+n, Ap = work+2n */
        movq    16(%rbp), %rbx          /* work */
        movq    %rbx, -104(%rbp)
        leaq    (%rbx,%rax,8), %rcx
        movq    %rcx, -112(%rbp)
        leaq    (%rcx,%rax,8), %rcx
        movq    %rcx, -120(%rbp)

        /* ---------------- r = A*x ---------------- */
        movq    -88(%rbp), %rdi
        movq    -104(%rbp), %rsi
        call    apply_A

        /* ---------------- r = b - r ;  p = r ---------------- */
        movq    -104(%rbp), %rdi        /* r */
        movq    -80(%rbp), %rsi         /* b */
        movq    -112(%rbp), %rdx        /* p */
        movq    -96(%rbp), %r8          /* n */
        movq    %r8, %r9
        andq    $-4, %r9
        xorq    %rax, %rax
.Lsub4:
        cmpq    %r9, %rax
        jge     .Lsub4e
        vmovupd (%rsi,%rax,8), %ymm0
        vsubpd  (%rdi,%rax,8), %ymm0, %ymm0
        vmovupd %ymm0, (%rdi,%rax,8)
        vmovupd %ymm0, (%rdx,%rax,8)
        addq    $4, %rax
        jmp     .Lsub4
.Lsub4e:
.Lsub1:
        cmpq    %r8, %rax
        jge     .Lsub1e
        vmovsd  (%rsi,%rax,8), %xmm0
        vsubsd  (%rdi,%rax,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi,%rax,8)
        vmovsd  %xmm0, (%rdx,%rax,8)
        incq    %rax
        jmp     .Lsub1
.Lsub1e:

        /* rr = r.r */
        movq    -104(%rbp), %rdi
        movq    -104(%rbp), %rsi
        movq    -96(%rbp), %rdx
        call    dotprod
        vmovsd  %xmm0, -128(%rbp)

        movq    -72(%rbp), %r15         /* iteration counter */
.Literloop:
        testq   %r15, %r15
        jle     .Ldone

        /* Ap = A*p */
        movq    -112(%rbp), %rdi
        movq    -120(%rbp), %rsi
        call    apply_A

        /* pAp = p.Ap */
        movq    -112(%rbp), %rdi
        movq    -120(%rbp), %rsi
        movq    -96(%rbp), %rdx
        call    dotprod
        vmovsd  %xmm0, -136(%rbp)

        /* alpha = rr / pAp */
        vmovsd  -128(%rbp), %xmm1
        vdivsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, -144(%rbp)

        /* x += alpha*p ;  r -= alpha*Ap */
        movq    -88(%rbp), %rdi         /* x  */
        movq    -112(%rbp), %rsi        /* p  */
        movq    -104(%rbp), %rdx        /* r  */
        movq    -120(%rbp), %rcx        /* Ap */
        movq    -96(%rbp), %r8
        vbroadcastsd -144(%rbp), %ymm3
        movq    %r8, %r9
        andq    $-4, %r9
        xorq    %rax, %rax
.Lax4:
        cmpq    %r9, %rax
        jge     .Lax4e
        vmovupd (%rsi,%rax,8), %ymm1
        vmulpd  %ymm3, %ymm1, %ymm1
        vaddpd  (%rdi,%rax,8), %ymm1, %ymm1
        vmovupd %ymm1, (%rdi,%rax,8)
        vmovupd (%rcx,%rax,8), %ymm2
        vmulpd  %ymm3, %ymm2, %ymm2
        vmovupd (%rdx,%rax,8), %ymm0
        vsubpd  %ymm2, %ymm0, %ymm0
        vmovupd %ymm0, (%rdx,%rax,8)
        addq    $4, %rax
        jmp     .Lax4
.Lax4e:
.Lax1:
        cmpq    %r8, %rax
        jge     .Lax1e
        vmovsd  (%rsi,%rax,8), %xmm1
        vmulsd  %xmm3, %xmm1, %xmm1
        vaddsd  (%rdi,%rax,8), %xmm1, %xmm1
        vmovsd  %xmm1, (%rdi,%rax,8)
        vmovsd  (%rcx,%rax,8), %xmm2
        vmulsd  %xmm3, %xmm2, %xmm2
        vmovsd  (%rdx,%rax,8), %xmm0
        vsubsd  %xmm2, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdx,%rax,8)
        incq    %rax
        jmp     .Lax1
.Lax1e:

        /* rrnew = r.r */
        movq    -104(%rbp), %rdi
        movq    -104(%rbp), %rsi
        movq    -96(%rbp), %rdx
        call    dotprod
        vmovsd  %xmm0, -152(%rbp)

        /* beta = rrnew / rr ; rr = rrnew */
        vmovsd  -128(%rbp), %xmm1
        vdivsd  %xmm1, %xmm0, %xmm2
        vmovsd  %xmm0, -128(%rbp)
        vmovsd  %xmm2, -160(%rbp)

        /* p = r + beta*p */
        movq    -104(%rbp), %rdi
        movq    -112(%rbp), %rsi
        movq    -96(%rbp), %r8
        vbroadcastsd -160(%rbp), %ymm3
        movq    %r8, %r9
        andq    $-4, %r9
        xorq    %rax, %rax
.Lp4:
        cmpq    %r9, %rax
        jge     .Lp4e
        vmovupd (%rsi,%rax,8), %ymm0
        vmulpd  %ymm3, %ymm0, %ymm0
        vaddpd  (%rdi,%rax,8), %ymm0, %ymm0
        vmovupd %ymm0, (%rsi,%rax,8)
        addq    $4, %rax
        jmp     .Lp4
.Lp4e:
.Lp1:
        cmpq    %r8, %rax
        jge     .Lp1e
        vmovsd  (%rsi,%rax,8), %xmm0
        vmulsd  %xmm3, %xmm0, %xmm0
        vaddsd  (%rdi,%rax,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi,%rax,8)
        incq    %rax
        jmp     .Lp1
.Lp1e:

        decq    %r15
        jmp     .Literloop

.Ldone:
        vmovsd  -128(%rbp), %xmm0
        vzeroupper
        addq    $176, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   cg, .-cg

/* ================================================================
   dotprod:  rdi = a, rsi = b, rdx = n   ->  xmm0 = sum a[i]*b[i]
   clobbers rax, r9, ymm0,1,2,4
   ================================================================ */
        .type   dotprod, @function
dotprod:
        vxorpd  %xmm0, %xmm0, %xmm0
        vxorpd  %xmm4, %xmm4, %xmm4
        xorq    %rax, %rax
        movq    %rdx, %r9
        andq    $-8, %r9
.Ldp8:
        cmpq    %r9, %rax
        jge     .Ldp8e
        vmovupd (%rdi,%rax,8), %ymm1
        vmulpd  (%rsi,%rax,8), %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd 32(%rdi,%rax,8), %ymm2
        vmulpd  32(%rsi,%rax,8), %ymm2, %ymm2
        vaddpd  %ymm2, %ymm4, %ymm4
        addq    $8, %rax
        jmp     .Ldp8
.Ldp8e:
        vaddpd  %ymm4, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
.Ldp1:
        cmpq    %rdx, %rax
        jge     .Ldp1e
        vmovsd  (%rdi,%rax,8), %xmm1
        vmulsd  (%rsi,%rax,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        incq    %rax
        jmp     .Ldp1
.Ldp1e:
        ret
        .size   dotprod, .-dotprod

/* ================================================================
   apply_A:  rdi = u (input), rsi = out
   out = A*u  for the 7-point Laplacian, zero outside the grid.
   nx, ny, nz are read from the caller's frame through rbp.
   clobbers rax,rbx,rcx,rdx,r8,r9,r10,r11,r12,r13,r14, ymm0,1,5
   ================================================================ */
        .type   apply_A, @function
apply_A:
        movq    -64(%rbp), %r12         /* nz */
        movq    -56(%rbp), %r13         /* ny */
        movq    -48(%rbp), %r14         /* nx */

        xorq    %r10, %r10              /* i */
.LAi:
        cmpq    %r14, %r10
        jge     .LAie
        xorq    %r11, %r11              /* j */
.LAj:
        cmpq    %r13, %r11
        jge     .LAje

        /* base = (i*ny + j)*nz */
        movq    %r10, %rax
        imulq   %r13, %rax
        addq    %r11, %rax
        imulq   %r12, %rax
        leaq    (%rdi,%rax,8), %rbx     /* u   row */
        leaq    (%rsi,%rax,8), %rcx     /* out row */

        /* ---- diagonal (6*u) and k-1 / k+1 neighbours ---- */
        vmovsd  .Lsix(%rip), %xmm1
        vmovsd  (%rbx), %xmm0
        vmulsd  %xmm1, %xmm0, %xmm0
        cmpq    $1, %r12
        je      .Lkonly
        vsubsd  8(%rbx), %xmm0, %xmm0
.Lkonly:
        vmovsd  %xmm0, (%rcx)
        cmpq    $1, %r12
        je      .Lkdone

        movq    %r12, %rax
        decq    %rax                    /* k = nz-1 */
        vmovsd  (%rbx,%rax,8), %xmm0
        vmulsd  %xmm1, %xmm0, %xmm0
        vsubsd  -8(%rbx,%rax,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%rcx,%rax,8)

        cmpq    $2, %r12
        jle     .Lkdone

        vbroadcastsd .Lsix(%rip), %ymm5
        movq    %r12, %r9
        decq    %r9                     /* exclusive end = nz-1 */
        movq    %r9, %r8
        subq    $3, %r8
        movq    $1, %rax
.LAkv:
        cmpq    %r8, %rax
        jge     .LAkve
        vmovupd (%rbx,%rax,8), %ymm0
        vmulpd  %ymm5, %ymm0, %ymm0
        vsubpd  -8(%rbx,%rax,8), %ymm0, %ymm0
        vsubpd  8(%rbx,%rax,8), %ymm0, %ymm0
        vmovupd %ymm0, (%rcx,%rax,8)
        addq    $4, %rax
        jmp     .LAkv
.LAkve:
.LAks:
        cmpq    %r9, %rax
        jge     .Lkdone
        vmovsd  .Lsix(%rip), %xmm1
        vmovsd  (%rbx,%rax,8), %xmm0
        vmulsd  %xmm1, %xmm0, %xmm0
        vsubsd  -8(%rbx,%rax,8), %xmm0, %xmm0
        vsubsd  8(%rbx,%rax,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%rcx,%rax,8)
        incq    %rax
        jmp     .LAks
.Lkdone:

        /* ---- j-1 neighbour row ---- */
        testq   %r11, %r11
        jz      .Lnojm
        movq    %r12, %rax
        negq    %rax
        leaq    (%rbx,%rax,8), %rdx
        call    sub_row
.Lnojm:
        /* ---- j+1 neighbour row ---- */
        leaq    1(%r11), %rax
        cmpq    %r13, %rax
        jge     .Lnojp
        leaq    (%rbx,%r12,8), %rdx
        call    sub_row
.Lnojp:
        /* ---- i-1 neighbour row ---- */
        testq   %r10, %r10
        jz      .Lnoim
        movq    %r13, %rax
        imulq   %r12, %rax
        negq    %rax
        leaq    (%rbx,%rax,8), %rdx
        call    sub_row
.Lnoim:
        /* ---- i+1 neighbour row ---- */
        leaq    1(%r10), %rax
        cmpq    %r14, %rax
        jge     .Lnoip
        movq    %r13, %rax
        imulq   %r12, %rax
        leaq    (%rbx,%rax,8), %rdx
        call    sub_row
.Lnoip:
        incq    %r11
        jmp     .LAj
.LAje:
        incq    %r10
        jmp     .LAi
.LAie:
        ret
        .size   apply_A, .-apply_A

/* ================================================================
   sub_row:  out_row[k] -= src_row[k]  for k = 0..nz-1
   rcx = out row, rdx = src row, r12 = nz ; clobbers rax, r8, ymm0
   ================================================================ */
        .type   sub_row, @function
sub_row:
        xorq    %rax, %rax
        movq    %r12, %r8
        andq    $-4, %r8
.Lsr4:
        cmpq    %r8, %rax
        jge     .Lsr4e
        vmovupd (%rcx,%rax,8), %ymm0
        vsubpd  (%rdx,%rax,8), %ymm0, %ymm0
        vmovupd %ymm0, (%rcx,%rax,8)
        addq    $4, %rax
        jmp     .Lsr4
.Lsr4e:
.Lsr1:
        cmpq    %r12, %rax
        jge     .Lsr1e
        vmovsd  (%rcx,%rax,8), %xmm0
        vsubsd  (%rdx,%rax,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%rcx,%rax,8)
        incq    %rax
        jmp     .Lsr1
.Lsr1e:
        ret
        .size   sub_row, .-sub_row

        .section .rodata
        .align  8
.Lsix:  .double 6.0

        .section .note.GNU-stack,"",@progbits
