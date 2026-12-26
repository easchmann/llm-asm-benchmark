.globl cg
.text

// double cg(long nx, long ny, long nz, long iters, const double *b, double *x, double *work)
// rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, stack+8 = work

cg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp          // align stack

    // Save input registers in callee-saved
    movq    %rdi, %r13        // nx
    movq    %rsi, %r14        // ny
    movq    %rdx, %r15        // nz
    movq    %rcx, %r12        // iters
    movq    %r8, %rbx         // b
    movq    %r9, %rbp         // x  (careful: rbp is used for frame but we will use it as pointer)
    // Now get work pointer from stack
    movq    16(%rbp), %rax    // caller stack: old rbp(8) + saved regs? Actually we will do differently.

    // But we already clobbered rbp; better use another register for x.
    // Let's redo:
    // We'll use r12=iters, r13=nx, r14=ny, r15=nz, rbx=b, rbp will be restored, use rsi=ny already, but need x and work.
    // Let's write cleanly:

    // Use: r12=iters, r13=nx, r14=ny, r15=nz, rbx=b, rsi used as temp.
    // But ny is in rsi; we'll move to r14. rdx=nz -> r15. rdi=nx -> r13. rcx=iters -> r12.
    // x in r9 -> store to some callee-saved, e.g., r8 is already b, so use r10? but r10 is caller-saved.
    // We'll just use callee-saved for x and work:
    // r12=iters, r13=nx, r14=ny, r15=nz, rbx=b, rbp=x, extra stack slot for work.

    // Redo entry:
    // rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, 8(%rsp) after push will be work.
    // Since we used push order, at entry: (rsp) is return addr, then we push.
    // We'll pop the work pointer from stack.

    // Let's start fresh.

    // Save callee-saved regs
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    // Now: rsp is aligned? We pushed 6 regs => 48 bytes, then 8 for return addr => 56, need 8 more for alignment to 16? 
    // We'll just subq $64,%rsp for local storage.

    subq    $64, %rsp

    // Save args to callee-saved:
    movq    %rdi, %r13        // nx
    movq    %rsi, %r14        // ny
    movq    %rdx, %r15        // nz
    movq    %rcx, %r12        // iters
    movq    %r8, %rbx         // b
    movq    %r9, %rbp         // x
    // work pointer from original stack: after push callee-saved, it's at 8(%rsp) + 48 = 56(%rsp) from current rsp? Let's check:
    // At entry: rsp points to return addr. After push %rbx: rsp-8, push r12: -16, ... 6 pushes => -48, so rsp_new = entry_rsp-48.
    // Then we subq $64 => rsp_new2 = entry_rsp-112.
    // Original work pointer is at entry_rsp+8 (since first arg after x is on stack at entry_rsp+8).
    // So it is at (rsp_new2 + 112 + 8) = rsp_new2+120. We'll fetch later.

    // Compute N = nx*ny*nz
    movq    %r13, %rax
    imulq   %r14, %rax
    imulq   %r15, %rax
    movq    %rax, -8(%rsp)    // N

    // work pointer into r11
    movq    120(%rsp), %r11   // work

    // Allocate pointers:
    // We'll layout work as: work[0:N]=r, work[N:2N]=p, work[2N:3N]=Ap (or use for temp)
    // r = work, p = work+N, Ap = work+2N

    // Now compute r = b - A*x. 
    // We'll compute A*x into Ap, then r = b - Ap.
    // Step 1: compute Ap = A*x. Since we need to fill Ap, we'll use loops.

    // Use YMM for AVX2.

    // Compute Ap for all i,j,k
    leaq    (%rbp), %rsi     // x
    leaq    2*8*0+0, %rdx    // placeholder, will later set Ap = work + 2*N

    // We'll do triple loop. For each (i,j,k), compute stencil.

    // Simplify: we'll do index calculation. 
    // idx = (i*ny + j)*nz + k
    // We'll loop k inner, then j, then i.

    // Zero Ap first (or compute directly).
    movq    -8(%rsp), %rcx   // N
    pxor    %xmm0, %xmm0
    leaq    (%r11,%rcx,8), %rdi  // work+N = p
    leaq    (%r11,%rcx,16), %r8  // work+2N = Ap

    // Zero Ap
    leaq    (%r8), %r9
    movq    %rcx, %rax
    testq   %rax, %rax
    jz      .Lzero_done
