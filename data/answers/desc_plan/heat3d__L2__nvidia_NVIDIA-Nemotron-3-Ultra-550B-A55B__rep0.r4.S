.section .rodata
.align 8
c_0_125: .double 0.125
c_2:     .double 2.0

.section .text
.align 16
.globl heat3d
.type heat3d, @function

heat3d:
    /* Prologue: save callee-saved registers, set up stack frame */
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $128, %rsp                /* Stack space for local variables */

    /* Save arguments in callee-saved registers */
    mov     %rdi, %r13                /* tsteps */
    mov     %rsi, %r12                /* n */
    mov     %rdx, %r14                /* A (initial src) */
    mov     %rcx, %r15                /* B (initial dst) */

    /* Compute strides in bytes */
    /* stride_i = n * n * 8 */
    mov     %r12, %rax
    imul    %r12, %rax
    shl     $3, %rax
    mov     %rax, -8(%rbp)            /* stride_i */

    /* stride_j = n * 8 */
    mov     %r12, %rax
    shl     $3, %rax
    mov     %rax, -16(%rbp)           /* stride_j */

    /* Load constants into vector registers */
    vbroadcastsd c_0_125(%rip), %ymm14    /* 0.125 */
    vbroadcastsd c_2(%rip), %ymm15        /* 2.0 */
    movsd    c_0_125(%rip), %xmm14        /* scalar 0.125 */
    movsd    c_2(%rip), %xmm15            /* scalar 2.0 */

    /* n_minus_1 = n - 1 (loop bound for i and j: 1 <= i,j <= n-2) */
    mov     %r12, %r9
    dec     %r9                         /* n-1 */

    /* Early exit if tsteps == 0 */
    test    %r13, %r13
    jz      .L_end

.L_tstep_loop:
    /* Outer loop over i = 1 .. n-2 */
    mov     $1, %rbx                    /* i = 1 */

.L_i_loop:
    /* Compute base addresses for current i row */
    /* base_i_src = src + i * stride_i */
    mov     %rbx, %rax
    imul    -8(%rbp), %rax              /* i * stride_i */
    add     %r14, %rax
    mov     %rax, -24(%rbp)             /* base_i_src */

    /* base_ip1_src = src + (i+1) * stride_i */
    lea     1(%rbx), %rax
    imul    -8(%rbp), %rax
    add     %r14, %rax
    mov     %rax, -32(%rbp)             /* base_ip1_src */

    /* base_im1_src = src + (i-1) * stride_i */
    lea     -1(%rbx), %rax
    imul    -8(%rbp), %rax
    add     %r14, %rax
    mov     %rax, -40(%rbp)             /* base_im1_src */

    /* base_i_dst = dst + i * stride_i */
    mov     %rbx, %rax
    imul    -8(%rbp), %rax
    add     %r15, %rax
    mov     %rax, -48(%rbp)             /* base_i_dst */

    /* Loop over j = 1 .. n-2 */
    mov     $1, %rbp                    /* j = 1 (reuse rbp as loop counter) */

.L_j_loop:
    /* j_stride = j * stride_j */
    mov     %rbp, %rax
    imul    -16(%rbp), %rax             /* j * stride_j */

    /* Compute 6 base addresses for this (i,j) */
    /* center = base_i_src + j_stride */
    mov     -24(%rbp), %rcx
    add     %rax, %rcx
    mov     %rcx, -56(%rbp)             /* center */

    /* ip1 = base_ip1_src + j_stride */
    mov     -32(%rbp), %rcx
    add     %rax, %rcx
    mov     %rcx, -64(%rbp)             /* ip1 */

    /* im1 = base_im1_src + j_stride */
    mov     -40(%rbp), %rcx
    add     %rax, %rcx
    mov     %rcx, -72(%rbp)             /* im1 */

    /* jp1 = center + stride_j */
    mov     -56(%rbp), %rcx
    add     -16(%rbp), %rcx
    mov     %rcx, -80(%rbp)             /* jp1 */

    /* jm1 = center - stride_j */
    mov     -56(%rbp), %rcx
    sub     -16(%rbp), %rcx
    mov     %rcx, -88(%rbp)             /* jm1 */

    /* dst = base_i_dst + j_stride */
    mov     -48(%rbp), %rcx
    add     %rax, %rcx
    mov     %rcx, -96(%rbp)             /* dst */

    /* Vectorised k-loop preparation */
    /* k runs from 1 to n-2 inclusive */
    mov     %r12, %rax
    sub     $2, %rax                    /* n-2 */
    mov     %rax, %rcx                  /* total k elements */
    shr     $2, %rax                    /* /4 */
    mov     %rax, %r8                   /* vec_count */
    and     $3, %rcx                    /* rem_count */

    /* Save stride registers we'll need later */
    mov     -8(%rbp), %rax              /* stride_i */
    mov     -16(%rbp), %rdx             /* stride_j */

    test    %r8, %r8
    jz      .L_scalar_prepare

    /* Vectorised loop: process 4 doubles per iteration */
    /* Use registers: 
       r10 = center base, r11 = ip1 base, rsi = im1 base
       rdi = jp1 base, r8 = jm1 base, r9 = dst base
       rax = k index (elements) */
    mov     -56(%rbp), %r10             /* center */
    mov     -64(%rbp), %r11             /* ip1 */
    mov     -72(%rbp), %rsi             /* im1 */
    mov     -80(%rbp), %rdi             /* jp1 */
    mov     -88(%rbp), %r8              /* jm1 */
    mov     -96(%rbp), %r9              /* dst */

    mov     $1, %rax                    /* k = 1 */

