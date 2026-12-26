.globl cg
.text

// double cg(long nx, long ny, long nz, long iters,
//           const double *b, double *x, double *work)
// rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, 8(%rsp)=work

cg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $48, %rsp          // align stack to 16 and reserve local space

    // Save arguments in callee-saved registers
    movq    %rdi, %r12        // nx
    movq    %rsi, %r13        // ny
    movq    %rdx, %r14        // nz
    movq    %rcx, %r15        // iters
    movq    %r8, %rbx         // b
    movq    %r9, %rbp         // x

    // Work pointer at 16(%rbp) after prologue? Actually original arg at 8(%rsp) before pushes.
    // At function entry: rsp+8 has work (because return address at rsp). After our pushes:
    // original rsp+8 = current rsp+8+6*8+48 = current rsp+104. Let's compute:
    // Before sub: after 6 pushes, rsp' = rsp-48. Then sub $48 => rsp'' = rsp-96.
    // So original rsp+8 = rsp''+96+8 = rsp''+104.
    movq    104(%rsp), %r11   // work

    // Compute N = nx*ny*nz
    movq    %r12, %rax
    imulq   %r13, %rax
    imulq   %r14, %rax
    movq    %rax, -8(%rbp)    // N stored at rbp-8

    // Base pointers to work segments
    movq    %r11, %rsi        // r = work
    movq    -8(%rbp), %rcx
    leaq    (%r11,%rcx,8), %rdi   // p = work + N*8
    leaq    (%r11,%rcx,8), %rdx
    addq    %rcx, %rdx
    leaq    (%rdx,%rcx,8), %r8    // Ap = work + 2*N*8

    // ---- Step 1: compute Ap = A*x ----
    xorl    %eax, %eax        // i = 0
.Li_loop:
    cmpq    %r12, %rax
    jge     .Li_done
    xorl    %r9d, %r9d        // j = 0
.Lj_loop:
    cmpq    %r13, %r9
    jge     .Lj_done
    xorl    %r10d, %r10d      // k = 0
.Lk_loop:
    cmpq    %r14, %r10
    jge     .Lk_done

    // idx = (i*ny + j)*nz + k
    movq    %rax, %rcx
    imulq   %r13, %rcx
    addq    %r9, %rcx
    imulq   %r14, %rcx
    addq    %r10, %rcx

    // Load x[idx] compute 6*x
    vmovsd  (%rbp,%rcx,8), %xmm0
    vaddsd  %xmm0, %xmm0, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm1, %xmm2    // 6*x

    // i-1 neighbor
    testq   %rax, %rax
    jz      .Lno_im1
    movq    %rax, %rcx
    decq    %rcx
    imulq   %r13, %rcx
    addq    %r9, %rcx
    imulq   %r14, %rcx
    addq    %r10, %rcx
    vmovsd  (%rbp,%rcx,8), %xmm0
    vsubsd  %xmm0, %xmm2, %xmm2
.Lno_im1:

    // i+1 neighbor
    leaq    -1(%r12), %rdx
    cmpq    %rdx, %rax
    jge     .Lno_ip1
    movq    %rax, %rcx
    incq    %rcx
    imulq   %r13, %rcx
    addq    %r9, %rcx
    imulq   %r14, %rcx
    addq    %r10, %rcx
    vmovsd  (%rbp,%rcx,8), %xmm0
    vsubsd  %xmm0, %xmm2, %xmm2
.Lno_ip1:

    // j-1 neighbor
    testq   %r9, %r9
    jz      .Lno_jm1
    movq    %rax, %rcx
    imulq   %r13, %rcx
    leaq    -1(%r9), %rdx
    addq    %rdx, %rcx
    imulq   %r14, %rcx
    addq    %r10, %rcx
    vmovsd  (%rbp,%rcx,8), %xmm0
    vsubsd  %xmm0, %xmm2, %xmm2
.Lno_jm1:

    // j+1 neighbor
    leaq    -1(%r13), %rdx
    cmpq    %rdx, %r9
    jge     .Lno_jp1
    movq    %rax, %rcx
    imulq   %r13, %rcx
    leaq    1(%r9), %rdx
    addq    %rdx, %rcx
    imulq   %r14, %rcx
    addq    %r10, %rcx
    vmovsd  (%rbp,%rcx,8), %xmm0
    vsubsd  %xmm0, %xmm2, %xmm2
