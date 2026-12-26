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
    sub    $80, %rsp

    /* Load parameters */
    mov    %rdi, -16(%rbp)      /* nx */
    mov    %rsi, -24(%rbp)      /* ny */
    mov    %rdx, -32(%rbp)      /* nz */
    mov    %rcx, -40(%rbp)      /* iters */
    mov    %r8,  -48(%rbp)      /* b */
    mov    %r9,  -56(%rbp)      /* x */
    mov    16(%rbp), %r10       /* work */

    /* Compute grid_size = nx*ny*nz */
    mov    -16(%rbp), %rax
    imul   -24(%rbp), %rax
    imul   -32(%rbp), %rax
    mov    %rax, -64(%rbp)      /* grid_size */

    /* r = work[0..gs), p = work[gs..2gs), q = work[2gs..3gs) */
    mov    %r10, %r12           /* r pointer */
    lea    (%r10,%rax,8), %r13  /* p pointer */
    lea    (%r10,%rax,16), %r14 /* q pointer */

    /* Step 1: compute r = b - A(x) */
    /* We'll compute A(x) into q area first (using r14 as scratch), then subtract */
    xor    %r15, %r15
init_A_loop:
    cmp    %rax, %r15
    jge    init_A_done
    /* compute A(x)[idx] */
    mov    %r15, %rbx           /* idx */
    /* compute i */
    mov    -24(%rbp), %rdi
    imul   -32(%rbp), %rdi      /* ny*nz */
    mov    %rbx, %rax
    xor    %rdx, %rdx
    div    %rdi
    mov    %rax, %r8            /* i */
    mov    %rdx, %r9            /* rem = j*nz+k */
    /* compute j, k from rem */
    mov    -32(%rbp), %rcx      /* nz */
    mov    %r9, %rax
    xor    %rdx, %rdx
    div    %rcx
    mov    %rax, %r11           /* j */
    mov    %rdx, %rsi           /* k */

    /* compute idx = (i*ny+j)*nz + k */
    mov    %r8, %rax
    imul   -24(%rbp), %rax
    add    %r11, %rax
    imul   -32(%rbp), %rax
    add    %rsi, %rax
    mov    %rax, %rbx           /* idx */

    /* init value = 6*x[idx] */
    mov    $0x4018000000000000, %rax   /* 6.0 in double */
    movq   %rax, %xmm0
    mulsd  -56(%rbp), %xmm0     /* but this is wrong: need to load x[idx] */
    /* fix: load x[idx] */
    mov    -56(%rbp), %rdi
    movsd  (%rdi,%rbx,8), %xmm1
    movsd  %xmm1, %xmm0
    mulsd  .LC0(%rip), %xmm0

    /* i>0 : subtract x[i-1,j,k] */
    test   %r8, %r8
    jz     skip_im
    mov    %r8, %rax
    dec    %rax
    imul   -24(%rbp), %rax
    add    %r11, %rax
    imul   -32(%rbp), %rax
    add    %rsi, %rax
    mov    -56(%rbp), %rdi
    movsd  (%rdi,%rax,8), %xmm2
    subsd  %xmm2, %xmm0
skip_im:

    /* i<nx-1 : subtract x[i+1,j,k] */
    mov    -16(%rbp), %rax
    dec    %rax
    cmp    %r8, %rax
    jle    skip_ip
    mov    %r8, %rax
    inc    %rax
    imul   -24(%rbp), %rax
    add    %r11, %rax
    imul   -32(%rbp), %rax
    add    %rsi, %rax
    mov    -56(%rbp), %rdi
    movsd  (%rdi,%rax,8), %xmm2
    subsd  %xmm2, %xmm0
skip_ip:

    /* j>0 : subtract x[i,j-1,k] */
    test   %r11, %r11
    jz     skip_jm
    mov    %r8, %rax
    imul   -24(%rbp), %rax
    add    %r11, %rax
    dec    %rax
    imul   -32(%rbp), %rax
    add    %rsi, %rax
    mov    -56(%rbp), %rdi
    movsd  (%rdi,%rax,8), %xmm2
    subsd  %xmm2, %xmm0
skip_jm:

    /* j<ny-1 : subtract x[i,j+1,k] */
    mov    -24(%rbp), %rax
    dec    %rax
    cmp    %r11, %rax
    jle    skip_jp
    mov    %r8, %rax
    imul   -24(%rbp), %rax
    add    %r11, %rax
    inc    %rax
    imul   -32(%rbp), %rax
    add    %rsi, %rax
    mov    -56(%rbp), %rdi
    movsd  (%rdi,%rax,8), %xmm2
    subsd  %xmm2, %xmm0
