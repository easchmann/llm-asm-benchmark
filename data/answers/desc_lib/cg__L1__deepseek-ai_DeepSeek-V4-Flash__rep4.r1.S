.file "cg.s"
.text

// cg(long nx, long ny, long nz, long iters, const double *b, double *x, double *work)
// rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, stack (work)
.globl cg
.type cg,@function
cg:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $16, %rsp           // align stack and store temps

    // Load work pointer from stack (16(%rbp) after pushes)
    movq 16(%rbp), %r10     // work

    // Compute N = nx*ny*nz
    movq %rdi, %rax
    imulq %rsi, %rax
    imulq %rdx, %rax
    movq %rax, %r12         // N

    testq %r12, %r12
    jz .return_zero

    // Save original register arguments in callee-saved regs
    movq %rdi, %rbx         // nx
    movq %rsi, %r13         // ny
    movq %rdx, %r14         // nz
    movq %rcx, %r15         // iters
    movq %r8, 0(%rsp)       // save b pointer
    movq %r9, 8(%rsp)       // save x pointer

    // Work layout: work[0..N-1] = r, work[N..2N-1] = p, work[2N..3N-1] = q
    movq %r10, %r11         // r = work
    leaq (%r10,%r12,8), %r8 // p = work+N
    leaq (%r8,%r12,8), %r9  // q = work+2N

    // Save r, p, q pointers in callee-saved regs
    movq %r11, 16(%rsp)     // save r pointer (stack slot)
    movq %r8, 24(%rsp)      // save p pointer
    movq %r9, 32(%rsp)      // save q pointer

    // --- Compute r = b - A(x) ---
    // for i in 0..nx-1
    xorl %ebp, %ebp  // i
.Lloop_i_r:
    cmpq %rbx, %rbp
    jge .Lr_done

    // for j in 0..ny-1
    xorl %eax, %eax  // j
.Lloop_j_r:
    cmpq %r13, %rax
    jge .Lnext_i_r

    // for k in 0..nz-1
    xorl %ecx, %ecx  // k
.Lloop_k_r:
    cmpq %r14, %rcx
    jge .Lnext_j_r

    // idx = (i*ny + j)*nz + k
    movq %rbp, %rdx
    imulq %r13, %rdx
    addq %rax, %rdx
    imulq %r14, %rdx
    addq %rcx, %rdx
    movq %rdx, 40(%rsp)     // save idx

    // load b[idx], x[idx]
    movq 0(%rsp), %rsi      // b pointer
    movq 8(%rsp), %rdi      // x pointer
    vmovsd (%rsi,%rdx,8), %xmm0   // b[idx]
    vmovsd (%rdi,%rdx,8), %xmm1   // x[idx]

    // start with 6*x
    vmovsd .L_six(%rip), %xmm2
    vmulsd %xmm2, %xmm1, %xmm2

    // subtract neighbors if inside
    // left: (i-1,j,k) if i>0
    testq %rbp, %rbp
    jz .Lno_left_r
    movq %rbp, %rdx
    decq %rdx
    imulq %r13, %rdx
    addq %rax, %rdx
    imulq %r14, %rdx
    addq %rcx, %rdx
    vmovsd (%rdi,%rdx,8), %xmm3
    vsubsd %xmm3, %xmm2, %xmm2
.Lno_left_r:

    // right: (i+1) if i<nx-1
    movq %rbx, %rdx
    decq %rdx
    cmpq %rdx, %rbp
    jge .Lno_right_r
    movq %rbp, %rdx
    incq %rdx
    imulq %r13, %rdx
    addq %rax, %rdx
    imulq %r14, %rdx
    addq %rcx, %rdx
    vmovsd (%rdi,%rdx,8), %xmm3
    vsubsd %xmm3, %xmm2, %xmm2