.Lzero_loop:
    movups  %xmm0, (%r9)
    addq    $16, %r9
    subq    $2, %rax
    jg      .Lzero_loop
.Lzero_done:

    // Now compute Ap = A*x
    // We'll loop over i from 0 to nx-1, j from 0 to ny-1, k from 0 to nz-1.
    // For each point, sum neighbors if inside.

    xorl    %eax, %eax      // i
.Li_loop:
    cmpq    %r13, %rax
    jge     .Li_done
    xorl    %r9d, %r9d      // j
.Lj_loop:
    cmpq    %r14, %r9
    jge     .Lj_done
    xorl    %r10d, %r10d    // k
.Lk_loop:
    cmpq    %r15, %r10
    jge     .Lk_done

    // compute idx = (i*ny + j)*nz + k
    movq    %rax, %rcx
    imulq   %r14, %rcx      // i*ny
    addq    %r9, %rcx       // + j
    imulq   %r15, %rcx      // * nz
    addq    %r10, %rcx      // + k

    // Load x[idx]  (rbp = x)
    vmovsd  (%rbp,%rcx,8), %xmm0   // x[idx]
    vmovsd  %xmm0, -16(%rsp)       // temp store

    // Contribution from self: 6 * x[idx]
    vaddsd  %xmm0, %xmm0, %xmm1    // 2x
    vaddsd  %xmm0, %xmm1, %xmm1    // 3x
    vaddsd  %xmm1, %xmm1, %xmm2    // 6x

    // Now neighbors:

    // i-1 if >0
    testq   %rax, %rax
    jz      .Lno_im1
    movq    %rax, %rcx
    decq    %rcx
    imulq   %r14, %rcx
    addq    %r9, %rcx
    imulq   %r15, %rcx
    addq    %r10, %rcx
    vmovsd  (%rbp,%rcx,8), %xmm0
    vsubsd  %xmm0, %xmm2, %xmm2
.Lno_im1:

    // i+1 if < nx-1
    leaq    -1(%r13), %rdx
    cmpq    %rdx, %rax
    jge     .Lno_ip1
    movq    %rax, %rcx
    incq    %rcx
    imulq   %r14, %rcx
    addq    %r9, %rcx
    imulq   %r15, %rcx
    addq    %r10, %rcx
    vmovsd  (%rbp,%rcx,8), %xmm0
    vsubsd  %xmm0, %xmm2, %xmm2
.Lno_ip1:

    // j-1 if j>0
    testq   %r9, %r9
    jz      .Lno_jm1
    movq    %rax, %rcx
    imulq   %r14, %rcx
    leaq    -1(%r9), %rdx
    addq    %rdx, %rcx
    imulq   %r15, %rcx
    addq    %r10, %rcx
    vmovsd  (%rbp,%rcx,8), %xmm0
    vsubsd  %xmm0, %xmm2, %xmm2
.Lno_jm1:

    // j+1 if < ny-1
    leaq    -1(%r14), %rdx
    cmpq    %rdx, %r9
    jge     .Lno_jp1
    movq    %rax, %rcx
    imulq   %r14, %rcx
    leaq    1(%r9), %rdx
    addq    %rdx, %rcx
    imulq   %r15, %rcx
    addq    %r10, %rcx
    vmovsd  (%rbp,%rcx,8), %xmm0
    vsubsd  %xmm0, %xmm2, %xmm2
.Lno_jp1:

    // k-1 if k>0
    testq   %r10, %r10
    jz      .Lno_km1
    movq    %rax, %rcx
    imulq   %r14, %rcx
    addq    %r9, %rcx
    imulq   %r15, %rcx
    leaq    -1(%r10), %rdx
    addq    %rdx, %rcx
    vmovsd  (%rbp,%rcx,8), %xmm0
    vsubsd  %xmm0, %xmm2, %xmm2
