.globl cg
.text

// double cg(long nx, long ny, long nz, long iters, const double *b, double *x, double *work)
// rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, 8(%rsp)=work

cg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp          // align stack to 16

    // Save args to callee-saved
    movq    %rdi, %r12        // nx
    movq    %rsi, %r13        // ny
    movq    %rdx, %r14        // nz
    movq    %rcx, %r15        // iters
    movq    %r8, %rbx         // b
    movq    %r9, %rbp         // x
    movq    16(%rbp), %rax    // This is wrong - we'll fix later
    
    // Get work pointer from original stack
    // After pushes: original work arg is at (original rsp + 8). 
    // original rsp = current rsp + 48 (6 pushes) + 8 (sub) + 8 (caller) = current rsp + 64
    movq    72(%rsp), %r11    // work pointer

    // Compute N = nx*ny*nz
    movq    %r12, %rax
    imulq   %r13, %rax
    imulq   %r14, %rax
    movq    %rax, -8(%rbp)    // N stored locally

    // Pointers:
    // r = work
    // p = work + N*8
    // Ap = work + 2*N*8
    leaq    (%r11), %rsi       // r
    movq    -8(%rbp), %rcx
    leaq    (%r11,%rcx,8), %rdi // p
    leaq    (%r11,%rcx,16), %r8 // Ap  (use r8 as Ap pointer)

    // ---------------- Step 1: Compute Ap = A*x ----------------
    // Use triple loop: i (r12), j (r13), k (r14)
    // For each point compute 6*x - neighbors
    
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

    // Load x[idx] = 6*x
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

    // Store Ap[idx] = xmm2
    movq    %rax, %rcx
    imulq   %r13, %rcx
    addq    %r9, %rcx
    imulq   %r14, %rcx
    addq    %r10, %rcx
    movq    -8(%rbp), %rdx
    leaq    (%r11,%rdx,16), %rdx   // Ap = work + 2N*8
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

    // ---------------- Step 2: Compute r = b - Ap ----------------
    movq    -8(%rbp), %rcx   // N
    leaq    (%r11), %rdi     // r
    movq    %rbx, %rsi       // b
    movq    -8(%rbp), %rdx
    leaq    (%r11,%rdx,16), %rdx // Ap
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

    // ---------------- Step 3: p = r ----------------
    movq    -8(%rbp), %rcx
    leaq    (%r11), %rsi     // r
    leaq    (%r11,%rcx,8), %rdi // p
    xorl    %eax, %eax
.Lp_copy:
    cmpq    %rax, %rcx
    je      .Lp_done
    vmovsd  (%rsi,%rax,8), %xmm0
    vmovsd  %xmm0, (%rdi,%rax,8)
    incq    %rax
    jmp     .Lp_copy
.Lp_done:

    // ---------------- Step 4: Compute rho = r^T r ----------------
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    -8(%rbp), %rcx
    leaq    (%r11), %rsi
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

    // ---------------- Main iteration loop ----------------
    testq   %r15, %r15
    jle     .Lreturn

.Liter_loop:
    // ---------------- Compute Ap = A*p ----------------
    // Zero Ap first
    movq    -8(%rbp), %rcx
    leaq    (%r11,%rcx,16), %rdi // Ap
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

    // p pointer
    leaq    (%r11,%rcx,8), %rbp   // p = work + N*8

    // triple loop for Ap = A*p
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

    // Store Ap[idx]
    movq    %rax, %rcx
    imulq   %r13, %rcx
    addq    %r9, %rcx
    imulq   %r14, %rcx
    addq    %r10, %rcx
    movq    -8(%rbp), %rdx
    leaq    (%r11,%rdx,16), %rdx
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

    // ---------------- Compute pAp = p^T Ap ----------------
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    -8(%rbp), %rcx
    leaq    (%r11,%rcx,8), %rsi   // p
    leaq    (%r11,%rcx,16), %rdi  // Ap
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
    vdivsd  %xmm0, %xmm1, %xmm2   // alpha = rho_old / pAp
    vmovsd  %xmm2, -24(%rbp)

    // ---------------- x = x + alpha*p ----------------
    movq    -8(%rbp), %rcx
    leaq    (%r11,%rcx,8), %rsi   // p
    xorl    %eax, %eax
.Lx_update:
    cmpq    %rax, %rcx
    je      .Lx_done
    vmovsd  (%rbp,%rax,8), %xmm0   // x is currently in rbp
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  -24(%rbp), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbp,%rax,8)
    incq    %rax
    jmp     .Lx_update
.Lx_done:

    // ---------------- r = r - alpha*Ap ----------------
    leaq    (%r11), %rdi   // r
    movq    -8(%rbp), %rcx
    leaq    (%r11,%rcx,16), %rsi  // Ap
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

    // ---------------- rho_new = r^T r ----------------
    vxorpd  %xmm0, %xmm0, %xmm0
    leaq    (%r11), %rsi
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
    vmovsd  %xmm0, -32(%rbp)  // rho_new

    // ---------------- beta = rho_new / rho_old ----------------
    vmovsd  -16(%rbp), %xmm1  // rho_old
    vdivsd  %xmm1, %xmm0, %xmm2  // beta = rho_new / rho_old
    vmovsd  %xmm2, -40(%rbp)

    // ---------------- p = r + beta*p ----------------
    leaq    (%r11), %rsi   // r
    movq    -8(%rbp), %rcx
    leaq    (%r11,%rcx,8), %rdi  // p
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

    // ---------------- rho_old = rho_new ----------------
    vmovsd  -32(%rbp), %xmm0
    vmovsd  %xmm0, -16(%rbp)

    decq    %r15
    jg      .Liter_loop

.Lreturn:
    // Return rho_old (which is r^T r)
    vmovsd  -16(%rbp), %xmm0

    // Clean up
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size cg, .-cg
.section .note.GNU-stack,"",@progbits
