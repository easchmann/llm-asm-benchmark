    .text
    .globl cg
    .type cg, @function

/*
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * Registers:
 *   rdi = nx, rsi = ny, rdx = nz, rcx = iters
 *   r8  = b, r9  = x, stack args: work
 *
 * Memory layout: point (i,j,k) at index (i*ny+j)*nz + k
 *   x_size = nx*ny*nz
 *   work has 3*x_size elements: [0..x_size) = r, [x_size..2*x_size) = p,
 *                                [2*x_size..3*x_size) = q
 */

cg:
    push   rbp
    mov    rbp, rsp
    push   rbx
    push   r12
    push   r13
    push   r14
    push   r15
    sub    rsp, 64          /* local scratch space */

    /* Load work pointer from stack (first stack arg) */
    mov    r10, [rbp + 16]   /* work */

    /* Compute total grid size = nx*ny*nz */
    mov    rax, rdi          /* rax = nx */
    imul   rax, rsi          /* rax = nx*ny */
    imul   rax, rdx          /* rax = nx*ny*nz = grid_size */
    mov    [rbp-8], rax      /* store grid_size */
    
    /* Save pointers */
    mov    [rbp-16], r8      /* b */
    mov    [rbp-24], r9      /* x */
    mov    [rbp-32], r10     /* work */
    
    /* r = b - A(x) */
    /* work[0..grid_size) = r */
    /* work[grid_size..2*grid_size) = p */
    /* work[2*grid_size..3*grid_size) = q */
    
    /* Step 1: Compute A(x) and r = b - A(x) */
    /* We'll compute r = b - A(x) by computing A first then subtracting */
    
    /* First copy x to work+2*gs (temp for q) */
    mov    r11, rax          /* r11 = grid_size */
    shl    r11, 1            /* r11 = 2*grid_size */
    lea    r12, [r10 + r11*8] /* r12 = &work[2*grid_size] = temp q */
    
    /* Copy x to q area for temporary storage */
    xor    r13, r13
copy_x_to_q:
    cmp    r13, rax
    jge    copy_done
    movsd  xmm0, [r9 + r13*8]
    movsd  [r12 + r13*8], xmm0
    inc    r13
    jmp    copy_x_to_q
copy_done:

    /* Compute A(x) into temp q area (overwrite) */
    /* For each grid point, compute 6*u - neighbors */
    /* We'll compute in a specific order to handle boundaries */
    
    xor    r13, r13          /* index = 0 */
compute_A_loop:
    cmp    r13, rax
    jge    A_done
    
    /* Convert linear index to (i,j,k) */
    /* idx = (i*ny + j)*nz + k */
    /* i = idx / (ny*nz) */
    mov    rax, rsi          /* ny */
    imul   rax, rdx          /* ny*nz */
    mov    r14, r13
    xor    rdx, rdx
    div    r14               /* rax = i, rdx = remainder = (j*nz+k) */
    mov    [rbp-40], rax     /* save i */
    
    /* rem = j*nz + k */
    mov    r15, rdx          /* r15 = rem */
    mov    rax, r15
    xor    rdx, rdx
    div    r14               /* actually divide by nz */
    mov    r14, rax          /* r14 = j */
    mov    r15, rdx          /* r15 = k */
    
    /* Save i,j,k */
    mov    [rbp-48], r14     /* j */
    mov    [rbp-56], r15     /* k */
    
    /* base = index of current point in x */
    mov    rax, [rbp-40]     /* i */
    imul   rax, rsi          /* i*ny */
    add    rax, r14          /* i*ny + j */
    imul   rax, rdx          /* (i*ny+j)*nz */
    add    rax, r15          /* + k = idx */
    mov    [rbp-64], rax     /* save idx */
    
    /* value = 6*x[i,j,k] */
    movsd  xmm0, [r9 + rax*8]
    mulsd  xmm0, [six]
    
    /* subtract x[i-1,j,k] if i>0 */
    mov    rax, [rbp-40]
    test   rax, rax
    jz     skip_i_minus
    mov    rbx, rax
    dec    rbx               /* i-1 */
    imul   rbx, rsi          /* *ny */
    add    rbx, r14
    imul   rbx, rdx          /* *nz */
    add    rbx, r15
    movsd  xmm1, [r9 + rbx*8]
    subsd  xmm0, xmm1