.Lno_right_r:

    // front: (j-1) if j>0
    testq %rax, %rax
    jz .Lno_front_r
    movq %rbp, %rdx
    imulq %r13, %rdx
    addq %rax, %rdx
    decq %rdx
    imulq %r14, %rdx
    addq %rcx, %rdx
    vmovsd (%rdi,%rdx,8), %xmm3
    vsubsd %xmm3, %xmm2, %xmm2
.Lno_front_r:

    // back: (j+1) if j<ny-1
    movq %r13, %rdx
    decq %rdx
    cmpq %rdx, %rax
    jge .Lno_back_r
    movq %rbp, %rdx
    imulq %r13, %rdx
    addq %rax, %rdx
    incq %rdx
    imulq %r14, %rdx
    addq %rcx, %rdx
    vmovsd (%rdi,%rdx,8), %xmm3
    vsubsd %xmm3, %xmm2, %xmm2
.Lno_back_r:

    // bottom: (k-1) if k>0
    testq %rcx, %rcx
    jz .Lno_bottom_r
    movq %rbp, %rdx
    imulq %r13, %rdx
    addq %rax, %rdx
    imulq %r14, %rdx
    movq %rcx, %rsi
    decq %rsi
    addq %rsi, %rdx
    vmovsd (%rdi,%rdx,8), %xmm3
    vsubsd %xmm3, %xmm2, %xmm2
.Lno_bottom_r:

    // top: (k+1) if k<nz-1
    movq %r14, %rdx
    decq %rdx
    cmpq %rdx, %rcx
    jge .Lno_top_r
    movq %rbp, %rdx
    imulq %r13, %rdx
    addq %rax, %rdx
    imulq %r14, %rdx
    movq %rcx, %rsi
    incq %rsi
    addq %rsi, %rdx
    vmovsd (%rdi,%rdx,8), %xmm3
    vsubsd %xmm3, %xmm2, %xmm2
.Lno_top_r:

    // r[idx] = b[idx] - (6*x - neighbors) = b[idx] - xmm2
    movq 16(%rsp), %rsi     // r pointer
    vsubsd %xmm2, %xmm0, %xmm4
    movq 40(%rsp), %rdx     // idx
    vmovsd %xmm4, (%rsi,%rdx,8)

    incq %rcx
    jmp .Lloop_k_r
.Lnext_j_r:
    incq %rax
    jmp .Lloop_j_r
.Lnext_i_r:
    incq %rbp
    jmp .Lloop_i_r
.Lr_done:

    // --- p = r ---
    movq 16(%rsp), %rsi     // r
    movq 24(%rsp), %rdi     // p
    xorl %eax, %eax
.Lcopy_p:
    cmpq %r12, %rax
    jge .Lcopy_p_done
    vmovsd (%rsi,%rax,8), %xmm0
    vmovsd %xmm0, (%rdi,%rax,8)
    incq %rax
    jmp .Lcopy_p
.Lcopy_p_done:

    // --- rr = r.r (dot product) ---
    movq 16(%rsp), %rsi     // r
    vxorpd %xmm0, %xmm0, %xmm0
    xorl %eax, %eax
.Ldot_rr:
    cmpq %r12, %rax
    jge .Ldot_rr_done
    vmovsd (%rsi,%rax,8), %xmm1
    vfmadd231sd %xmm1, %xmm1, %xmm0
    incq %rax
    jmp .Ldot_rr
.Ldot_rr_done:
    // xmm0 = rr

    // save rr in stack
    movq %r15, 48(%rsp)     // save iters count
    vmovsd %xmm0, 56(%rsp)  // save rr

    // --- CG iteration loop ---
    movq 48(%rsp), %rcx     // iters
    testq %rcx, %rcx
    jz .Lcg_done

.Lcg_iter:
    // --- q = A(p) ---
    movq 24(%rsp), %rdi     // p
    movq 32(%rsp), %rsi     // q
    xorl %ebp, %ebp  // i
.Lloop_i_q:
    cmpq %rbx, %rbp
    jge .Lq_done

    xorl %eax, %eax  // j
