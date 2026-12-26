.section .rodata
.align 8
c_0_125: .double 0.125
c_2:     .double 2.0

.section .text
.align 16
.globl heat3d
.type heat3d, @function

heat3d:
    /* Prologue: save callee-saved registers and set up frame */
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $96, %rsp                 /* space for 6 base addresses */

    /* Save arguments in callee-saved registers */
    mov     %rsi, %r12                /* n */
    mov     %rdi, %r13                /* tsteps */
    mov     %rdx, %r14                /* A -> initial src */
    mov     %rcx, %r15                /* B -> initial dst */

    /* Compute strides in bytes */
    /* stride_i = n * n * 8 */
    mov     %r12, %rax
    imul    %r12, %rax
    shl     $3, %rax
    mov     %rax, %r10                /* R10 = stride_i */

    /* stride_j = n * 8 */
    mov     %r12, %rax
    shl     $3, %rax
    mov     %rax, %r11                /* R11 = stride_j */

    /* Load constants into vector registers */
    vbroadcastsd c_0_125(%rip), %ymm14    /* 0.125 */
    vbroadcastsd c_2(%rip), %ymm15        /* 2.0 */
    movsd    c_0_125(%rip), %xmm14        /* scalar 0.125 */
    movsd    c_2(%rip), %xmm15            /* scalar 2.0 */

    /* n_minus_1 = n - 1 (loop bound for i and j) */
    mov     %r12, %r9
    dec     %r9

    /* Early exit if tsteps == 0 (though spec says tsteps >= 1) */
    test    %r13, %r13
    jz      .L_end

.L_tstep_loop:
    /* Outer loop over i = 1 .. n-2 */
    mov     $1, %rbx                    /* i = 1 */

.L_i_loop:
    /* Compute base addresses for current i row */
    /* base_i_src = src + i * stride_i */
    mov     %rbx, %rax
    imul    %r10, %rax
    add     %r14, %rax
    mov     %rax, %rdx                  /* RDX = base_i_src */

    /* base_ip1_src = src + (i+1) * stride_i */
    lea     1(%rbx), %rax
    imul    %r10, %rax
    add     %r14, %rax
    mov     %rax, %rcx                  /* RCX = base_ip1_src */

    /* base_im1_src = src + (i-1) * stride_i */
    lea     -1(%rbx), %rax
    imul    %r10, %rax
    add     %r14, %rax
    mov     %rax, %rsi                  /* RSI = base_im1_src */

    /* base_i_dst = dst + i * stride_i */
    mov     %rbx, %rax
    imul    %r10, %rax
    add     %r15, %rax
    mov     %rax, %rdi                  /* RDI = base_i_dst */

    /* Loop over j = 1 .. n-2 */
    mov     $1, %rbp                    /* j = 1 */

.L_j_loop:
    /* j_stride = j * stride_j */
    mov     %rbp, %rax
    imul    %r11, %rax                  /* %rax = j_stride */

    /* Compute 6 base addresses for this (i,j) and store to stack */
    /* center = base_i_src + j_stride */
    lea     (%rdx, %rax), %r8
    mov     %r8, -88(%rbp)

    /* ip1 = base_ip1_src + j_stride */
    lea     (%rcx, %rax), %r8
    mov     %r8, -72(%rbp)

    /* im1 = base_im1_src + j_stride */
    lea     (%rsi, %rax), %r8
    mov     %r8, -56(%rbp)

    /* jp1 = center + stride_j */
    mov     -88(%rbp), %r8
    add     %r11, %r8
    mov     %r8, -40(%rbp)

    /* jm1 = center - stride_j */
    mov     -88(%rbp), %r8
    sub     %r11, %r8
    mov     %r8, -24(%rbp)

    /* dst = base_i_dst + j_stride */
    lea     (%rdi, %rax), %r8
    mov     %r8, -8(%rbp)

    /* --- Vectorized k-loop (AVX2, 4 doubles per iteration) --- */
    /* k runs from 1 to n-2 inclusive */
    /* vec_count = (n-2) / 4, rem_count = (n-2) % 4 */
    mov     %r12, %rax
    sub     $2, %rax                    /* n-2 */
    mov     %rax, %r8                   /* R8 = n-2 (element count) */
    shr     $2, %rax                    /* /4 */
    mov     %rax, %rcx                  /* RCX = vec_count (use RCX as counter) */
    and     $3, %r8                     /* R8 = rem_count */

    test    %rcx, %rcx
    jz      .L_scalar_start

    /* Save R10 (stride_i) and R11 (stride_j) */
    push    %r10
    push    %r11

    /* RCX = vec_count, use RAX as k index (element index) */
    mov     $1, %rax                    /* k = 1 */

    /* Load center base address into R11 (overwrites stride_j, saved on stack) */
    mov     -88(%rbp), %r11

.L_kvec_loop:
    /* Load center, ip1, im1, jp1, jm1, kp1, km1 */
    vmovupd (%r11, %rax, 8), %ymm0      /* center */
    vmovupd -72(%rbp, %rax, 8), %ymm1   /* ip1 */
    vmovupd -56(%rbp, %rax, 8), %ymm2   /* im1 */
    vmovupd -40(%rbp, %rax, 8), %ymm3   /* jp1 */
    vmovupd -24(%rbp, %rax, 8), %ymm4   /* jm1 */
    vmovupd 8(%r11, %rax, 8), %ymm5     /* kp1 */
    vmovupd -8(%r11, %rax, 8), %ymm6    /* km1 */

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
    vmovupd %ymm1, -8(%rbp, %rax, 8)

    /* Next vector */
    add     $4, %rax
    dec     %rcx
    jnz     .L_kvec_loop

    /* Restore R11 (stride_j), R10 (stride_i) */
    pop     %r11
    pop     %r10

.L_scalar_start:
    /* Scalar remainder loop for remaining 1-3 elements */
    test    %r8, %r8
    jz      .L_j_next

    /* If vector loop ran, RAX is at next k. If not, start at k=1. */
    /* We can use RAX as k index for scalar loop as well. */
    /* But if vector loop didn't run, RAX is still 1 (set before push). Good. */
    /* Load center base address into R9 (caller-saved, free) */
    mov     -88(%rbp), %r9

.L_kscalar_loop:
    /* Load center, ip1, im1, jp1, jm1, kp1, km1 (scalar) */
    movsd   (%r9, %rax, 8), %xmm0       /* center */
    movsd   -72(%rbp, %rax, 8), %xmm1   /* ip1 */
    movsd   -56(%rbp, %rax, 8), %xmm2   /* im1 */
    movsd   -40(%rbp, %rax, 8), %xmm3   /* jp1 */
    movsd   -24(%rbp, %rax, 8), %xmm4   /* jm1 */
    movsd   8(%r9, %rax, 8), %xmm5      /* kp1 */
    movsd   -8(%r9, %rax, 8), %xmm6     /* km1 */

    /* tmp = 2.0 * center */
    movapd  %xmm0, %xmm7
    mulsd   %xmm15, %xmm7               /* xmm7 = 2*center */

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
    movsd   %xmm1, -8(%rbp, %rax, 8)

    inc     %rax
    dec     %r8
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
    add     $96, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.size heat3d, .-heat3d