skip_i_minus:

    /* subtract x[i+1,j,k] if i < nx-1 */
    mov    rax, [rbp-40]
    mov    rbx, [rbp-8]
    mov    rcx, [rbp-16]     /* nx stored? we used rbp-8 for grid_size, need nx */
    /* We need nx stored - store it at rbp-72 */
    mov    [rbp-72], rdi
    mov    rcx, [rbp-72]
    dec    rcx               /* nx-1 */
    cmp    rax, rcx
    jge    skip_i_plus
    mov    rbx, rax
    inc    rbx
    imul   rbx, rsi
    add    rbx, r14
    imul   rbx, rdx
    add    rbx, r15
    movsd  xmm1, [r9 + rbx*8]
    subsd  xmm0, xmm1
skip_i_plus:

    /* subtract x[i,j-1,k] if j>0 */
    test   r14, r14
    jz     skip_j_minus
    mov    rbx, [rbp-40]
    imul   rbx, rsi
    add    rbx, r14
    dec    rbx
    imul   rbx, rdx
    add    rbx, r15
    movsd  xmm1, [r9 + rbx*8]
    subsd  xmm0, xmm1
skip_j_minus:

    /* subtract x[i,j+1,k] if j < ny-1 */
    mov    rcx, rsi
    dec    rcx
    cmp    r14, rcx
    jge    skip_j_plus
    mov    rbx, [rbp-40]
    imul   rbx, rsi
    add    rbx, r14
    inc    rbx
    imul   rbx, rdx
    add    rbx, r15
    movsd  xmm1, [r9 + rbx*8]
    subsd  xmm0, xmm1
skip_j_plus:

    /* subtract x[i,j,k-1] if k>0 */
    test   r15, r15
    jz     skip_k_minus
    mov    rbx, [rbp-64]
    dec    rbx
    movsd  xmm1, [r9 + rbx*8]
    subsd  xmm0, xmm1
skip_k_minus:

    /* subtract x[i,j,k+1] if k < nz-1 */
    mov    rcx, rdx
    dec    rcx
    cmp    r15, rcx
    jge    skip_k_plus
    mov    rbx, [rbp-64]
    inc    rbx
    movsd  xmm1, [r9 + rbx*8]
    subsd  xmm0, xmm1
skip_k_plus:

    /* Store A(x) at q[index] */
    mov    rax, [rbp-64]
    movsd  [r12 + rax*8], xmm0
    
    inc    r13
    mov    rax, [rbp-8]      /* reload grid_size */
    jmp    compute_A_loop
A_done:

    /* Now r = b - A(x) -> work[0..gs) = r */
    /* work[gs..2gs) = p = r */
    xor    r13, r13
    mov    r14, [rbp-8]      /* grid_size */
    mov    r15, [rbp-16]     /* b */
    mov    rbx, [rbp-24]     /* x */
    mov    r12, [rbp-32]     /* work */
    
build_r_p:
    cmp    r13, r14
    jge    r_p_done
    movsd  xmm0, [r15 + r13*8]   /* b[i] */
    movsd  xmm1, [r12 + 2*r13*8] /* q[i] = A(x)[i] */
    subsd  xmm0, xmm1
    movsd  [r12 + r13*8], xmm0    /* r[i] */
    movsd  [r12 + r14*8 + r13*8], xmm0  /* p[i] = r[i] */
    inc    r13
    jmp    build_r_p
r_p_done:

    /* Compute rr = r.r */
    xorpd  xmm0, xmm0
    xor    r13, r13
    mov    r14, [rbp-8]
    mov    r12, [rbp-32]
rr_loop:
    cmp    r13, r14
    jge    rr_done
    movsd  xmm1, [r12 + r13*8]
    mulsd  xmm1, xmm1
    addsd  xmm0, xmm1
    inc    r13
    jmp    rr_loop