.Lloop_j_q:
    cmpq %r13, %rax
    jge .Lnext_i_q

    xorl %ecx, %ecx  // k
.Lloop_k_q:
    cmpq %r14, %rcx
    jge .Lnext_j_q

    // idx = (i*ny + j)*nz + k
    movq %rbp, %rdx
    imulq %r13, %rdx
    addq %rax, %rdx
    imulq %r14, %rdx
    addq %rcx, %rdx
    movq %rdx, 40(%rsp)     // save idx

    // load p[idx]
    vmovsd (%rdi,%rdx,8), %xmm1

    // start with 6*p
    vmovsd .L_six(%rip), %xmm2
    vmulsd %xmm2, %xmm1, %xmm2

    // subtract neighbors if inside
    // left: (i-1,j,k) if i>0
    testq %rbp, %rbp
    jz .Lno_left_q
    movq %rbp, %rdx
    decq %rdx
    imulq %r13, %rdx
    addq %rax, %rdx
    imulq %r14, %rdx
    addq %rcx, %rdx
    vmovsd (%rdi,%rdx,8), %xmm3
    vsubsd %xmm3, %xmm2, %xmm2
.Lno_left_q:

    // right: (i+1) if i<nx-1
    movq %rbx, %rdx
    decq %rdx
    cmpq %rdx, %rbp
    jge .Lno_right_q
    movq %rbp, %rdx
    incq %rdx
    imulq %r13, %rdx
    addq %rax, %rdx
    imulq %r14, %rdx
    addq %rcx, %rdx
    vmovsd (%rdi,%rdx,8), %xmm3
    vsubsd %xmm3, %xmm2, %xmm2
.Lno_right_q:

    // front: (j-1) if j>0
    testq %rax, %rax
    jz .Lno_front_q
    movq %rbp, %rdx
    imulq %r13, %rdx
    addq %rax, %rdx
    decq %rdx
    imulq %r14, %rdx
    addq %rcx, %rdx
    vmovsd (%rdi,%rdx,8), %xmm3
    vsubsd %xmm3, %xmm2, %xmm2
.Lno_front_q:

    // back: (j+1) if j<ny-1
    movq %r13, %rdx
    decq %rdx
    cmpq %rdx, %rax
    jge .Lno_back_q
    movq %rbp, %rdx
    imulq %r13, %rdx
    addq %rax, %rdx
    incq %rdx
    imulq %r14, %rdx
    addq %rcx, %rdx
    vmovsd (%rdi,%rdx,8), %xmm3
    vsubsd %xmm3, %xmm2, %xmm2
.Lno_back_q:

    // bottom: (k-1) if k>0
    testq %rcx, %rcx
    jz .Lno_bottom_q
    movq %rbp, %rdx
    imulq %r13, %rdx
    addq %rax, %rdx
    imulq %r14, %rdx
    movq %rcx, %r8
    decq %r8
    addq %r8, %rdx
    vmovsd (%rdi,%rdx,8), %xmm3
    vsubsd %xmm3, %xmm2, %xmm2
.Lno_bottom_q:

    // top: (k+1) if k<nz-1
    movq %r14, %rdx
    decq %rdx
    cmpq %rdx, %rcx
    jge .Lno_top_q
    movq %rbp, %rdx
    imulq %r13, %rdx
    addq %rax, %rdx
    imulq %r14, %rdx
    movq %rcx, %r8
    incq %r8
    addq %r8, %rdx
    vmovsd (%rdi,%rdx,8), %xmm3
    vsubsd %xmm3, %xmm2, %xmm2
.Lno_top_q:

    // q[idx] = 6*p - neighbors (already in xmm2)
    movq 32(%rsp), %rsi     // q pointer
    movq 40(%rsp), %rdx     // idx
    vmovsd %xmm2, (%rsi,%rdx,8)

    incq %rcx
    jmp .Lloop_k_q