.L_kvec_loop:
    /* Load 4 doubles each */
    vmovupd (%r10, %rax, 8), %ymm0      /* center */
    vmovupd (%r11, %rax, 8), %ymm1      /* ip1 */
    vmovupd (%rsi, %rax, 8), %ymm2      /* im1 */
    vmovupd (%rdi, %rax, 8), %ymm3      /* jp1 */
    vmovupd (%r8, %rax, 8), %ymm4       /* jm1 */
    vmovupd 8(%r10, %rax, 8), %ymm5     /* kp1 */
    vmovupd -8(%r10, %rax, 8), %ymm6    /* km1 */

    /* tmp = 2.0 * center */
    vmulpd  %ymm15, %ymm0, %ymm7

    /* Di = ip1 + im1 - tmp */
    vaddpd  %ymm2, %ymm1, %ymm1
    vsubpd  %ymm7, %ymm1, %ymm1

    /* Dj = jp1 + jm1 - tmp */
    vaddpd  %ymm4, %ymm3, %ymm3
    vsubpd  %ymm7, %ymm3, %ymm3

    /* Dk = kp1 + km1 - tmp */
    vaddpd  %ymm6, %ymm5, %ymm5
    vsubpd  %ymm7, %ymm5, %ymm5

    /* sum = Di + Dj + Dk */
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1

    /* update = center + 0.125 * sum */
    vmulpd  %ymm14, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1

    /* Store to dst */
    vmovupd %ymm1, (%r9, %rax, 8)

    /* Next vector */
    add     $4, %rax
    dec     %r8
    jnz     .L_kvec_loop

.L_scalar_prepare:
    test    %rcx, %rcx
    jz      .L_j_next

    /* Scalar remainder loop */
    mov     -56(%rbp), %r10             /* center */
    mov     -64(%rbp), %r11             /* ip1 */
    mov     -72(%rbp), %rsi             /* im1 */
    mov     -80(%rbp), %rdi             /* jp1 */
    mov     -88(%rbp), %r8              /* jm1 */
    mov     -96(%rbp), %r9              /* dst */

.L_kscalar_loop:
    /* Load scalars */
    movsd   (%r10, %rax, 8), %xmm0      /* center */
    movsd   (%r11, %rax, 8), %xmm1      /* ip1 */
    movsd   (%rsi, %rax, 8), %xmm2      /* im1 */
    movsd   (%rdi, %rax, 8), %xmm3      /* jp1 */
    movsd   (%r8, %rax, 8), %xmm4       /* jm1 */
    movsd   8(%r10, %rax, 8), %xmm5     /* kp1 */
    movsd   -8(%r10, %rax, 8), %xmm6    /* km1 */

    /* tmp = 2.0 * center */
    movapd  %xmm0, %xmm7
    mulsd   %xmm15, %xmm7

    /* Di = ip1 + im1 - 2*center */
    addsd   %xmm2, %xmm1
    subsd   %xmm7, %xmm1

    /* Dj = jp1 + jm1 - 2*center */
    addsd   %xmm4, %xmm3
    subsd   %xmm7, %xmm3

    /* Dk = kp1 + km1 - 2*center */
    addsd   %xmm6, %xmm5
    subsd   %xmm7, %xmm5

    /* sum = Di + Dj + Dk */
    addsd   %xmm3, %xmm1
    addsd   %xmm5, %xmm1

    /* update = center + 0.125 * sum */
    mulsd   %xmm14, %xmm1
    addsd   %xmm0, %xmm1

    /* Store to dst */
    movsd   %xmm1, (%r9, %rax, 8)

    inc     %rax
    dec     %rcx
    jnz     .L_kscalar_loop

.L_j_next:
    inc     %rbp
    cmp     %r9, %rbp
    jne     .L_j_loop

    /* End of i loop: increment i */
    inc     %rbx
    cmp     %r9, %rbx
    jne     .L_i_loop

    /* End of tstep: swap src and dst */
    mov     %r14, %rax
    mov     %r15, %r14
    mov     %rax, %r15

    dec     %r13
    jnz     .L_tstep_loop

.L_end:
    /* Epilogue */
    add     $128, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.size heat3d, .-heat3d
