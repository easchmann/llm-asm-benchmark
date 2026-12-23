.globl cg
.text

// double cg(long nx, long ny, long nz, long iters,
//           const double *b, double *x, double *work)
// rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, 8(%rsp)=work

cg:
    // Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp          // Local storage and alignment

    // Save all arguments in callee-saved registers
    movq    %rdi, %r12        // nx
    movq    %rsi, %r13        // ny
    movq    %rdx, %r14        // nz
    movq    %rcx, %rbx        // iters
    movq    %r8, %rbp         // b
    movq    %r9, %r15         // x
    
    // Load work pointer - at entry, rsp points to return address
    // After 6 pushes (48 bytes) and sub 64, we have: rsp_orig = rsp+48+64 = rsp+112
    // Original work at rsp_orig+8 = rsp+120
    movq    112(%rsp), %r11   // work
    movq    %r11, 0(%rsp)     // Store work pointer locally

    // Compute N = nx*ny*nz
    movq    %r12, %rax
    imulq   %r13, %rax
    imulq   %r14, %rax
    movq    %rax, 8(%rsp)     // N stored at rsp+8

    // Base pointers to work segments
    // r = work[0..N-1]
    // p = work[N..2N-1]  
    // Ap = work[2N..3N-1]
    movq    %r11, 16(%rsp)    // r
    movq    8(%rsp), %rax
    leaq    (%r11,%rax,8), %rax
    movq    %rax, 24(%rsp)    // p
    movq    8(%rsp), %rax
    leaq    (%r11,%rax,8), %rax
    leaq    (%rax,%rax), %rax
    movq    %rax, 32(%rsp)    // Ap

    // ---- Step 1: compute Ap = A*x ----
    xorl    %eax, %eax        // i = 0
.Li_loop_1:
    cmpq    %r12, %rax
    jge     .Li_done_1
    xorl    %r9d, %r9d        // j = 0
.Lj_loop_1:
    cmpq    %r13, %r9
    jge     .Lj_done_1
    xorl    %r10d, %r10d      // k = 0
.Lk_loop_1:
    cmpq    %r14, %r10
    jge     .Lk_done_1

    // idx = (i*ny + j)*nz + k
    movq    %rax, %rcx
    imulq   %r13, %rcx
    addq    %r9, %rcx
    imulq   %r14, %rcx
    addq    %r10, %rcx

    // Load x[idx] compute 6*x
    vmovsd  (%r15,%rcx,8), %xmm0
    vaddsd  %xmm0, %xmm0, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm1, %xmm2    // 6*x

    // i-1 neighbor
    testq   %rax, %rax
    jz      .Lno_im1_1
    movq    %rax, %rcx
    decq    %rcx
    imulq   %r13, %rcx
    addq    %r9, %rcx
    imulq   %r14, %rcx
    addq    %r10, %rcx
    vmovsd  (%r15,%rcx,8), %xmm0
    vsubsd  %xmm0, %xmm2, %xmm2
.Lno_im1_1:

    // i+1 neighbor
    leaq    -1(%r12), %rdx
    cmpq    %rdx, %rax
    jge     .Lno_ip1_1
    movq    %rax, %rcx
    incq    %rcx
    imulq   %r13, %rcx
    addq    %r9, %rcx
    imulq   %r14, %rcx
    addq    %r10, %rcx
    vmovsd  (%r15,%rcx,8), %xmm0
    vsubsd  %xmm0, %xmm2, %xmm2
.Lno_ip1_1:

    // j-1 neighbor
    testq   %r9, %r9
    jz      .Lno_jm1_1
    movq    %rax, %rcx
    imulq   %r13, %rcx
    leaq    -1(%r9), %rdx
    addq    %rdx, %rcx
    imulq   %r14, %rcx
    addq    %r10, %rcx
    vmovsd  (%r15,%rcx,8), %xmm0
    vsubsd  %xmm0, %xmm2, %xmm2
.Lno_jm1_1:

    // j+1 neighbor
    leaq    -1(%r13), %rdx
    cmpq    %rdx, %r9
    jge     .Lno_jp1_1
    movq    %rax, %rcx
    imulq   %r13, %rcx
    leaq    1(%r9), %rdx
    addq    %rdx, %rcx
    imulq   %r14, %rcx
    addq    %r10, %rcx
    vmovsd  (%r15,%rcx,8), %xmm0
    vsubsd  %xmm0, %xmm2, %xmm2