.Lnext_j_q:
    incq %rax
    jmp .Lloop_j_q
.Lnext_i_q:
    incq %rbp
    jmp .Lloop_i_q
.Lq_done:

    // --- alpha = rr / (p.q) ---
    movq 24(%rsp), %rdi     // p
    movq 32(%rsp), %rsi     // q
    vxorpd %xmm0, %xmm0, %xmm0
    xorl %eax, %eax
.Ldot_pq:
    cmpq %r12, %rax
    jge .Ldot_pq_done
    vmovsd (%rdi,%rax,8), %xmm1
    vmovsd (%rsi,%rax,8), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0
    incq %rax
    jmp .Ldot_pq
.Ldot_pq_done:
    // xmm0 = p.q
    vmovsd 56(%rsp), %xmm1  // rr
    vdivsd %xmm0, %xmm1, %xmm5  // alpha

    // --- x = x + alpha*p ---
    movq 8(%rsp), %rdi      // x
    movq 24(%rsp), %rsi     // p
    xorl %eax, %eax
.Lupdate_x:
    cmpq %r12, %rax
    jge .Lupdate_x_done
    vmovsd (%rdi,%rax,8), %xmm0
    vmovsd (%rsi,%rax,8), %xmm1
    vfmadd231sd %xmm1, %xmm5, %xmm0
    vmovsd %xmm0, (%rdi,%rax,8)
    incq %rax
    jmp .Lupdate_x
.Lupdate_x_done:

    // --- r = r - alpha*q ---
    movq 16(%rsp), %rdi     // r
    movq 32(%rsp), %rsi     // q
    xorl %eax, %eax
.Lupdate_r:
    cmpq %r12, %rax
    jge .Lupdate_r_done
    vmovsd (%rdi,%rax,8), %xmm0
    vmovsd (%rsi,%rax,8), %xmm1
    vfnmadd231sd %xmm1, %xmm5, %xmm0
    vmovsd %xmm0, (%rdi,%rax,8)
    incq %rax
    jmp .Lupdate_r
.Lupdate_r_done:

    // --- rr_new = r.r ---
    movq 16(%rsp), %rdi     // r
    vxorpd %xmm0, %xmm0, %xmm0
    xorl %eax, %eax
.Ldot_rr_new:
    cmpq %r12, %rax
    jge .Ldot_rr_new_done
    vmovsd (%rdi,%rax,8), %xmm1
    vfmadd231sd %xmm1, %xmm1, %xmm0
    incq %rax
    jmp .Ldot_rr_new
.Ldot_rr_new_done:
    // xmm0 = rr_new

    // --- p = r + (rr_new/rr)*p ---
    vmovsd 56(%rsp), %xmm1  // rr
    vdivsd %xmm1, %xmm0, %xmm6  // beta = rr_new/rr

    movq 24(%rsp), %rdi     // p
    movq 16(%rsp), %rsi     // r
    xorl %eax, %eax
.Lupdate_p:
    cmpq %r12, %rax
    jge .Lupdate_p_done
    vmovsd (%rdi,%rax,8), %xmm1
    vmovsd (%rsi,%rax,8), %xmm2
    vfmadd231sd %xmm6, %xmm1, %xmm2
    vmovsd %xmm2, (%rdi,%rax,8)
    incq %rax
    jmp .Lupdate_p
.Lupdate_p_done:

    // --- rr = rr_new ---
    vmovsd %xmm0, 56(%rsp)

    // decrement iteration counter
    movq 48(%rsp), %rcx
    decq %rcx
    movq %rcx, 48(%rsp)
    testq %rcx, %rcx
    jnz .Lcg_iter

.Lcg_done:
    // return rr (in xmm0)
    vmovsd 56(%rsp), %xmm0
    jmp .Lreturn

.return_zero:
    vxorpd %xmm0, %xmm0, %xmm0

.Lreturn:
    addq $16, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 8
.L_six: .double 6.0
.size cg, .-cg
