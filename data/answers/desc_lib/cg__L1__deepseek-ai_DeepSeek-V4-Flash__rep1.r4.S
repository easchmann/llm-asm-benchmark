    .text
    .globl cg
    .type cg, @function

cg:
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $64, %rsp

    /* Store parameters */
    mov    %rdi, -8(%rbp)       /* nx */
    mov    %rsi, -16(%rbp)      /* ny */
    mov    %rdx, -24(%rbp)      /* nz */
    mov    %rcx, -32(%rbp)      /* iters */
    mov    %r8,  -40(%rbp)      /* b */
    mov    %r9,  -48(%rbp)      /* x */
    mov    16(%rbp), %r10       /* work */

    /* Compute grid_size = nx*ny*nz */
    mov    -8(%rbp), %rax
    imul   -16(%rbp), %rax
    imul   -24(%rbp), %rax
    mov    %rax, -56(%rbp)      /* grid_size */

    /* Set up pointers: r = work[0..gs), p = work[gs..2gs), q = work[2gs..3gs) */
    mov    %r10, %r12           /* r */
    mov    %r10, %r13
    mov    -56(%rbp), %rax
    imul   $8, %rax, %rcx
    add    %rcx, %r13           /* p */
    mov    %r10, %r14
    mov    -56(%rbp), %rax
    imul   $16, %rax, %rcx
    add    %rcx, %r14           /* q */

    /* Step 1: Compute r = b - A(x), and p = r */
    /* We'll compute A(x) into q first, then r = b - q */
    
    /* Compute q = A(x) into work[2gs..3gs) */
    mov    -56(%rbp), %rax
    test   %rax, %rax
    jle    init_done

    xor    %r15, %r15           /* idx */
init_loop:
    /* Compute (i,j,k) from idx */
    mov    %r15, %rbx
    mov    -16(%rbp), %rdi
    imul   -24(%rbp), %rdi      /* ny*nz */
    mov    %rbx, %rax
    xor    %rdx, %rdx
    div    %rdi
    mov    %rax, %r8            /* i */
    mov    %rdx, %r9            /* rem */
    mov    -24(%rbp), %rcx
    mov    %r9, %rax
    xor    %rdx, %rdx
    div    %rcx
    mov    %rax, %r11           /* j */
    mov    %rdx, %rsi           /* k */

    /* Recompute idx from i,j,k (already in rbx) */
    
    /* value = 6*x[idx] */
    mov    -48(%rbp), %rdi
    movsd  (%rdi,%rbx,8), %xmm0
    mulsd  .LC0(%rip), %xmm0
    
    /* i > 0 */
    test   %r8, %r8
    jz     skip_im
    mov    %r8, %rax
    dec    %rax
    imul   -16(%rbp), %rax
    add    %r11, %rax
    imul   -24(%rbp), %rax
    add    %rsi, %rax
    mov    -48(%rbp), %rdi
    movsd  (%rdi,%rax,8), %xmm2
    subsd  %xmm2, %xmm0
skip_im:

    /* i < nx-1 */
    mov    -8(%rbp), %rax
    dec    %rax
    cmp    %r8, %rax
    jle    skip_ip
    mov    %r8, %rax
    inc    %rax
    imul   -16(%rbp), %rax
    add    %r11, %rax
    imul   -24(%rbp), %rax
    add    %rsi, %rax
    mov    -48(%rbp), %rdi
    movsd  (%rdi,%rax,8), %xmm2
    subsd  %xmm2, %xmm0
skip_ip:

    /* j > 0 */
    test   %r11, %r11
    jz     skip_jm
    mov    %r8, %rax
    imul   -16(%rbp), %rax
    add    %r11, %rax
    dec    %rax
    imul   -24(%rbp), %rax
    add    %rsi, %rax
    mov    -48(%rbp), %rdi
    movsd  (%rdi,%rax,8), %xmm2
    subsd  %xmm2, %xmm0
skip_jm:

    /* j < ny-1 */
    mov    -16(%rbp), %rax
    dec    %rax
    cmp    %r11, %rax
    jle    skip_jp
    mov    %r8, %rax
    imul   -16(%rbp), %rax
    add    %r11, %rax
    inc    %rax
    imul   -24(%rbp), %rax
    add    %rsi, %rax
    mov    -48(%rbp), %rdi
    movsd  (%rdi,%rax,8), %xmm2
    subsd  %xmm2, %xmm0
skip_jp:

    /* k > 0 */
    test   %rsi, %rsi
    jz     skip_km
    mov    %rbx, %rax
    dec    %rax
    mov    -48(%rbp), %rdi
    movsd  (%rdi,%rax,8), %xmm2
    subsd  %xmm2, %xmm0