rr_done:
    movsd  [rbp-64], xmm0    /* store rr */
    movsd  [rbp-72], xmm0    /* store rr_new as well */

    /* Main iteration loop */
    mov    rbx, [rbp-8]      /* grid_size */
    mov    r12, [rbp-32]     /* work */
    
    xor    r15d, r15d        /* iter = 0 */
iteration_loop:
    cmp    r15, rcx          /* rcx = iters */
    jge    iteration_done

    /* Step 1: compute q = A(p) into work[2*gs..3*gs) */
    /* Copy p to temp location for A computation */
    /* We'll compute A directly using work[gs..2gs) as p */
    /* q area = work + 2*gs*8 */
    mov    r14, rbx
    shl    r14, 1            /* 2*grid_size */
    lea    r12, [r10 + r14*8] /* q area */
    
    /* Compute A(p) = similar to A(x) but with p instead of x */
    xor    r13, r13
compute_Ap_loop:
    cmp    r13, rbx
    jge    Ap_done
    
    /* Convert index to (i,j,k) */
    mov    rax, rsi
    imul   rax, rdx
    mov    r14, r13
    xor    rdx, rdx
    div    r14
    mov    [rbp-40], rax     /* i */
    mov    r15, rdx
    mov    rax, r15
    xor    rdx, rdx
    div    r14               /* actually divide by nz */
    mov    r14, rax          /* j */
    mov    r15, rdx          /* k */
    mov    [rbp-48], r14
    mov    [rbp-56], r15
    
    /* idx = (i*ny+j)*nz + k */
    mov    rax, [rbp-40]
    imul   rax, rsi
    add    rax, r14
    imul   rax, rdx
    add    rax, r15
    mov    [rbp-64], rax
    
    /* value = 6*p[idx] */
    mov    rax, [rbp-64]
    movsd  xmm0, [r10 + rbx*8 + rax*8]  /* p[idx] from work[gs..) */
    mulsd  xmm0, [six]
    
    /* subtract p[i-1,j,k] if i>0 */
    mov    rax, [rbp-40]
    test   rax, rax
    jz     skip_Ap_i_minus
    dec    rax
    imul   rax, rsi
    add    rax, r14
    imul   rax, rdx
    add    rax, r15
    movsd  xmm1, [r10 + rbx*8 + rax*8]
    subsd  xmm0, xmm1
skip_Ap_i_minus:

    /* subtract p[i+1,j,k] if i<nx-1 */
    mov    rax, [rbp-40]
    mov    rcx, [rbp-72]     /* nx */
    dec    rcx
    cmp    rax, rcx
    jge    skip_Ap_i_plus
    inc    rax
    imul   rax, rsi
    add    rax, r14
    imul   rax, rdx
    add    rax, r15
    movsd  xmm1, [r10 + rbx*8 + rax*8]
    subsd  xmm0, xmm1
skip_Ap_i_plus:

    /* subtract p[i,j-1,k] if j>0 */
    test   r14, r14
    jz     skip_Ap_j_minus
    dec    r14
    mov    rax, [rbp-40]
    imul   rax, rsi
    add    rax, r14
    imul   rax, rdx
    add    rax, r15
    movsd  xmm1, [r10 + rbx*8 + rax*8]
    subsd  xmm0, xmm1
    inc    r14
skip_Ap_j_minus:

    /* subtract p[i,j+1,k] if j<ny-1 */
    mov    rcx, rsi
    dec    rcx
    cmp    r14, rcx
    jge    skip_Ap_j_plus
    mov    rax, [rbp-40]
    imul   rax, rsi
    add    rax, r14
    inc    rax
    imul   rax, rdx
    add    rax, r15
    movsd  xmm1, [r10 + rbx*8 + rax*8]
    subsd  xmm0, xmm1
skip_Ap_j_plus:

    /* subtract p[i,j,k-1] if k>0 */
    test   r15, r15
    jz     skip_Ap_k_minus
    mov    rax, [rbp-64]
    dec    rax
    movsd  xmm1, [r10 + rbx*8 + rax*8]
    subsd  xmm0, xmm1
