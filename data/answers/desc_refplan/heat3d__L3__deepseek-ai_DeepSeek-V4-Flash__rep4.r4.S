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
    /* Convert to half-steps */
    addq %rdi, %rdi                /* rdi = 2*tsteps */

    /* r15 = 8*n*n bytes per i-plane */
    movq %rsi, %rax
    imulq %rsi, %rax
    shlq $3, %rax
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
    /* compute i*n */
    movq %r8, %rax
    imulq %rsi, %rax               /* rax = i*n */
    
    /* j from 1 to n-2 */
    movq $1, %r9
    leaq -2(%rsi), %rbx
    cmpq %rbx, %r9
    jg .Lnext_i

.Lj_loop:
    /* compute offset in rbx: (i*n + j)*n*8 */
    movq %rax, %rbx
    addq %r9, %rbx
    imulq %rsi, %rbx
    shlq $3, %rbx                  /* rbx = 8*offset */

    /* source line pointer r12 = rdx + rbx */
    leaq (%rdx,%rbx), %r12
    /* dest line pointer r13 = rcx + rbx */
    leaq (%rcx,%rbx), %r13

    /* compute line pointers */
    /* i-1: rbp = r12 - r15 */
    movq %r12, %rbp
    subq %r15, %rbp
    /* i+1: r14 = r12 + r15 */
    movq %r12, %r14
    addq %r15, %r14

    /* j-1: rbx = r12 - 8*n */
    movq %rsi, %rbx
    shlq $3, %rbx
    leaq (%r12,%rbx), %r14         /* j+1 goes to r14 */
    leaq (%r12,%rbx), %r15         /* but we need separate */ 
    /* actually compute properly */
    movq %r12, %rbx
    subq %r15, %rbx                /* j-1 = r12 - r15 is wrong, need 8*n */
    /* compute 8*n */
    movq %rsi, %rbx
    shlq $3, %rbx
    /* j-1 = r12 - rbx, j+1 = r12 + rbx */
    movq %r12, %r15                /* save r12 in r15 (but r15 is plane size) */
    
    /* This is getting messy. Let me use a better register allocation */
    
    /* Registers:
       r12 = current line
       rbp = i-1 line
       r14 = i+1 line
       r13 = dest line
       r10 = k
       r11 = loop bounds
       Need rbx for j-1 and another for j+1 */
    
    movq %r12, %rbx                /* j-1 */
    movq %rsi, %rax
    shlq $3, %rax
    subq %rax, %rbx                /* rbx = j-1 line */
    movq %r12, %r15                /* j+1 */
    addq %rax, %r15                /* r15 = j+1 line */

    /* setup for k vector loop: r11 = 1 + ((n-2) & -4) */
    leaq -2(%rsi), %r11
    andq $-4, %r11
    addq $1, %r11

    /* k from 1 to r11-1 (vector) */
    movq $1, %r10

    cmpq %r11, %r10
    jge .Lk_scalar_start

.Lk_vector_loop:
    /* load c = [r12 + 8*k] */
    vmovupd (%r12,%r10,8), %ymm0   /* ymm0 = c */
    
    /* d_i = i+1 + i-1 - 2*c */
    vmovupd (%r14,%r10,8), %ymm1   /* ymm1 = i+1 */
    vmovupd (%rbp,%r10,8), %ymm2   /* ymm2 = i-1 */
    vaddpd %ymm1, %ymm2, %ymm3
    vaddpd %ymm0, %ymm0, %ymm4
    vsubpd %ymm4, %ymm3, %ymm3     /* d_i */

    /* d_j = j+1 + j-1 - 2*c */
    vmovupd (%r15,%r10,8), %ymm1   /* ymm1 = j+1 */
    vmovupd (%rbx,%r10,8), %ymm2   /* ymm2 = j-1 */
    vaddpd %ymm1, %ymm2, %ymm4
    vaddpd %ymm0, %ymm0, %ymm5
    vsubpd %ymm5, %ymm4, %ymm4     /* d_j */

    /* d_k = (k+1) + (k-1) - 2*c */
    vmovupd 8(%r12,%r10,8), %ymm1  /* k+1 */
    vmovupd -8(%r12,%r10,8), %ymm2 /* k-1 */
    vaddpd %ymm1, %ymm2, %ymm5
    vaddpd %ymm0, %ymm0, %ymm1
    vsubpd %ymm1, %ymm5, %ymm5     /* d_k */

    /* result = c + 0.125*d_i + 0.125*d_j + 0.125*d_k */
    vmulpd %ymm15, %ymm3, %ymm3
    vmulpd %ymm15, %ymm4, %ymm4
    vmulpd %ymm15, %ymm5, %ymm5
    vaddpd %ymm0, %ymm3, %ymm3
    vaddpd %ymm3, %ymm4, %ymm3
    vaddpd %ymm3, %ymm5, %ymm3

    /* store to dest */
    vmovupd %ymm3, (%r13,%r10,8)

    addq $4, %r10
    cmpq %r11, %r10
    jl .Lk_vector_loop

.Lk_scalar_start:
    /* scalar loop: for k from r10 while k < n-1 */
    leaq -1(%rsi), %r11
    cmpq %r11, %r10
    jge .Lj_next

.Lk_scalar_loop:
    movsd (%r12,%r10,8), %xmm0    /* c */
    movsd (%r14,%r10,8), %xmm1    /* i+1 */
    movsd (%rbp,%r10,8), %xmm2    /* i-1 */
    addsd %xmm1, %xmm2
    addsd %xmm0, %xmm0
    subsd %xmm0, %xmm2            /* d_i */

    movsd (%r15,%r10,8), %xmm1    /* j+1 */
    movsd (%rbx,%r10,8), %xmm3    /* j-1 */
    addsd %xmm1, %xmm3
    movsd (%r12,%r10,8), %xmm0    /* reload c */
    addsd %xmm0, %xmm0
    subsd %xmm0, %xmm3            /* d_j */

    movsd 8(%r12,%r10,8), %xmm1   /* k+1 */
    movsd -8(%r12,%r10,8), %xmm4  /* k-1 */
    addsd %xmm1, %xmm4
    movsd (%r12,%r10,8), %xmm0    /* c */
    addsd %xmm0, %xmm0
    subsd %xmm0, %xmm4            /* d_k */

    movsd (%r12,%r10,8), %xmm0    /* c */
    movsd %xmm2, %xmm5
    mulsd %xmm15, %xmm5
    addsd %xmm0, %xmm5
    movsd %xmm3, %xmm6
    mulsd %xmm15, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm4, %xmm7
    mulsd %xmm15, %xmm7
    addsd %xmm7, %xmm5
    movsd %xmm5, (%r13,%r10,8)

    incq %r10
    cmpq %r11, %r10
    jl .Lk_scalar_loop

.Lj_next:
    incq %r9
    leaq -2(%rsi), %rbx
    cmpq %rbx, %r9
    jl .Lj_loop

.Lnext_i:
    incq %r8
    leaq -2(%rsi), %rbx
    cmpq %rbx, %r8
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

    .text
.size heat3d, .-heat3d