.Lno_jp1:

    // k-1 neighbor
    testq   %r10, %r10
    jz      .Lno_km1
    movq    %rax, %rcx
    imulq   %r13, %rcx
    addq    %r9, %rcx
    imulq   %r14, %rcx
    leaq    -1(%r10), %rdx
    addq    %rdx, %rcx
    vmovsd  (%rbp,%rcx,8), %xmm0
    vsubsd  %xmm0, %xmm2, %xmm2
.Lno_km1:

    // k+1 neighbor
    leaq    -1(%r14), %rdx
    cmpq    %rdx, %r10
    jge     .Lno_kp1
    movq    %rax, %rcx
    imulq   %r13, %rcx
    addq    %r9, %rcx
    imulq   %r14, %rcx
    leaq    1(%r10), %rdx
    addq    %rdx, %rcx
    vmovsd  (%rbp,%rcx,8), %xmm0
    vsubsd  %xmm0, %xmm2, %xmm2
.Lno_kp1:

    // store Ap[idx]
    movq    %rax, %rcx
    imulq   %r13, %rcx
    addq    %r9, %rcx
    imulq   %r14, %rcx
    addq    %r10, %rcx
    movq    -8(%rbp), %rdx
    leaq    (%r11,%rdx,8), %rdx
    addq    %rdx, %rdx
    addq    %rdx, %rdx        // wait, must add rdx 3 times? Better:
    movq    %rdx, %rsi        // save
    // Actually easier: compute Ap pointer again.
    movq    %r11, %rdx
    movq    -8(%rbp), %rax
    leaq    (%rdx,%rax,8), %rdx
    addq    %rax, %rdx
    leaq    (%rdx,%rax,8), %rdx
    vmovsd  %xmm2, (%rdx,%rcx,8)

    incq    %r10
    jmp     .Lk_loop
.Lk_done:
    incq    %r9
    jmp     .Lj_loop
.Lj_done:
    incq    %rax
    jmp     .Li_loop
.Li_done:

    // ---- Step 2: r = b - Ap ----
    movq    -8(%rbp), %rcx   // N
    movq    %r11, %rdi       // r
    movq    %rbx, %rsi       // b
    movq    %r11, %rdx
    movq    -8(%rbp), %rax
    leaq    (%rdx,%rax,8), %rdx
    addq    %rax, %rdx
    leaq    (%rdx,%rax,8), %rdx // Ap
    xorl    %eax, %eax
.Lr_loop:
    cmpq    %rax, %rcx
    je      .Lr_done
    vmovsd  (%rsi,%rax,8), %xmm0
    vmovsd  (%rdx,%rax,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rax,8)
    incq    %rax
    jmp     .Lr_loop
.Lr_done:

    // ---- Step 3: p = r ----
    movq    -8(%rbp), %rcx
    movq    %r11, %rsi       // r
    movq    %r11, %rdi
    leaq    (%rdi,%rcx,8), %rdi // p
    xorl    %eax, %eax
.Lp_copy:
    cmpq    %rax, %rcx
    je      .Lp_done
    vmovsd  (%rsi,%rax,8), %xmm0
    vmovsd  %xmm0, (%rdi,%rax,8)
    incq    %rax
    jmp     .Lp_copy
.Lp_done:

    // ---- Step 4: rho = r^T r ----
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    -8(%rbp), %rcx
    movq    %r11, %rsi
    xorl    %eax, %eax
.Lrho_loop:
    cmpq    %rax, %rcx
    je      .Lrho_done
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %rax
    jmp     .Lrho_loop
.Lrho_done:
    vmovsd  %xmm0, -16(%rbp)   // rho_old

    testq   %r15, %r15
    jle     .Lreturn

.Liter_loop:
    // ---- compute Ap = A*p ----
    // zero Ap
    movq    -8(%rbp), %rcx
    movq    %r11, %rdi
    movq    -8(%rbp), %rax
    leaq    (%rdi,%rax,8), %rdi
    addq    %rax, %rdi
    leaq    (%rdi,%rax,8), %rdi // Ap
    pxor    %xmm0, %xmm0
    movq    %rcx, %rax
