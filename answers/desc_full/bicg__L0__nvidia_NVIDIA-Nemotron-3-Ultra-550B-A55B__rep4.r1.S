.section .text
.globl bicg
.type bicg, @function
bicg:
    .cfi_startproc
    /* Load 7th argument (r) from stack */
    movq    8(%rsp), %r10

    /* Save callee-saved registers */
    pushq   %r12
    .cfi_def_cfa_offset 16
    .cfi_offset %r12, -16
    pushq   %r13
    .cfi_def_cfa_offset 24
    .cfi_offset %r13, -24

    /* Zero s array (m elements) */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
    movq    %rdi, %r11       /* r11 = m (limit for scalar loop) */
    shrq    $2, %r11         /* r11 = m/4 (vector iteration count) */
    testq   %r11, %r11
    jz      .Lzero_scalar
.Lzero_vector:
    vmovupd %ymm0, (%rcx, %rax, 8)
    addq    $4, %rax
    decq    %r11
    jnz     .Lzero_vector
.Lzero_scalar:
    cmpq    %rdi, %rax
    jge     .Lzero_done
    movq    $0, (%rcx, %rax, 8)
    incq    %rax
    jmp     .Lzero_scalar
.Lzero_done:

    /* Outer loop over i = 0..n-1 */
    xorq    %r11, %r11          /* i = 0 */
.Louter:
    /* Broadcast r[i] to ymm0 */
    movsd   (%r10, %r11, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    /* Zero q accumulator (vector) */
    vxorpd  %ymm1, %ymm1, %ymm1

    /* Compute row_base = A + i*m*8 */
    movq    %r11, %r12
    imulq   %rdi, %r12
    leaq    (%rdx, %r12, 8), %r12

    /* Inner loop over j = 0..m-1, vectorized by 4 */
    xorq    %r13, %r13          /* j = 0 */
    movq    %rdi, %rax
    shrq    $2, %rax            /* rax = m/4 (number of full vectors) */
    testq   %rax, %rax
    jz      .Linner_scalar
.Linner_vec:
    vmovupd (%r12, %r13, 8), %ymm2   /* load A[i][j:j+3] */
    vmovupd (%r9, %r13, 8), %ymm3    /* load p[j:j+3] */

    vmulpd  %ymm2, %ymm3, %ymm4      /* A * p */
    vaddpd  %ymm4, %ymm1, %ymm1      /* q_acc += */

    vmulpd  %ymm0, %ymm2, %ymm4      /* r_i * A */
    vmovupd (%rcx, %r13, 8), %ymm5   /* load s[j:j+3] */
    vaddpd  %ymm4, %ymm5, %ymm5      /* s += */
    vmovupd %ymm5, (%rcx, %r13, 8)   /* store s */

    addq    $4, %r13
    decq    %rax
    jnz     .Linner_vec

    /* Scalar remainder loop */
.Linner_scalar:
    vxorpd  %xmm4, %xmm4, %xmm4      /* zero scalar q_acc */
    cmpq    %rdi, %r13
    jge     .Linner_done
.Linner_scalar_loop:
    movsd   (%r12, %r13, 8), %xmm2   /* A element */
    movsd   (%r9, %r13, 8), %xmm3    /* p element */
    movapd  %xmm2, %xmm5             /* preserve A */
    mulsd   %xmm3, %xmm2             /* A * p */
    addsd   %xmm2, %xmm4             /* scalar q_acc += */
    mulsd   %xmm0, %xmm5             /* r_i * A */
    movsd   (%rcx, %r13, 8), %xmm2
    addsd   %xmm5, %xmm2
    movsd   %xmm2, (%rcx, %r13, 8)
    incq    %r13
    cmpq    %rdi, %r13
    jl      .Linner_scalar_loop

.Linner_done:
    /* Horizontal sum of ymm1 (q_acc vector) */
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm1, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    addsd   %xmm4, %xmm2             /* add scalar remainder */
    vmovsd  %xmm2, (%r8, %r11, 8)    /* store q[i] */

    incq    %r11
    cmpq    %rsi, %r11
    jl      .Louter

    /* Epilogue */
    popq    %r13
    .cfi_def_cfa_offset 16
    popq    %r12
    .cfi_def_cfa_offset 8
    ret
    .cfi_endproc
.size bicg, .-bicg
