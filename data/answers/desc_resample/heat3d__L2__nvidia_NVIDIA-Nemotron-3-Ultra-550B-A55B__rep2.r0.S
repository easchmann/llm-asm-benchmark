.section .rodata
.align 32
const_0_125: .double 0.125
const_2_0:   .double 2.0

.section .text
.globl heat3d
.type heat3d, @function
heat3d:
    /* Prologue: save callee-saved registers and allocate stack space */
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $80, %rsp            /* 48 bytes for saved regs + 80 = 128 (32-byte aligned) */

    /* Load arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B */
    movq %rdi, %r11           /* r11 = tsteps (step counter) */
    movq %rsi, %r10           /* r10 = n */
    movq %rdx, %r8            /* r8 = src_base (A) */
    movq %rcx, %r9            /* r9 = dst_base (B) */

    /* Compute constants: n_squared, n_minus_2, n8 (n*8) */
    movq %r10, %rax
    imulq %r10, %rax
    movq %rax, %r12           /* r12 = n_squared */
    leaq -2(%r10), %r13       /* r13 = n_minus_2 */
    leaq (,%r10,8), %r14      /* r14 = n8 = n*8 */

    /* Load constants into YMM registers (broadcast to all lanes) */
    vbroadcastsd const_0_125(%rip), %ymm14
    vbroadcastsd const_2_0(%rip), %ymm15

/* Outer loop over time steps */
step_loop:
    /* Initialize plane pointers for current src/dst */
    movq %r8, %rbp            /* src_plane_im1 = src_base */
    movq %r8, %rbx
    addq %r12, %rbx           /* src_plane_i = src_base + n_squared */
    movq %r9, %r15
    addq %r12, %r15           /* dst_plane_i = dst_base + n_squared */

    movq $1, %rsi             /* i = 1 */
i_loop:
    cmpq %r13, %rsi
    jg i_loop_end

    movq $1, %rdi             /* j = 1 */
j_loop:
    cmpq %r13, %rdi
    jg j_loop_end

    /* Compute row pointers for this (i,j) and store on stack */
    /* Stack layout (relative to %rsp):
       0:   src_row_im1_j
       8:   src_row_ip1_j
       16:  src_row_i_j
       24:  src_row_i_jm1
       32:  src_row_i_jp1
       40:  dst_row_i_j
    */
    movq %rdi, %rcx
    imulq %r14, %rcx          /* rcx = j * n8 */

    /* src_row_im1_j = rbp + j*n8 */
    leaq (%rbp,%rcx), %rax
    movq %rax, (%rsp)

    /* src_row_ip1_j = (rbx + r12) + j*n8 */
    leaq (%rbx,%r12), %rax
    leaq (%rax,%rcx), %rax
    movq %rax, 8(%rsp)

    /* src_row_i_j = rbx + j*n8 */
    leaq (%rbx,%rcx), %rax
    movq %rax, 16(%rsp)

    /* src_row_i_jm1 = rbx + (j-1)*n8 */
    leaq (%rbx,%rcx), %rax
    subq %r14, %rax
    movq %rax, 24(%rsp)

    /* src_row_i_jp1 = rbx + (j+1)*n8 */
    leaq (%rbx,%rcx), %rax
    addq %r14, %rax
    movq %rax, 32(%rsp)

    /* dst_row_i_j = r15 + j*n8 */
    leaq (%r15,%rcx), %rax
    movq %rax, 40(%rsp)

    /* Prepare vector loop limit: n-5 (signed) */
    movq %r10, %rcx
    subq $5, %rcx             /* rcx = n-5 */

    /* Vectorized k loop: k = 1, 5, 9, ... while k <= n-5 */
    movq $1, %rax             /* k = 1 */
