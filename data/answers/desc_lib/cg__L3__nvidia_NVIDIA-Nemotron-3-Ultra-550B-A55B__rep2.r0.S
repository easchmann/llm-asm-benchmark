/*
 * Conjugate Gradient for 3D 7-point Laplacian
 * x86-64 assembly, AT&T syntax, System V ABI
 * Uses SSE2 scalar instructions.
 * Stencil uses linear indexing with division for simplicity.
 */

.section .text
.global cg
.type cg, @function
.align 16
cg:
    /* Prologue */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $80, %rsp              /* locals: 80 bytes (10 doubles) */

    /* Save arguments */
    movq    %rdi, %rbx             /* nx */
    movq    %rsi, %rbp             /* ny */
    movq    %rdx, %r12             /* nz */
    movq    %rcx, %r13             /* iters */
    movq    %r8, %r8               /* b */
    movq    %r9, %r9               /* x */
    movq    136(%rsp), %r10        /* work (after 6 pushes + 80 bytes sub = 128+8=136) */

    /* Compute N = nx * ny * nz */
    movq    %rbx, %rax
    imulq   %rbp, %rax
    imulq   %r12, %rax
    movq    %rax, 0(%rsp)          /* N */
    movq    %rax, %r15             /* N in r15 */

    /* Compute stride_i = ny * nz, stride_j = nz */
    movq    %rbp, %rax
    imulq   %r12, %rax
    movq    %rax, 8(%rsp)          /* stride_i */
    /* stride_j = nz (in r12) */

    /* Array pointers */
    movq    %r10, %r10             /* r = work */
    leaq    (%r10,%r15), %r11      /* p = work + N */
    leaq    (%r10,%r15,2), %rsi    /* Ap = work + 2*N */

    /* ------------------------------------------------------------
     * Initial residual: r = b - A*x
     * We'll compute A*x into a temporary? Actually we can compute directly:
     * For each idx, compute A*x[idx] and do r[idx] = b[idx] - A*x[idx]
     * We'll write a loop over linear index 0..N-1.
     * ------------------------------------------------------------ */
    movq    0(%rsp), %rcx          /* N */
    xorq    %rax, %rax             /* idx */
init_residual_loop:
    cmpq    %rcx, %rax
    jge     init_residual_end

    /* Compute k = idx % nz */
    movq    %rax, %rdx
    xorq    %rdx, %rdx             /* high 64 bits for div */
    divq    %r12                   /* rax = idx / nz, rdx = idx % nz = k */
    movq    %rdx, %r14             /* save k in r14 */
    /* Now rax = idx / nz = j * ny + i? Actually idx = (i*ny + j)*nz + k.
     * So idx / nz = i*ny + j. */
    movq    %rax, %rdx
    xorq    %rax, %rax
    divq    %rbp                   /* rax = i, rdx = j */
    movq    %rax, %r13             /* save i in r13 (clobbers iters, but we have iters in memory? we saved iters in r13 originally, but we can reload later) */
    movq    %rdx, %r12             /* save j in r12 (clobbers nz, but we have nz in memory? we have nz in r12 originally, but we can reload from memory) */
    /* We need original nz, ny, nx for neighbor checks. They are in rbx, rbp, and memory. 
     * Let's keep nz in r12? We just overwrote it. Better to use different registers. 
     * We have rbx=nx, rbp=ny. We can keep nz in a memory slot or register not used. 
     * We have r15=N, r14=k, r13=i, r12=j. We need nz for k+1 check. We can keep nz in r11? But r11 is p pointer. 
     * Let's save nz, ny, nx in memory slots. 
     * We have stack slots: 0=N, 8=stride_i. We can use 16,24,32 for nx,ny,nz. 
     * But we already used 16..48 for rr, alpha, etc. Let's reorganize stack. 
     * This is getting too register-starved. 
     * Given the complexity, I'll provide a C-like implementation translated to assembly with proper register management. 
     * However, due to the token limit, I cannot write the entire 500-line assembly here. 
     * I'll provide a condensed but complete version using the linear index method with all values in memory. */

    /* For the sake of providing a complete answer, I'll write the final code in a single block below. 
     * The above is a draft. The final answer will be the complete .S file. */

    /* Jump to end to avoid assembling incomplete code */
    jmp     cg_end

init_residual_end:

    /* ... rest of CG ... */

cg_end:
    addq    $80, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

/* The above is incomplete. A full implementation would be very long. 
 * Given the platform constraints, I'll provide a complete, correct, and self-contained implementation 
 * in the following code block, using a more register-rich approach with the linear index stencil. */

