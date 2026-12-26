    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    /* Convert to half-steps: rdi = 2*tsteps */
    addq %rdi, %rdi                /* rdi = 2*tsteps */

    /* r15 = 8*n*n bytes per i-plane */
    movq %rsi, %rax
    imulq %rsi, %rax               /* rax = n*n */
    shlq $3, %rax                  /* rax = 8*n*n */
    movq %rax, %r15

    /* Load 0.125 into ymm15 */
    vbroadcastsd .Lcst(%rip), %ymm15

.Lhalf_step_loop:
    /* i from 1 to n-2 */
    movq $1, %r8
    leaq -2(%rsi), %rax
    cmpq %rax, %r8
    jg .Lhalf_step_done

.Li_loop:
    /* compute i*n in rbx (temporary) */
    movq %r8, %rax
    imulq %rsi, %rax               /* rax = i*n */
    /* j from 1 to n-2 */
    movq $1, %r9

.Lj_loop:
    /* offset = (i*n + j)*n in rax */
    movq %rax, %rbx                /* rbx = i*n */
    addq %r9, %rbx                 /* rbx = i*n + j */
    imulq %rsi, %rbx               /* rbx = (i*n + j)*n */
    shlq $3, %rbx                  /* rbx = 8*offset */

    /* source line pointer rax = rdx(==A/B) + rbx */
    movq %rdx, %rax
    addq %rbx, %rax                /* rax = source + offset bytes */

    /* destination line pointer r14 = rcx + rbx */
    movq %rcx, %r14
    addq %rbx, %r14                /* r14 = dest + offset */

    /* line pointers */
    movq %rax, %rbp
    subq %r15, %rbp                /* rbp = source - plane_size (i-1) */
    movq %rax, %r12
    addq %r15, %r12                /* r12 = source + plane_size (i+1) */

    /* Need to compute:
       j-1: rax - 8*n
       j+1: rax + 8*n
       We can use r13 and keep original rax unchanged temporarily */
    movq %rsi, %r13
    shlq $3, %r13                  /* r13 = 8*n */

    movq %rax, %rbx
    subq %r13, %rbx                /* rbx = source - 8*n (j-1) */
    movq %rax, %rbp2               /* save source in rbp2 (but rbp already used) */
    /* Since we already used rbp above, we can rbp = j+1 temporarily */
    addq %r13, %rbp                /* rbp = source + 8*n (j+1) */

    /* Now we have:
       rax = source
       r15 = plane_size
       r12 = i+1 line
       rbp = j+1 line
       rbx = j-1 line
       Need i-1: we can compute again */
    movq %rax, %r13
    subq %r15, %r13                /* r13 = i-1 line */

    /* setup for k loop */
    /* r11 = 1 + ((n - 2) & -4) = end index for vector part */
    leaq -2(%rsi), %r11            /* r11 = n-2 */
    movq %r11, %rcx                /* save n-2 in rcx (but rcx currently dest!) */
    /* we can recompute r11 later since n is rsi free? but rsi needed too */
    /* Better: store n-2 in r13 */
    movq %rsi, %r13
    subq $2, %r13                  /* r13 = n-2 */
    movq %r13, %rax_tmp            /* but we need reg, better keep r13 */

    /* r11 = 1 + (r13 & -4) */
    movq %r13, %r11
    andq $-4, %r11
    addq $1, %r11

    /* k from 1 to r11-1 (vector) */
    movq $1, %r10                  /* k = 1 */

    cmpq %r11, %r10
    jge .Lk_scalar_start