vector_loop:
    cmpq %rcx, %rax
    jg vector_loop_end

    /* Load v_i_j_k */
    movq 16(%rsp), %rdx
    vmovupd (%rdx,%rax,8), %ymm0

    /* Load v_im1_j_k */
    movq (%rsp), %rdx
    vmovupd (%rdx,%rax,8), %ymm1

    /* Load v_ip1_j_k */
    movq 8(%rsp), %rdx
    vmovupd (%rdx,%rax,8), %ymm2

    /* Load v_i_jm1_k */
    movq 24(%rsp), %rdx
    vmovupd (%rdx,%rax,8), %ymm3

    /* Load v_i_jp1_k */
    movq 32(%rsp), %rdx
    vmovupd (%rdx,%rax,8), %ymm4

    /* Load v_i_j_km1 (k-1) */
    movq 16(%rsp), %rdx
    vmovupd -8(%rdx,%rax,8), %ymm5

    /* Load v_i_j_kp1 (k+1) */
    vmovupd 8(%rdx,%rax,8), %ymm6

    /* D_i = v_ip1_j_k - 2*v_i_j_k + v_im1_j_k */
    vmovapd %ymm0, %ymm7
    vmulpd %ymm15, %ymm7, %ymm7
    vsubpd %ymm7, %ymm2, %ymm7
    vaddpd %ymm1, %ymm7, %ymm7

    /* D_j = v_i_jp1_k - 2*v_i_j_k + v_i_jm1_k */
    vmovapd %ymm0, %ymm1
    vmulpd %ymm15, %ymm1, %ymm1
    vsubpd %ymm1, %ymm4, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1

    /* D_k = v_i_j_kp1 - 2*v_i_j_k + v_i_j_km1 */
    vmovapd %ymm0, %ymm3
    vmulpd %ymm15, %ymm3, %ymm3
    vsubpd %ymm3, %ymm6, %ymm3
    vaddpd %ymm5, %ymm3, %ymm3

    /* sum = D_i + D_j + D_k */
    vaddpd %ymm1, %ymm7, %ymm7
    vaddpd %ymm3, %ymm7, %ymm7

    /* update = v_i_j_k + 0.125 * sum */
    vmulpd %ymm14, %ymm7, %ymm7
    vaddpd %ymm0, %ymm7, %ymm7

    /* Store to dst */
    movq 40(%rsp), %rdx
    vmovupd %ymm7, (%rdx,%rax,8)

    addq $4, %rax
    jmp vector_loop

vector_loop_end:
    /* Scalar remainder loop for k from current rax to n-2 */
scalar_loop:
    cmpq %r13, %rax
    jg scalar_loop_end

    /* Load scalar values using xmm registers */
    movq 16(%rsp), %rdx
    vmovsd (%rdx,%rax,8), %xmm0       /* v_i_j_k */

    movq (%rsp), %rdx
    vmovsd (%rdx,%rax,8), %xmm1       /* v_im1_j_k */

    movq 8(%rsp), %rdx
    vmovsd (%rdx,%rax,8), %xmm2       /* v_ip1_j_k */

    movq 24(%rsp), %rdx
    vmovsd (%rdx,%rax,8), %xmm3       /* v_i_jm1_k */

    movq 32(%rsp), %rdx
    vmovsd (%rdx,%rax,8), %xmm4       /* v_i_jp1_k */

    movq 16(%rsp), %rdx
    vmovsd -8(%rdx,%rax,8), %xmm5     /* v_i_j_km1 */
    vmovsd 8(%rdx,%rax,8), %xmm6      /* v_i_j_kp1 */

    /* D_i = xmm2 - 2*xmm0 + xmm1 */
    vmulsd %xmm15, %xmm0, %xmm7
    vsubsd %xmm7, %xmm2, %xmm7
    vaddsd %xmm1, %xmm7, %xmm7

    /* D_j = xmm4 - 2*xmm0 + xmm3 */
    vmulsd %xmm15, %xmm0, %xmm1
    vsubsd %xmm1, %xmm4, %xmm1
    vaddsd %xmm3, %xmm1, %xmm1

    /* D_k = xmm6 - 2*xmm0 + xmm5 */
    vmulsd %xmm15, %xmm0, %xmm3
    vsubsd %xmm3, %xmm6, %xmm3
    vaddsd %xmm5, %xmm3, %xmm3

    /* sum = D_i + D_j + D_k */
    vaddsd %xmm1, %xmm7, %xmm7
    vaddsd %xmm3, %xmm7, %xmm7

    /* update = xmm0 + 0.125 * sum */
    vmulsd %xmm14, %xmm7, %xmm7
    vaddsd %xmm0, %xmm7, %xmm7

    /* Store scalar result */
    movq 40(%rsp), %rdx
    vmovsd %xmm7, (%rdx,%rax,8)

    incq %rax
    jmp scalar_loop

scalar_loop_end:
    incq %rdi
    jmp j_loop

j_loop_end:
    /* Advance plane pointers for next i */
    movq %rbx, %rbp            /* src_plane_im1 = src_plane_i */
    addq %r12, %rbx            /* src_plane_i = src_plane_ip1 */
    addq %r12, %r15            /* dst_plane_i += n_squared */

    incq %rsi
    jmp i_loop

i_loop_end:
    /* Swap src and dst bases for next step */
    movq %r8, %rax
    movq %r9, %r8
    movq %rax, %r9

    decq %r11
    jnz step_loop

    /* Epilogue */
    addq $80, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size heat3d, .-heat3d
