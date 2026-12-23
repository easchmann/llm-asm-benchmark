.section .rodata
.align 32
.LC0_125:
    .double 0.125
.LC6:
    .double 6.0

.section .text
.align 16
.globl heat3d
.type heat3d, @function
heat3d:
    /* Save callee-saved registers */
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $24, %rsp            /* space for vector_limit, half_step_counter, saved_j */

    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    mov     %rdx, %r8            /* src = A */
    mov     %rcx, %r9            /* dst = B */
    mov     %rsi, %rdx           /* rdx = n */
    imul    %rsi, %rdx           /* rdx = n*n = n2 */
    lea     -1(%rsi), %rcx       /* rcx = n-1 */
    mov     %rsi, %r10
    shl     $3, %r10             /* r10 = n*8 = n_bytes */

    /* vector_limit = n - 5 */
    mov     %rsi, %rax
    sub     $5, %rax
    mov     %rax, (%rsp)         /* store vector_limit */

    /* Load constants */
    vbroadcastsd .LC0_125(%rip), %ymm15   /* 0.125 */
    vbroadcastsd .LC6(%rip), %ymm14       /* 6.0 */
    vmovsd       .LC0_125(%rip), %xmm15
    vmovsd       .LC6(%rip), %xmm14

    /* Main time-step loop */
.Lt_loop:
    mov     $2, %rax
    mov     %rax, 8(%rsp)        /* half_step_counter = 2 */

.Lhalf_step_loop:
    /* Kernel: src in %r8, dst in %r9 */
    mov     $1, %r11             /* i = 1 */
.Li_loop:
    cmp     %rcx, %r11
    jge     .Li_loop_end

    mov     $1, %rax             /* j = 1 */
.Lj_loop:
    cmp     %rcx, %rax
    jge     .Lj_loop_end

    /* Save j */
    mov     %rax, 16(%rsp)

    /* Compute base pointers (in elements) */
    mov     %r11, %rbx
    imul    %rdx, %rbx           /* rbx = i * n2 */
    mov     %rax, %r12
    imul    %rsi, %r12           /* r12 = j * n */
    add     %r12, %rbx           /* rbx = base = i*n2 + j*n */

    /* Convert to byte pointers and compute neighbor planes */
    lea     (%r8,%rbx,8), %r12   /* src_base */
    lea     (%r9,%rbx,8), %r13   /* dst_base */
    lea     (%r12,%rdx,8), %r14  /* src_ip1 = src_base + n2*8 */
    lea     -(%r12,%rdx,8), %r15 /* src_im1 = src_base - n2*8 */
    lea     (%r12,%r10), %rbx    /* jp1_base = src_base + n_bytes */
    lea     -(%r12,%r10), %rax   /* jm1_base = src_base - n_bytes */

    /* Vectorized k-loop */
    mov     $1, %rbp             /* k = 1 */
.Lk_vec_loop:
    cmp     (%rsp), %rbp         /* compare with vector_limit */
    jg      .Lk_vec_loop_end

    vmovupd (%r12,%rbp,8), %ymm0         /* center */
    vmovupd -8(%r12,%rbp,8), %ymm1       /* left (k-1) */
    vmovupd 8(%r12,%rbp,8), %ymm2        /* right (k+1) */
    vmovupd (%r14,%rbp,8), %ymm3         /* ip1 */
    vmovupd (%r15,%rbp,8), %ymm4         /* im1 */
    vmovupd (%rbx,%rbp,8), %ymm5         /* jp1 */
    vmovupd (%rax,%rbp,8), %ymm6         /* jm1 */

    vmovapd %ymm0, %ymm7
    vmulpd  %ymm14, %ymm7, %ymm7         /* 6*center */
    vaddpd  %ymm4, %ymm3, %ymm3          /* ip1+im1 */
    vaddpd  %ymm6, %ymm5, %ymm5          /* jp1+jm1 */
    vaddpd  %ymm2, %ymm1, %ymm1          /* left+right */
    vaddpd  %ymm5, %ymm3, %ymm3          /* ip1+im1+jp1+jm1 */
    vaddpd  %ymm1, %ymm3, %ymm3          /* sum of six neighbors */
    vsubpd  %ymm7, %ymm3, %ymm3          /* sum - 6*center */
    vmulpd  %ymm15, %ymm3, %ymm3         /* 0.125 * (...) */
    vaddpd  %ymm0, %ymm3, %ymm3          /* + center */
    vmovupd %ymm3, (%r13,%rbp,8)         /* store to dst */

    add     $4, %rbp
    jmp     .Lk_vec_loop

.Lk_vec_loop_end:
    /* Scalar remainder loop */
.Lk_scalar_loop:
    cmp     %rcx, %rbp
    jge     .Lk_scalar_loop_end

    vmovsd  (%r12,%rbp,8), %xmm0
    vmovsd  -8(%r12,%rbp,8), %xmm1
    vmovsd  8(%r12,%rbp,8), %xmm2
    vmovsd  (%r14,%rbp,8), %xmm3
    vmovsd  (%r15,%rbp,8), %xmm4
    vmovsd  (%rbx,%rbp,8), %xmm5
    vmovsd  (%rax,%rbp,8), %xmm6

    vmovapd %xmm0, %xmm7
    vmulsd  %xmm14, %xmm7, %xmm7
    vaddsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm5, %xmm3, %xmm3
    vaddsd  %xmm1, %xmm3, %xmm3
    vsubsd  %xmm7, %xmm3, %xmm3
    vmulsd  %xmm15, %xmm3, %xmm3
    vaddsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r13,%rbp,8)

    inc     %rbp
    jmp     .Lk_scalar_loop

.Lk_scalar_loop_end:
    /* Restore j and increment */
    mov     16(%rsp), %rax
    inc     %rax
    jmp     .Lj_loop

.Lj_loop_end:
    inc     %r11
    jmp     .Li_loop

.Li_loop_end:
    /* Swap src and dst for next half-step */
    xchg    %r8, %r9
    dec     qword ptr 8(%rsp)
    jnz     .Lhalf_step_loop

    /* Next time step */
    dec     %rdi
    jnz     .Lt_loop

    /* Epilogue */
    add     $24, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.size heat3d, .-heat3d