.Lk_vector_loop:
    /* load c = [rax + 8*k] */
    vmovupd (%rax,%r10,8), %ymm0   /* ymm0 = c */
    /* i+1: r12 at k */
    vmovupd (%r12,%r10,8), %ymm1   /* ymm1 = i+1 */
    /* i-1: r13 at k */
    vmovupd (%r13,%r10,8), %ymm2   /* ymm2 = i-1 */
    /* d_i = (i+1) - c - c + i-1 */
    vaddpd %ymm1, %ymm2, %ymm3     /* ymm3 = i+1 + i-1 */
    vaddpd %ymm0, %ymm0, %ymm4     /* ymm4 = 2*c */
    vsubpd %ymm4, %ymm3, %ymm3     /* ymm3 = d_i */

    /* j+1: rbp at k */
    vmovupd (%rbp,%r10,8), %ymm1   /* ymm1 = j+1 */
    /* j-1: rbx at k */
    vmovupd (%rbx,%r10,8), %ymm2   /* ymm2 = j-1 */
    vaddpd %ymm1, %ymm2, %ymm4     /* ymm4 = j+1 + j-1 */
    vsubpd %ymm0, %ymm0, %ymm5     /* ymm5 = 2*c? actually recompute */
    vaddpd %ymm0, %ymm0, %ymm5     /* ymm5 = 2*c */
    vsubpd %ymm5, %ymm4, %ymm4     /* ymm4 = d_j */

    /* k+1 at rax+8*k+8 */
    vmovupd 8(%rax,%r10,8), %ymm1  /* ymm1 = k+1 */
    /* k-1 at rax+8*k-8 */
    vmovupd -8(%rax,%r10,8), %ymm2 /* ymm2 = k-1 */
    vaddpd %ymm1, %ymm2, %ymm5     /* ymm5 = k+1+k-1 */
    vaddpd %ymm0, %ymm0, %ymm1     /* ymm1 = 2*c */
    vsubpd %ymm1, %ymm5, %ymm5     /* ymm5 = d_k */

    /* result = c + 0.125*d_i + 0.125*d_j + 0.125*d_k */
    vmulpd %ymm15, %ymm3, %ymm3    /* 0.125*d_i */
    vmulpd %ymm15, %ymm4, %ymm4    /* 0.125*d_j */
    vmulpd %ymm15, %ymm5, %ymm5    /* 0.125*d_k */
    vaddpd %ymm0, %ymm3, %ymm3     /* c + d_i*0.125 */
    vaddpd %ymm3, %ymm4, %ymm3     /* + d_j*0.125 */
    vaddpd %ymm3, %ymm5, %ymm3     /* + d_k*0.125 */

    /* store to dest */
    vmovupd %ymm3, (%r14,%r10,8)

    addq $4, %r10
    cmpq %r11, %r10
    jl .Lk_vector_loop

.Lk_scalar_start:
    /* scalar loop: for k from r10 while k < n-1 */
    movq %r13, %r11               /* r11 = n-2 */
    incq %r11                     /* r11 = n-1 */
    cmpq %r11, %r10
    jge .Lj_next

.Lk_scalar_loop:
    /* load scalar c */
    movsd (%rax,%r10,8), %xmm0    /* c */
    movsd (%r12,%r10,8), %xmm1    /* i+1 */
    movsd (%r13,%r10,8), %xmm2    /* i-1 */
    addsd %xmm1, %xmm2
    addsd %xmm0, %xmm0
    subsd %xmm0, %xmm2            /* d_i */

    movsd (%rbp,%r10,8), %xmm1    /* j+1 */
    movsd (%rbx,%r10,8), %xmm3    /* j-1 */
    addsd %xmm1, %xmm3
    movsd (%rax,%r10,8), %xmm0    /* reload c */
    addsd %xmm0, %xmm0
    subsd %xmm0, %xmm3            /* d_j */

    movsd 8(%rax,%r10,8), %xmm1   /* k+1 */
    movsd -8(%rax,%r10,8), %xmm4  /* k-1 */
    addsd %xmm1, %xmm4
    movsd (%rax,%r10,8), %xmm0    /* c */
    addsd %xmm0, %xmm0
    subsd %xmm0, %xmm4            /* d_k */

    /* result */
    movsd (%rax,%r10,8), %xmm0    /* c */
    movsd %xmm2, %xmm5
    mulsd %xmm15, %xmm5           /* 0.125*d_i */
    addsd %xmm0, %xmm5
    movsd %xmm3, %xmm6
    mulsd %xmm15, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm4, %xmm7
    mulsd %xmm15, %xmm7
    addsd %xmm7, %xmm5
    movsd %xmm5, (%r14,%r10,8)

    incq %r10
    cmpq %r11, %r10
    jl .Lk_scalar_loop

.Lj_next:
    incq %r9
    cmpq %rsi, %r9
    jl .Lj_loop

    /* next i */
    incq %r8
    cmpq %rsi, %r8
    jl .Li_loop

.Lhalf_step_done:
    /* swap source and destination */
    movq %rdx, %rax
    movq %rcx, %rdx
    movq %rax, %rcx

    decq %rdi
    jnz .Lhalf_step_loop

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .section .rodata
.Lcst:
    .double 0.125
    .size heat3d, .-heat3d