skip_km:

    /* k < nz-1 */
    mov    -24(%rbp), %rax
    dec    %rax
    cmp    %rsi, %rax
    jle    skip_kp
    mov    %rbx, %rax
    inc    %rax
    mov    -48(%rbp), %rdi
    movsd  (%rdi,%rax,8), %xmm2
    subsd  %xmm2, %xmm0
skip_kp:

    /* Store A(x)[idx] to q */
    mov    %r14, %rdi
    movsd  %xmm0, (%rdi,%rbx,8)
    inc    %r15
    cmp    -56(%rbp), %r15
    jl     init_loop

init_done:
    /* r = b - A(x) = b - q, and p = r */
    mov    -56(%rbp), %rcx
    xor    %r15, %r15
r_init_loop:
    cmp    %rcx, %r15
    jge    r_init_done
    mov    -40(%rbp), %rdi
    movsd  (%rdi,%r15,8), %xmm0
    mov    %r14, %rdi
    movsd  (%rdi,%r15,8), %xmm1
    subsd  %xmm1, %xmm0
    mov    %r12, %rdi
    movsd  %xmm0, (%rdi,%r15,8)
    mov    %r13, %rdi
    movsd  %xmm0, (%rdi,%r15,8)
    inc    %r15
    jmp    r_init_loop
r_init_done:

    /* rr = r.r */
    xorpd  %xmm0, %xmm0
    mov    -56(%rbp), %rcx
    xor    %r15, %r15
rr_init_loop:
    cmp    %rcx, %r15
    jge    rr_init_done
    mov    %r12, %rdi
    movsd  (%rdi,%r15,8), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    inc    %r15
    jmp    rr_init_loop
rr_init_done:
    movsd  %xmm0, -64(%rbp)

    /* Main loop */
    mov    -32(%rbp), %rcx
    test   %rcx, %rcx
    jle    done

    xor    %r15, %r15
iter_loop:
    cmp    %r15, -32(%rbp)
    jge    done

    /* q = A(p) */
    mov    -56(%rbp), %rax
    test   %rax, %rax
    jle    compute_q_done

    xor    %rbx, %rbx
compute_q_loop:
    /* Compute (i,j,k) from idx */
    mov    %rbx, %r15
    mov    -16(%rbp), %rdi
    imul   -24(%rbp), %rdi
    mov    %r15, %rax
    xor    %rdx, %rdx
    div    %rdi
    mov    %rax, %r8
    mov    %rdx, %r9
    mov    -24(%rbp), %rcx
    mov    %r9, %rax
    xor    %rdx, %rdx
    div    %rcx
    mov    %rax, %r11
    mov    %rdx, %rsi
    
    /* idx = (i*ny+j)*nz+k already in rbx */
    
    /* value = 6*p[idx] */
    mov    %r13, %rdi
    movsd  (%rdi,%rbx,8), %xmm0
    mulsd  .LC0(%rip), %xmm0

    /* i > 0 */
    test   %r8, %r8
    jz     skip_pim
    mov    %r8, %rax
    dec    %rax
    imul   -16(%rbp), %rax
    add    %r11, %rax
    imul   -24(%rbp), %rax
    add    %rsi, %rax
    mov    %r13, %rdi
    movsd  (%rdi,%rax,8), %xmm2
    subsd  %xmm2, %xmm0
skip_pim:

    /* i < nx-1 */
    mov    -8(%rbp), %rax
    dec    %rax
    cmp    %r8, %rax
    jle    skip_pip
    mov    %r8, %rax
    inc    %rax
    imul   -16(%rbp), %rax
    add    %r11, %rax
    imul   -24(%rbp), %rax
    add    %rsi, %rax
    mov    %r13, %rdi
    movsd  (%rdi,%rax,8), %xmm2
    subsd  %xmm2, %xmm0
skip_pip:

    /* j > 0 */
    test   %r11, %r11
    jz     skip_pjm
    mov    %r8, %rax
    imul   -16(%rbp), %rax
    add    %r11, %rax
    dec    %rax
    imul   -24(%rbp), %rax
    add    %rsi, %rax
    mov    %r13, %rdi
    movsd  (%rdi,%rax,8), %xmm2
    subsd  %xmm2, %xmm0
skip_pjm:

    /* j < ny-1 */
    mov    -16(%rbp), %rax
    dec    %rax
    cmp    %r11, %rax
    jle    skip_pjp
    mov    %r8, %rax
    imul   -16(%rbp), %rax
    add    %r11, %rax
    inc    %rax
    imul   -24(%rbp), %rax
    add    %rsi, %rax
    mov    %r13, %rdi
    movsd  (%rdi,%rax,8), %xmm2
    subsd  %xmm2, %xmm0