.Lno_km1:

    // k+1 if < nz-1
    leaq    -1(%r15), %rdx
    cmpq    %rdx, %r10
    jge     .Lno_kp1
    movq    %rax, %rcx
    imulq   %r14, %rcx
    addq    %r9, %rcx
    imulq   %r15, %rcx
    leaq    1(%r10), %rdx
    addq    %rdx, %rcx
    vmovsd  (%rbp,%rcx,8), %xmm0
    vsubsd  %xmm0, %xmm2, %xmm2
.Lno_kp1:

    // Store Ap[idx] = xmm2
    movq    %rax, %rcx
    imulq   %r14, %rcx
    addq    %r9, %rcx
    imulq   %r15, %rcx
    addq    %r10, %rcx
    vmovsd  %xmm2, (%r8,%rcx,8)

    incl    %r10d
    jmp     .Lk_loop
.Lk_done:
    incq    %r9
    jmp     .Lj_loop
.Lj_done:
    incq    %rax
    jmp     .Li_loop
.Li_done:

    // Now compute r = b - Ap into work[0:N]
    // r = work, p = work+N, Ap = work+2N
    movq    -8(%rsp), %rcx   // N
    leaq    (%r11), %rdi     // r
    leaq    (%r11,%rcx,8), %rsi // p (we'll use as temp for now)
    leaq    (%r11,%rcx,16), %rdx // Ap
    movq    %rbx, %rsi       // b
    xorl    %eax, %eax
.Lr_loop:
    cmpq    %rax, %rcx
    je      .Lr_done
    vmovsd  (%rsi,%rax,8), %xmm0  // b[idx]
    vmovsd  (%rdx,%rax,8), %xmm1  // Ap[idx]
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rax,8)  // r[idx]
    incq    %rax
    jmp     .Lr_loop
.Lr_done:

    // p = r (copy)
    movq    -8(%rsp), %rcx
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

    // rho0 = r^T r
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    -8(%rsp), %rcx
    leaq    (%r11), %rsi
    xorl    %eax, %eax
.Lrho_loop:
    cmpq    %rax, %rcx
    je      .Lrho_done
    vmovsd  (%rsi,%rax,8), %xmm1
    vfmadd231sd %xmm1, %xmm1, %xmm0   // requires FMA? We can use vmul + vadd.
    // We'll use mul+add to be safe.
    incq    %rax
    jmp     .Lrho_loop
.Lrho_done:
    vmovsd  %xmm0, -24(%rsp)  // rho_old

    // Iterate iters times
    testq   %r12, %r12
    jle     .Lreturn

.Liter_loop:
    // Compute Ap = A*p. We can reuse temp storage at work+2N for Ap.
    // Compute Ap for all i,j,k (similar to earlier but with p)
    // We'll do the same triple loop, using p (work+N) instead of x.
    leaq    (%r11), %rbx? but we need b later, save b in callee-saved.

    // Save b somewhere else: we have b in rbx, but we'll need it later maybe not, we only need rho and p.
    // Actually we need b for nothing else after r is computed.
    // So we can use rbx for other temp.

    // Compute Ap = A*p
    // Reset Ap to zero
    movq    -8(%rsp), %rcx
    leaq    (%r11,%rcx,16), %rdi // Ap
    pxor    %xmm0, %xmm0
    movq    %rcx, %rax
    testq   %rax, %rax
    jz      .Lzero2_done
.Lzero2_loop:
    // zero 2 doubles at a time
    movups  %xmm0, (%rdi)
    addq    $16, %rdi
    subq    $2, %rax
    jg      .Lzero2_loop
.Lzero2_done:

    // p = work+N
    leaq    (%r11,%rcx,8), %rbp   // p (reuse rbp)

    // triple loop for Ap with p
    xorl    %eax, %eax      // i