.Lzero2:
    testq   %rax, %rax
    jle     .Lzero2_done
    movups  %xmm0, (%rdi)
    movups  %xmm0, 16(%rdi)
    addq    $32, %rdi
    subq    $4, %rax
    jmp     .Lzero2
.Lzero2_done:

    // p pointer = work + N*8
    movq    %r11, %rbp
    movq    -8(%rbp), %rcx
    leaq    (%rbp,%rcx,8), %rbp   // p

    // triple loop
    xorl    %eax, %eax      // i
.Li2_loop:
    cmpq    %r12, %rax
    jge     .Li2_done
    xorl    %r9d, %r9d      // j
.Lj2_loop:
    cmpq    %r13, %r9
    jge     .Lj2_done
    xorl    %r10d, %r10d    // k
.Lk2_loop:
    cmpq    %r14, %r10
    jge     .Lk2_done

    movq    %rax, %rcx
    imulq   %r13, %rcx
    addq    %r9, %rcx
    imulq   %r14, %rcx
    addq    %r10, %rcx
    vmovsd  (%rbp,%rcx,8), %xmm0
    vaddsd  %xmm0, %xmm0, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm1, %xmm2    // 6*p

    // i-1
    testq   %rax, %rax
    jz      .Lno_im1_2
    movq    %rax, %rcx
    decq    %rcx
    imulq   %r13, %rcx
    addq    %r9, %rcx
    imulq   %r14, %rcx
    addq    %r10, %rcx
    vmovsd  (%rbp,%rcx,8), %xmm0
    vsubsd  %xmm0, %xmm2, %xmm2
.Lno_im1_2:

    // i+1
    leaq    -1(%r12), %rdx
    cmpq    %rdx, %rax
    jge     .Lno_ip1_2
    movq    %rax, %rcx
    incq    %rcx
    imulq   %r13, %rcx
    addq    %r9, %rcx
    imulq   %r14, %rcx
    addq    %r10, %rcx
    vmovsd  (%rbp,%rcx,8), %xmm0
    vsubsd  %xmm0, %xmm2, %xmm2
.Lno_ip1_2:

    // j-1
    testq   %r9, %r9
    jz      .Lno_jm1_2
    movq    %rax, %rcx
    imulq   %r13, %rcx
    leaq    -1(%r9), %rdx
    addq    %rdx, %rcx
    imulq   %r14, %rcx
    addq    %r10, %rcx
    vmovsd  (%rbp,%rcx,8), %xmm0
    vsubsd  %xmm0, %xmm2, %xmm2
.Lno_jm1_2:

    // j+1
    leaq    -1(%r13), %rdx
    cmpq    %rdx, %r9
    jge     .Lno_jp1_2
    movq    %rax, %rcx
    imulq   %r13, %rcx
    leaq    1(%r9), %rdx
    addq    %rdx, %rcx
    imulq   %r14, %rcx
    addq    %r10, %rcx
    vmovsd  (%rbp,%rcx,8), %xmm0
    vsubsd  %xmm0, %xmm2, %xmm2
.Lno_jp1_2:

    // k-1
    testq   %r10, %r10
    jz      .Lno_km1_2
    movq    %rax, %rcx
    imulq   %r13, %rcx
    addq    %r9, %rcx
    imulq   %r14, %rcx
    leaq    -1(%r10), %rdx
    addq    %rdx, %rcx
    vmovsd  (%rbp,%rcx,8), %xmm0
    vsubsd  %xmm0, %xmm2, %xmm2
.Lno_km1_2:

    // k+1
    leaq    -1(%r14), %rdx
    cmpq    %rdx, %r10
    jge     .Lno_kp1_2
    movq    %rax, %rcx
    imulq   %r13, %rcx
    addq    %r9, %rcx
    imulq   %r14, %rcx
    leaq    1(%r10), %rdx
    addq    %rdx, %rcx
    vmovsd  (%rbp,%rcx,8), %xmm0
    vsubsd  %xmm0, %xmm2, %xmm2