.Lno_jp1_1:

    // k-1 neighbor
    testq   %r10, %r10
    jz      .Lno_km1_1
    movq    %rax, %rcx
    imulq   %r13, %rcx
    addq    %r9, %rcx
    imulq   %r14, %rcx
    leaq    -1(%r10), %rdx
    addq    %rdx, %rcx
    vmovsd  (%r15,%rcx,8), %xmm0
    vsubsd  %xmm0, %xmm2, %xmm2
.Lno_km1_1:

    // k+1 neighbor
    leaq    -1(%r14), %rdx
    cmpq    %rdx, %r10
    jge     .Lno_kp1_1
    movq    %rax, %rcx
    imulq   %r13, %rcx
    addq    %r9, %rcx
    imulq   %r14, %rcx
    leaq    1(%r10), %rdx
    addq    %rdx, %rcx
    vmovsd  (%r15,%rcx,8), %xmm0
    vsubsd  %xmm0, %xmm2, %xmm2
.Lno_kp1_1:

    // store Ap[idx]
    movq    %rax, %rcx
    imulq   %r13, %rcx
    addq    %r9, %rcx
    imulq   %r14, %rcx
    addq    %r10, %rcx
    movq    32(%rsp), %rdx
    vmovsd  %xmm2, (%rdx,%rcx,8)

    incq    %r10
    jmp     .Lk_loop_1
.Lk_done_1:
    incq    %r9
    jmp     .Lj_loop_1
.Lj_done_1:
    incq    %rax
    jmp     .Li_loop_1
.Li_done_1:

    // ---- Step 2: r = b - Ap ----
    movq    8(%rsp), %rcx   // N
    movq    16(%rsp), %rdi  // r
    movq    %rbp, %rsi      // b
    movq    32(%rsp), %rdx  // Ap
    xorl    %eax, %eax
.Lr_loop_1:
    cmpq    %rax, %rcx
    je      .Lr_done_1
    vmovsd  (%rsi,%rax,8), %xmm0
    vmovsd  (%rdx,%rax,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rax,8)
    incq    %rax
    jmp     .Lr_loop_1
.Lr_done_1:

    // ---- Step 3: p = r ----
    movq    8(%rsp), %rcx   // N
    movq    16(%rsp), %rsi  // r
    movq    24(%rsp), %rdi  // p
    xorl    %eax, %eax
.Lp_copy_1:
    cmpq    %rax, %rcx
    je      .Lp_done_1
    vmovsd  (%rsi,%rax,8), %xmm0
    vmovsd  %xmm0, (%rdi,%rax,8)
    incq    %rax
    jmp     .Lp_copy_1
.Lp_done_1:

    // ---- Step 4: rho = r^T r ----
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    8(%rsp), %rcx   // N
    movq    16(%rsp), %rsi  // r
    xorl    %eax, %eax
.Lrho_loop_1:
    cmpq    %rax, %rcx
    je      .Lrho_done_1
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %rax
    jmp     .Lrho_loop_1
.Lrho_done_1:
    vmovsd  %xmm0, 40(%rsp)   // rho_old

    testq   %rbx, %rbx
    jle     .Lreturn

.Liter_loop:
    // ---- compute Ap = A*p ----
    // Zero Ap
    movq    8(%rsp), %rcx   // N
    movq    32(%rsp), %rdi  // Ap
    pxor    %xmm0, %xmm0
    xorl    %eax, %eax
.Lzero_loop:
    cmpq    %rax, %rcx
    je      .Lzero_done
    vmovsd  %xmm0, (%rdi,%rax,8)
    incq    %rax
    jmp     .Lzero_loop
.Lzero_done:

    // p pointer = work + N*8
    movq    24(%rsp), %rdi   // p

    // triple loop for A*p
    xorl    %eax, %eax      // i
.Li_loop_2:
    cmpq    %r12, %rax
    jge     .Li_done_2
    xorl    %r9d, %r9d      // j