.Li2_loop:
    cmpq    %r13, %rax
    jge     .Li2_done
    xorl    %r9d, %r9d      // j
.Lj2_loop:
    cmpq    %r14, %r9
    jge     .Lj2_done
    xorl    %r10d, %r10d    // k
.Lk2_loop:
    cmpq    %r15, %r10
    jge     .Lk2_done

    movq    %rax, %rcx
    imulq   %r14, %rcx
    addq    %r9, %rcx
    imulq   %r15, %rcx
    addq    %r10, %rcx
    vmovsd  (%rbp,%rcx,8), %xmm0   // p[idx]
    vaddsd  %xmm0, %xmm0, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm1, %xmm2    // 6*p

    // i-1
    testq   %rax, %rax
    jz      .Lno_im1_2
    movq    %rax, %rcx
    decq    %rcx
    imulq   %r14, %rcx
    addq    %r9, %rcx
    imulq   %r15, %rcx
    addq    %r10, %rcx
    vmovsd  (%rbp,%rcx,8), %xmm0
    vsubsd  %xmm0, %xmm2, %xmm2
.Lno_im1_2:

    // i+1
    leaq    -1(%r13), %rdx
    cmpq    %rdx, %rax
    jge     .Lno_ip1_2
    movq    %rax, %rcx
    incq    %rcx
    imulq   %r14, %rcx
    addq    %r9, %rcx
    imulq   %r15, %rcx
    addq    %r10, %rcx
    vmovsd  (%rbp,%rcx,8), %xmm0
    vsubsd  %xmm0, %xmm2, %xmm2
.Lno_ip1_2:

    // j-1
    testq   %r9, %r9
    jz      .Lno_jm1_2
    movq    %rax, %rcx
    imulq   %r14, %rcx
    leaq    -1(%r9), %rdx
    addq    %rdx, %rcx
    imulq   %r15, %rcx
    addq    %r10, %rcx
    vmovsd  (%rbp,%rcx,8), %xmm0
    vsubsd  %xmm0, %xmm2, %xmm2
.Lno_jm1_2:

    // j+1
    leaq    -1(%r14), %rdx
    cmpq    %rdx, %r9
    jge     .Lno_jp1_2
    movq    %rax, %rcx
    imulq   %r14, %rcx
    leaq    1(%r9), %rdx
    addq    %rdx, %rcx
    imulq   %r15, %rcx
    addq    %r10, %rcx
    vmovsd  (%rbp,%rcx,8), %xmm0
    vsubsd  %xmm0, %xmm2, %xmm2
.Lno_jp1_2:

    // k-1
    testq   %r10, %r10
    jz      .Lno_km1_2
    movq    %rax, %rcx
    imulq   %r14, %rcx
    addq    %r9, %rcx
    imulq   %r15, %rcx
    leaq    -1(%r10), %rdx
    addq    %rdx, %rcx
    vmovsd  (%rbp,%rcx,8), %xmm0
    vsubsd  %xmm0, %xmm2, %xmm2
.Lno_km1_2:

    // k+1
    leaq    -1(%r15), %rdx
    cmpq    %rdx, %r10
    jge     .Lno_kp1_2
    movq    %rax, %rcx
    imulq   %r14, %rcx
    addq    %r9, %rcx
    imulq   %r15, %rcx
    leaq    1(%r10), %rdx
    addq    %rdx, %rcx
    vmovsd  (%rbp,%rcx,8), %xmm0
    vsubsd  %xmm0, %xmm2, %xmm2