.Lno_kp1_2:

    // store Ap[idx]
    movq    %rax, %rcx
    imulq   %r13, %rcx
    addq    %r9, %rcx
    imulq   %r14, %rcx
    addq    %r10, %rcx
    movq    %r11, %rdx
    movq    -8(%rbp), %rax
    leaq    (%rdx,%rax,8), %rdx
    addq    %rax, %rdx
    leaq    (%rdx,%rax,8), %rdx
    vmovsd  %xmm2, (%rdx,%rcx,8)

    incq    %r10
    jmp     .Lk2_loop
.Lk2_done:
    incq    %r9
    jmp     .Lj2_loop
.Lj2_done:
    incq    %rax
    jmp     .Li2_loop
.Li2_done:

    // ---- pAp = p^T Ap ----
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    -8(%rbp), %rcx
    movq    %r11, %rsi
    leaq    (%rsi,%rcx,8), %rsi // p
    movq    %r11, %rdi
    movq    -8(%rbp), %rax
    leaq    (%rdi,%rax,8), %rdi
    addq    %rax, %rdi
    leaq    (%rdi,%rax,8), %rdi // Ap
    xorl    %eax, %eax
.LpAp_loop:
    cmpq    %rax, %rcx
    je      .LpAp_done
    vmovsd  (%rsi,%rax,8), %xmm1
    vmovsd  (%rdi,%rax,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    incq    %rax
    jmp     .LpAp_loop
.LpAp_done:

    // alpha = rho_old / pAp
    vmovsd  -16(%rbp), %xmm1
    vdivsd  %xmm0, %xmm1, %xmm2
    vmovsd  %xmm2, -24(%rbp)

    // x = x + alpha*p
    movq    -8(%rbp), %rcx
    movq    %r11, %rsi
    leaq    (%rsi,%rcx,8), %rsi // p
    xorl    %eax, %eax
.Lx_update:
    cmpq    %rax, %rcx
    je      .Lx_done
    vmovsd  (%rbp,%rax,8), %xmm0
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  -24(%rbp), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbp,%rax,8)
    incq    %rax
    jmp     .Lx_update
.Lx_done:

    // r = r - alpha*Ap
    movq    %r11, %rdi // r
    movq    -8(%rbp), %rcx
    movq    %r11, %rsi
    movq    -8(%rbp), %rax
    leaq    (%rsi,%rax,8), %rsi
    addq    %rax, %rsi
    leaq    (%rsi,%rax,8), %rsi // Ap
    xorl    %eax, %eax
.Lr_update:
    cmpq    %rax, %rcx
    je      .Lr_done_upd
    vmovsd  (%rdi,%rax,8), %xmm0
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  -24(%rbp), %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rax,8)
    incq    %rax
    jmp     .Lr_update
.Lr_done_upd:

    // rho_new = r^T r
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %r11, %rsi
    movq    -8(%rbp), %rcx
    xorl    %eax, %eax
.Lrho2_loop:
    cmpq    %rax, %rcx
    je      .Lrho2_done
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %rax
    jmp     .Lrho2_loop
.Lrho2_done:
    vmovsd  %xmm0, -32(%rbp)

    // beta = rho_new / rho_old
    vmovsd  -16(%rbp), %xmm1
    vdivsd  %xmm1, %xmm0, %xmm2
    vmovsd  %xmm2, -40(%rbp)

    // p = r + beta*p
    movq    %r11, %rsi // r
    movq    -8(%rbp), %rcx
    movq    %r11, %rdi
    leaq    (%rdi,%rcx,8), %rdi // p
    xorl    %eax, %eax
.Lp_update:
    cmpq    %rax, %rcx
    je      .Lp_done_upd
    vmovsd  (%rsi,%rax,8), %xmm0
    vmovsd  (%rdi,%rax,8), %xmm1
    vmulsd  -40(%rbp), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rax,8)
    incq    %rax
    jmp     .Lp_update
.Lp_done_upd:

    // rho_old = rho_new
    vmovsd  -32(%rbp), %xmm0
    vmovsd  %xmm0, -16(%rbp)

    decq    %r15
    jg      .Liter_loop

.Lreturn:
    vmovsd  -16(%rbp), %xmm0

    addq    $48, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size cg, .-cg
.section .note.GNU-stack,"",@progbits