skip_jp:

    /* k>0 : subtract x[i,j,k-1] */
    test   %rsi, %rsi
    jz     skip_km
    mov    %rbx, %rax
    dec    %rax
    mov    -56(%rbp), %rdi
    movsd  (%rdi,%rax,8), %xmm2
    subsd  %xmm2, %xmm0
skip_km:

    /* k<nz-1 : subtract x[i,j,k+1] */
    mov    -32(%rbp), %rax
    dec    %rax
    cmp    %rsi, %rax
    jle    skip_kp
    mov    %rbx, %rax
    inc    %rax
    mov    -56(%rbp), %rdi
    movsd  (%rdi,%rax,8), %xmm2
    subsd  %xmm2, %xmm0
skip_kp:

    /* store q[idx] = A(x)[idx] initially into q area (r14) */
    mov    %r14, %rdi
    movsd  %xmm0, (%rdi,%rbx,8)
    inc    %r15
    mov    -64(%rbp), %rax
    jmp    init_A_loop
init_A_done:

    /* compute r = b - A(x) into work[0..gs) */
    mov    -64(%rbp), %rcx
    xor    %r15, %r15
r_init_loop:
    cmp    %rcx, %r15
    jge    r_init_done
    mov    -48(%rbp), %rdi
    movsd  (%rdi,%r15,8), %xmm0  /* b[i] */
    mov    %r14, %rdi
    movsd  (%rdi,%r15,8), %xmm1  /* A(x)[i] */
    subsd  %xmm1, %xmm0
    mov    %r12, %rdi
    movsd  %xmm0, (%rdi,%r15,8)  /* r[i] */
    mov    %r13, %rdi
    movsd  %xmm0, (%rdi,%r15,8)  /* p[i] = r[i] */
    inc    %r15
    jmp    r_init_loop
r_init_done:

    /* compute rr = r.r */
    xorpd  %xmm0, %xmm0
    mov    -64(%rbp), %rcx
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
    movsd  %xmm0, -72(%rbp)     /* rr */

    /* main iteration loop */
    mov    -40(%rbp), %rcx
    test   %rcx, %rcx
    jle    done

    xor    %r15, %r15          /* iter counter */

iter_loop:
    cmp    %r15, %rcx
    jge    done

    /* Step 1: q = A(p) */
    /* compute into q area (r14) */
    mov    -64(%rbp), %rax
    xor    %rbx, %rbx
compute_q_loop:
    cmp    %rax, %rbx
    jge    compute_q_done
    /* compute i,j,k from idx */
    mov    -24(%rbp), %rdi
    imul   -32(%rbp), %rdi
    mov    %rbx, %rax
    xor    %rdx, %rdx
    div    %rdi
    mov    %rax, %r8
    mov    %rdx, %r9
    mov    -32(%rbp), %rcx
    mov    %r9, %rax
    xor    %rdx, %rdx
    div    %rcx
    mov    %rax, %r11
    mov    %rdx, %rsi

    /* idx = (i*ny+j)*nz + k */
    mov    %r8, %rax
    imul   -24(%rbp), %rax
    add    %r11, %rax
    imul   -32(%rbp), %rax
    add    %rsi, %rax
    mov    %rax, %rbx

    /* value = 6*p[idx] */
    mov    %r13, %rdi
    movsd  (%rdi,%rbx,8), %xmm0
    mulsd  .LC0(%rip), %xmm0

    /* i>0 */
    test   %r8, %r8
    jz     skip_pim
    mov    %r8, %rax
    dec    %rax
    imul   -24(%rbp), %rax
    add    %r11, %rax
    imul   -32(%rbp), %rax
    add    %rsi, %rax
    mov    %r13, %rdi
    movsd  (%rdi,%rax,8), %xmm2
    subsd  %xmm2, %xmm0
skip_pim:

    /* i<nx-1 */
    mov    -16(%rbp), %rax
    dec    %rax
    cmp    %r8, %rax
    jle    skip_pip
    mov    %r8, %rax
    inc    %rax
    imul   -24(%rbp), %rax
    add    %r11, %rax
    imul   -32(%rbp), %rax
    add    %rsi, %rax
    mov    %r13, %rdi
    movsd  (%rdi,%rax,8), %xmm2
    subsd  %xmm2, %xmm0
skip_pip:

    /* j>0 */
    test   %r11, %r11
    jz     skip_pjm
    mov    %r8, %rax
    imul   -24(%rbp), %rax
    add    %r11, %rax
    dec    %rax
    imul   -32(%rbp), %rax
    add    %rsi, %rax
    mov    %r13, %rdi
    movsd  (%rdi,%rax,8), %xmm2
    subsd  %xmm2, %xmm0