skip_Ap_k_minus:

    /* subtract p[i,j,k+1] if k<nz-1 */
    mov    rcx, rdx
    dec    rcx
    cmp    r15, rcx
    jge    skip_Ap_k_plus
    mov    rax, [rbp-64]
    inc    rax
    movsd  xmm1, [r10 + rbx*8 + rax*8]
    subsd  xmm0, xmm1
skip_Ap_k_plus:

    /* Store q[idx] */
    mov    rax, [rbp-64]
    movsd  [r12 + rax*8], xmm0
    
    inc    r13
    jmp    compute_Ap_loop
Ap_done:

    /* Step 2: compute alpha = rr / (p.q) */
    /* p.q = sum(p[i]*q[i]) */
    xorpd  xmm0, xmm0
    xor    r13, r13
pq_loop:
    cmp    r13, rbx
    jge    pq_done
    movsd  xmm1, [r10 + rbx*8 + r13*8]  /* p[i] */
    movsd  xmm2, [r12 + r13*8]          /* q[i] */
    mulsd  xmm1, xmm2
    addsd  xmm0, xmm1
    inc    r13
    jmp    pq_loop
pq_done:
    movsd  xmm1, [rbp-64]   /* rr */
    divsd  xmm1, xmm0       /* alpha = rr/(p.q) */
    movsd  [rbp-80], xmm1   /* store alpha */

    /* Step 3: x = x + alpha*p */
    xorpd  xmm3, xmm3       /* will hold alpha */
    movsd  xmm3, [rbp-80]
    xor    r13, r13
add_x_loop:
    cmp    r13, rbx
    jge    add_x_done
    movsd  xmm0, [r9 + r13*8]          /* x[i] */
    movsd  xmm1, [r10 + rbx*8 + r13*8] /* p[i] */
    mulsd  xmm1, xmm3
    addsd  xmm0, xmm1
    movsd  [r9 + r13*8], xmm0
    inc    r13
    jmp    add_x_loop
add_x_done:

    /* Step 4: r = r - alpha*q */
    xor    r13, r13
sub_r_loop:
    cmp    r13, rbx
    jge    sub_r_done
    movsd  xmm0, [r10 + r13*8]         /* r[i] */
    movsd  xmm1, [r12 + r13*8]         /* q[i] */
    mulsd  xmm1, xmm3
    subsd  xmm0, xmm1
    movsd  [r10 + r13*8], xmm0
    inc    r13
    jmp    sub_r_loop
sub_r_done:

    /* Step 5: compute rr_new = r.r */
    xorpd  xmm0, xmm0
    xor    r13, r13
rr_new_loop:
    cmp    r13, rbx
    jge    rr_new_done
    movsd  xmm1, [r10 + r13*8]
    mulsd  xmm1, xmm1
    addsd  xmm0, xmm1
    inc    r13
    jmp    rr_new_loop
rr_new_done:
    movsd  [rbp-72], xmm0   /* rr_new */

    /* Step 6: p = r + (rr_new/rr)*p */
    movsd  xmm2, [rbp-64]   /* old rr */
    divsd  xmm0, xmm2       /* beta = rr_new/rr */
    movsd  [rbp-88], xmm0   /* store beta */
    
    xor    r13, r13
update_p_loop:
    cmp    r13, rbx
    jge    update_p_done
    movsd  xmm1, [r10 + r13*8]          /* r[i] */
    movsd  xmm2, [r10 + rbx*8 + r13*8]  /* p[i] */
    mulsd  xmm2, [rbp-88]
    addsd  xmm1, xmm2
    movsd  [r10 + rbx*8 + r13*8], xmm1  /* new p[i] */
    inc    r13
    jmp    update_p_loop
update_p_done:

    /* Step 7: rr = rr_new */
    movsd  xmm0, [rbp-72]
    movsd  [rbp-64], xmm0

    /* Update iteration counter */
    inc    r15d
    jmp    iteration_loop

iteration_done:
    /* Return rr in xmm0 */
    movsd  xmm0, [rbp-64]
    
    add    rsp, 64
    pop    r15
    pop    r14
    pop    r13
    pop    r12
    pop    rbx
    pop    rbp
    ret

    .section .rodata
six:    .double 6.0

    .size cg, .-cg