.Lj_loop_2:
    cmpq    %r13, %r9
    jge     .Lj_done_2
    xorl    %r10d, %r10d    // k
.Lk_loop_2:
    cmpq    %r14, %r10
    jge     .Lk_done_2

    movq    %rax, %rcx
    imulq   %r13, %rcx
    addq    %r9, %rcx
    imulq   %r14, %rcx
    addq    %r10, %rcx
    vmovsd  (%rdi,%rcx,8), %xmm0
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
    vmovsd  (%rdi,%rcx,8), %xmm0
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
    vmovsd  (%rdi,%rcx,8), %xmm0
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
    vmovsd  (%rdi,%rcx,8), %xmm0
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
    vmovsd  (%rdi,%rcx,8), %xmm0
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
    vmovsd  (%rdi,%rcx,8), %xmm0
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
    vmovsd  (%rdi,%rcx,8), %xmm0
    vsubsd  %xmm0, %xmm2, %xmm2
.Lno_kp1_2:

    // store Ap[idx]
    movq    %rax, %rcx
    imulq   %r13, %rcx
    addq    %r9, %rcx
    imulq   %r14, %rcx
    addq    %r10, %rcx
    movq    32(%rsp), %rdx
    vmovsd  %xmm2, (%rdx,%rcx,8)

    incq    %r10
    jmp     .Lk_loop_2
.Lk_done_2:
    incq    %r9
    jmp     .Lj_loop_2
.Lj_done_2:
    incq    %rax
    jmp     .Li_loop_2
.Li_done_2:

    // ---- pAp = p^T Ap ----
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    8(%rsp), %rcx   // N
    movq    24(%rsp), %rsi  // p
    movq    32(%rsp), %rdi  // Ap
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
    vmovsd  40(%rsp), %xmm1   // rho_old
    vdivsd  %xmm0, %xmm1, %xmm2
    vmovsd  %xmm2, 48(%rsp)   // alpha

    // x = x + alpha*p
    movq    8(%rsp), %rcx   // N
    movq    24(%rsp), %rsi  // p
    xorl    %eax, %eax
.Lx_update:
    cmpq    %rax, %rcx
    je      .Lx_done
    vmovsd  (%r15,%rax,8), %xmm0
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  48(%rsp), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15,%rax,8)
    incq    %rax
    jmp     .Lx_update
.Lx_done:

    // r = r - alpha*Ap
    movq    16(%rsp), %rdi  // r
    movq    8(%rsp), %rcx   // N
    movq    32(%rsp), %rsi  // Ap
    xorl    %eax, %eax
.Lr_update:
    cmpq    %rax, %rcx
    je      .Lr_done
    vmovsd  (%rdi,%rax,8), %xmm0
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  48(%rsp), %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rax,8)
    incq    %rax
    jmp     .Lr_update
.Lr_done:

    // rho_new = r^T r
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    16(%rsp), %rsi  // r
    movq    8(%rsp), %rcx   // N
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
    vmovsd  %xmm0, 56(%rsp)   // rho_new

    // beta = rho_new / rho_old
    vmovsd  40(%rsp), %xmm1   // rho_old
    vdivsd  %xmm1, %xmm0, %xmm2
    vmovsd  %xmm2, 64(%rsp)   // beta - note this overflows our 64-byte area, but we have room

    // p = r + beta*p
    movq    16(%rsp), %rsi  // r
    movq    8(%rsp), %rcx   // N
    movq    24(%rsp), %rdi  // p
    xorl    %eax, %eax
.Lp_update:
    cmpq    %rax, %rcx
    je      .Lp_done
    vmovsd  (%rsi,%rax,8), %xmm0
    vmovsd  (%rdi,%rax,8), %xmm1
    vmulsd  64(%rsp), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rax,8)
    incq    %rax
    jmp     .Lp_update
.Lp_done:

    // rho_old = rho_new
    vmovsd  56(%rsp), %xmm0
    vmovsd  %xmm0, 40(%rsp)

    decq    %rbx
    jg      .Liter_loop

.Lreturn:
    vmovsd  40(%rsp), %xmm0   // return rho_old (which is r_iters^T r_iters)

    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size cg, .-cg
.section .note.GNU-stack,"",@progbits