skip_pjm:

    /* j<ny-1 */
    mov    -24(%rbp), %rax
    dec    %rax
    cmp    %r11, %rax
    jle    skip_pjp
    mov    %r8, %rax
    imul   -24(%rbp), %rax
    add    %r11, %rax
    inc    %rax
    imul   -32(%rbp), %rax
    add    %rsi, %rax
    mov    %r13, %rdi
    movsd  (%rdi,%rax,8), %xmm2
    subsd  %xmm2, %xmm0
skip_pjp:

    /* k>0 */
    test   %rsi, %rsi
    jz     skip_pkm
    mov    %rbx, %rax
    dec    %rax
    mov    %r13, %rdi
    movsd  (%rdi,%rax,8), %xmm2
    subsd  %xmm2, %xmm0
skip_pkm:

    /* k<nz-1 */
    mov    -32(%rbp), %rax
    dec    %rax
    cmp    %rsi, %rax
    jle    skip_pkp
    mov    %rbx, %rax
    inc    %rax
    mov    %r13, %rdi
    movsd  (%rdi,%rax,8), %xmm2
    subsd  %xmm2, %xmm0
skip_pkp:

    /* store q[idx] */
    mov    %r14, %rdi
    movsd  %xmm0, (%rdi,%rbx,8)
    inc    %rbx
    mov    -64(%rbp), %rax
    jmp    compute_q_loop
compute_q_done:

    /* Step 2: alpha = rr / (p.q) */
    xorpd  %xmm0, %xmm0
    mov    -64(%rbp), %rcx
    xor    %r15, %r15
pq_loop:
    cmp    %rcx, %r15
    jge    pq_done
    mov    %r13, %rdi
    movsd  (%rdi,%r15,8), %xmm1  /* p[i] */
    mov    %r14, %rdi
    movsd  (%rdi,%r15,8), %xmm2  /* q[i] */
    mulsd  %xmm2, %xmm1
    addsd  %xmm1, %xmm0
    inc    %r15
    jmp    pq_loop
pq_done:
    movsd  -72(%rbp), %xmm1
    divsd  %xmm0, %xmm1
    movsd  %xmm1, -80(%rbp)      /* alpha */

    /* Step 3: x = x + alpha*p */
    mov    -80(%rbp), %xmm1
    mov    -64(%rbp), %rcx
    xor    %r15, %r15
x_update_loop:
    cmp    %rcx, %r15
    jge    x_update_done
    mov    -56(%rbp), %rdi
    movsd  (%rdi,%r15,8), %xmm0
    mov    %r13, %rdi
    movsd  (%rdi,%r15,8), %xmm2
    mulsd  %xmm2, %xmm1
    addsd  %xmm1, %xmm0
    mov    -56(%rbp), %rdi
    movsd  %xmm0, (%rdi,%r15,8)
    inc    %r15
    mov    -80(%rbp), %xmm1       /* reload alpha */
    jmp    x_update_loop
x_update_done:

    /* Step 4: r = r - alpha*q */
    mov    -80(%rbp), %xmm1
    mov    -64(%rbp), %rcx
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
    mov    -80(%rbp), %xmm1
    jmp    r_update_loop
r_update_done:

    /* Step 5: compute rr_new = r.r */
    xorpd  %xmm0, %xmm0
    mov    -64(%rbp), %rcx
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
    movsd  %xmm0, -88(%rbp)     /* rr_new */

    /* Step 6: p = r + beta*p, beta = rr_new/rr */
    movsd  -88(%rbp), %xmm0
    divsd  -72(%rbp), %xmm0
    movsd  %xmm0, -96(%rbp)     /* beta */

    mov    -64(%rbp), %rcx
    xor    %r15, %r15
p_update_loop:
    cmp    %rcx, %r15
    jge    p_update_done
    mov    %r12, %rdi
    movsd  (%rdi,%r15,8), %xmm1  /* r[i] */
    mov    %r13, %rdi
    movsd  (%rdi,%r15,8), %xmm2  /* p[i] */
    mulsd  -96(%rbp), %xmm2
    addsd  %xmm2, %xmm1
    mov    %r13, %rdi
    movsd  %xmm1, (%rdi,%r15,8)
    inc    %r15
    jmp    p_update_loop
p_update_done:

    /* Step 7: rr = rr_new */
    movsd  -88(%rbp), %xmm0
    movsd  %xmm0, -72(%rbp)

    inc    %r15
    mov    -40(%rbp), %rcx
    jmp    iter_loop

done:
    movsd  -72(%rbp), %xmm0

    add    $80, %rsp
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