skip_pjp:

    /* k > 0 */
    test   %rsi, %rsi
    jz     skip_pkm
    mov    %rbx, %rax
    dec    %rax
    mov    %r13, %rdi
    movsd  (%rdi,%rax,8), %xmm2
    subsd  %xmm2, %xmm0
skip_pkm:

    /* k < nz-1 */
    mov    -24(%rbp), %rax
    dec    %rax
    cmp    %rsi, %rax
    jle    skip_pkp
    mov    %rbx, %rax
    inc    %rax
    mov    %r13, %rdi
    movsd  (%rdi,%rax,8), %xmm2
    subsd  %xmm2, %xmm0
skip_pkp:

    /* Store q[idx] */
    mov    %r14, %rdi
    movsd  %xmm0, (%rdi,%rbx,8)
    inc    %rbx
    cmp    -56(%rbp), %rbx
    jl     compute_q_loop

compute_q_done:
    /* Compute alpha = rr / (p.q) */
    xorpd  %xmm0, %xmm0
    mov    -56(%rbp), %rcx
    xor    %r15, %r15
pq_loop:
    cmp    %rcx, %r15
    jge    pq_done
    mov    %r13, %rdi
    movsd  (%rdi,%r15,8), %xmm1
    mov    %r14, %rdi
    movsd  (%rdi,%r15,8), %xmm2
    mulsd  %xmm2, %xmm1
    addsd  %xmm1, %xmm0
    inc    %r15
    jmp    pq_loop
pq_done:
    movsd  -64(%rbp), %xmm1
    divsd  %xmm0, %xmm1
    movsd  %xmm1, -64(%rbp)     /* store alpha in -64 temporarily */

    /* x = x + alpha*p */
    movsd  -64(%rbp), %xmm1
    mov    -56(%rbp), %rcx
    xor    %r15, %r15
x_update_loop:
    cmp    %rcx, %r15
    jge    x_update_done
    mov    -48(%rbp), %rdi
    movsd  (%rdi,%r15,8), %xmm0
    mov    %r13, %rdi
    movsd  (%rdi,%r15,8), %xmm2
    mulsd  %xmm2, %xmm1
    addsd  %xmm1, %xmm0
    mov    -48(%rbp), %rdi
    movsd  %xmm0, (%rdi,%r15,8)
    inc    %r15
    movsd  -64(%rbp), %xmm1
    jmp    x_update_loop
x_update_done:

    /* r = r - alpha*q */
    movsd  -64(%rbp), %xmm1
    mov    -56(%rbp), %rcx
    xor    %r15, %r15
r_update_loop:
    cmp    %rcx, %r15
    jge    r_update_done
    mov    %r12, %rdi
    movsd  (%rdi,%r15,8), %xmm0
    mov    %r14, %rdi
    movsd  (%rdi,%r15,8), %xmm2
    mulsd  %xmm2, %xmm1
    subsd  %xmm1, %xmm0
    mov    %r12, %rdi
    movsd  %xmm0, (%rdi,%r15,8)
    inc    %r15
    movsd  -64(%rbp), %xmm1
    jmp    r_update_loop
r_update_done:

    /* Compute rr_new = r.r */
    xorpd  %xmm0, %xmm0
    mov    -56(%rbp), %rcx
    xor    %r15, %r15
rr_new_loop:
    cmp    %rcx, %r15
    jge    rr_new_done
    mov    %r12, %rdi
    movsd  (%rdi,%r15,8), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    inc    %r15
    jmp    rr_new_loop
rr_new_done:
    movsd  %xmm0, -56(%rbp)     /* rr_new in -56 */

    /* Compute beta = rr_new / rr_old */
    movsd  -56(%rbp), %xmm0
    divsd  -64(%rbp), %xmm0
    movsd  %xmm0, -64(%rbp)     /* store beta */

    /* p = r + beta*p */
    mov    -56(%rbp), %rcx
    xor    %r15, %r15
p_update_loop:
    cmp    %rcx, %r15
    jge    p_update_done
    mov    %r12, %rdi
    movsd  (%rdi,%r15,8), %xmm1
    mov    %r13, %rdi
    movsd  (%rdi,%r15,8), %xmm2
    mulsd  -64(%rbp), %xmm2
    addsd  %xmm2, %xmm1
    mov    %r13, %rdi
    movsd  %xmm1, (%rdi,%r15,8)
    inc    %r15
    jmp    p_update_loop
p_update_done:

    /* Update rr = rr_new */
    movsd  -56(%rbp), %xmm0
    movsd  %xmm0, -64(%rbp)

    inc    %r15
    mov    -32(%rbp), %rcx
    jmp    iter_loop

done:
    movsd  -64(%rbp), %xmm0

    add    $64, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

    .section .rodata
.LC0: .double 6.0

    .size cg, .-cg