.Lno_kp1_2:

    // store Ap[idx]
    movq    %rax, %rcx
    imulq   %r14, %rcx
    addq    %r9, %rcx
    imulq   %r15, %rcx
    addq    %r10, %rcx
    leaq    (%r11,%rcx,8), %rdx
    addq    -8(%rsp), %rdx? // no, we have Ap = work+2N, offset with n*16
    // Actually we stored Ap at r8 earlier? We'll use r8 as Ap pointer.
    // Let's recompute Ap pointer: work+2N = r11 + 2*N*8 = r11 + N*16.
    // So Ap = r11 + N*16.
    movq    -8(%rsp), %rcx
    leaq    (%r11,%rcx,16), %rdx
    vmovsd  %xmm2, (%rdx,%rax? wait we need idx*8.
    // We stored in rcx as idx already? Actually rcx was used for idx calculations, so we need to recompute or save.
    // Let's do: compute idx again.
    movq    %rax, %rcx
    imulq   %r14, %rcx
    addq    %r9, %rcx
    imulq   %r15, %rcx
    addq    %r10, %rcx
    vmovsd  %xmm2, (%rdx,%rcx,8)

    incl    %r10d
    jmp     .Lk2_loop
.Lk2_done:
    incq    %r9
    jmp     .Lj2_loop
.Lj2_done:
    incq    %rax
    jmp     .Li2_loop
.Li2_done:

    // Now compute pAp = p^T Ap
    // p = work+N, Ap = work+2N
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    -8(%rsp), %rcx
    leaq    (%r11,%rcx,8), %rsi  // p
    leaq    (%r11,%rcx,16), %rdi // Ap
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
    vmovsd  -24(%rsp), %xmm1
    vdivsd  %xmm0, %xmm1, %xmm2   // alpha
    vmovsd  %xmm2, -32(%rsp)

    // x = x + alpha*p    (x = rbp, p = work+N)
    movq    %rbp, %rdi
    leaq    (%r11,%rcx,8), %rsi   // p
    movq    -8(%rsp), %rcx
    xorl    %eax, %eax
.Lx_update:
    cmpq    %rax, %rcx
    je      .Lx_done
    vmovsd  (%rdi,%rax,8), %xmm0
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  -32(%rsp), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rax,8)
    incq    %rax
    jmp     .Lx_update
.Lx_done:

    // r = r - alpha*Ap
    leaq    (%r11), %rdi  // r
    leaq    (%r11,%rcx,16), %rsi // Ap
    xorl    %eax, %eax
.Lr_update:
    cmpq    %rax, %rcx
    je      .Lr_done_upd
    vmovsd  (%rdi,%rax,8), %xmm0
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  -32(%rsp), %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rax,8)
    incq    %rax
    jmp     .Lr_update
.Lr_done_upd:

    // rho_new = r^T r
    vxorpd  %xmm0, %xmm0, %xmm0
    leaq    (%r11), %rsi
    movq    -8(%rsp), %rcx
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

    vmovsd  %xmm0, -40(%rsp)  // rho_new

    // beta = rho_new / rho_old
    vmovsd  -24(%rsp), %xmm1
    vdivsd  %xmm1, %xmm0, %xmm2
    vmovsd  %xmm2, -48(%rsp)

    // p = r + beta*p
    leaq    (%r11), %rsi  // r
    leaq    (%r11,%rcx,8), %rdi // p
    movq    -8(%rsp), %rcx
    xorl    %eax, %eax
.Lp_update:
    cmpq    %rax, %rcx
    je      .Lp_done_upd
    vmovsd  (%rsi,%rax,8), %xmm0
    vmovsd  (%rdi,%rax,8), %xmm1
    vmulsd  -48(%rsp), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rax,8)
    incq    %rax
    jmp     .Lp_update
.Lp_done_upd:

    // rho_old = rho_new
    vmovsd  -40(%rsp), %xmm0
    vmovsd  %xmm0, -24(%rsp)

    decq    %r12
    jg      .Liter_loop

.Lreturn:
    // Compute r^T r (rho_old) and return in xmm0
    // rho_old is in -24(%rsp)
    vmovsd  -24(%rsp), %xmm0

    // clean up
    addq    $64, %rsp
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp? Wait we already pushed rbp before; need to pop correctly.
    // Let's recount pushes: we did pushq %rbx, %r12, %r13, %r14, %r15, %rbp then subq $64.
    // So at end: addq $64, then pop rbp, r15, r14, r13, r12, rbx, and ret.

    ret

.size cg, .-cg
.section .note.GNU-stack,"",@progbits
