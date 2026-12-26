.section .rodata
.align 32
const_0_125: .double 0.125, 0.125, 0.125, 0.125
const_0_25:  .double 0.25,  0.25,  0.25,  0.25

.section .text
.global heat3d
.type heat3d, @function
heat3d:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Move arguments to callee-saved registers */
    movq    %rsi, %r12        /* n */
    movq    %rdi, %r13        /* tsteps */
    movq    %rdx, %r14        /* A */
    movq    %rcx, %r15        /* B */

    /* Compute n^2, plane_stride, row_stride */
    movq    %r12, %rbx
    imulq   %r12, %rbx        /* rbx = n*n */
    leaq    (%rbx,%rbx,7), %rbp   /* plane_stride = n*n*8 */
    leaq    (%r12,%r12,7), %r11   /* row_stride = n*8 */

    /* n_minus_2 = n-2, n_minus_5 = n-5 */
    movq    %r12, %r10
    subq    $2, %r10          /* r10 = n-2 */
    movq    %r12, %r12        /* reuse r12 for n-5 */
    subq    $5, %r12          /* r12 = n-5 */

    /* Load constants into vector registers */
    vbroadcastsd  const_0_125, %ymm7
    vbroadcastsd  const_0_25,  %ymm8

    /* sweep_counter = 2 * tsteps */
    shlq    $1, %r13

    /* Main sweep loop: each iteration does one sweep (src->dst) */
sweep_loop:
    /* r14 = src_base, r15 = dst_base */
    /* Outer loop over i (1 .. n-2) */
    movq    $1, %r9           /* i = 1 */
i_loop:
    cmpq    %r10, %r9
    jg      i_loop_end

    /* Compute plane pointers for this i */
    movq    %r9, %rax
    imulq   %rbp, %rax        /* rax = i * plane_stride */
    movq    %r14, %rbx
    addq    %rax, %rbx        /* rbx = src_plane */
    movq    %rbx, %rdx
    subq    %rbp, %rdx        /* rdx = front_plane */
    movq    %rbx, %rsi
    addq    %rbp, %rsi        /* rsi = back_plane */
    movq    %r15, %rdi
    addq    %rax, %rdi        /* rdi = dst_plane */

    /* Middle loop over j (1 .. n-2) */
    movq    $1, %r8           /* j = 1 */
j_loop:
    cmpq    %r10, %r8
    jg      j_loop_end

    /* Compute j * row_stride */
    movq    %r8, %rax
    imulq   %r11, %rax        /* rax = j * row_stride */

    /* Save i (r9) and n_minus_2 (r10) on stack */
    pushq   %r9
    pushq   %r10

    /* Compute up_row_base = src_plane + j*row_stride - row_stride */
    leaq    (%rbx,%rax), %r10
    subq    %r11, %r10        /* r10 = up_row_base */

    /* Vectorized k loop (step 4) */
    movq    $1, %rcx          /* k = 1 */
k_vec_loop:
    cmpq    %r12, %rcx        /* r12 = n-5 */
    jg      k_vec_end

    /* Load center, left, right using r9 as scratch for src_row_center */
    leaq    (%rbx,%rax), %r9
    vmovupd (%r9,%rcx,8), %ymm0          /* center */
    vmovupd -8(%r9,%rcx,8), %ymm1        /* left */
    vmovupd 8(%r9,%rcx,8), %ymm2         /* right */

    /* Load up */
    vmovupd (%r10,%rcx,8), %ymm5         /* up */

    /* Load down: down_row_base = up_row_base + 2*row_stride */
    movq    %r10, %r9
    addq    %r11, %r9
    addq    %r11, %r9
    vmovupd (%r9,%rcx,8), %ymm6          /* down */

    /* Load front */
    leaq    (%rdx,%rax), %r9
    vmovupd (%r9,%rcx,8), %ymm3          /* front */

    /* Load back */
    leaq    (%rsi,%rax), %r9
    vmovupd (%r9,%rcx,8), %ymm4          /* back */

    /* Compute: result = 0.25*center + 0.125*(left+right+up+down+front+back) */
    vaddpd  %ymm2, %ymm1, %ymm1          /* left+right */
    vaddpd  %ymm4, %ymm3, %ymm3          /* front+back */
    vaddpd  %ymm6, %ymm5, %ymm5          /* up+down */
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1          /* sum of six neighbors */
    vmulpd  %ymm7, %ymm1, %ymm1          /* *0.125 */
    vmulpd  %ymm8, %ymm0, %ymm0          /* center*0.25 */
    vaddpd  %ymm1, %ymm0, %ymm0

    /* Store to dst */
    leaq    (%rdi,%rax), %r9
    vmovupd %ymm0, (%r9,%rcx,8)

    addq    $4, %rcx
    jmp     k_vec_loop

k_vec_end:
    /* Restore i (r9) for scalar bound */
    popq    %r9
    /* r9 now holds i, but we need n_minus_2 for scalar bound */
    leaq    3(%r12), %r9        /* r9 = n-2 */

    /* Save sweep_counter (r13) for scratch use in scalar loop */
    pushq   %r13

    /* Scalar remainder loop */
scalar_loop:
    cmpq    %r9, %rcx
    jg      scalar_end

    /* Load center, left, right */
    leaq    (%rbx,%rax), %r13
    vmovsd  (%r13,%rcx,8), %xmm0
    vmovsd  -8(%r13,%rcx,8), %xmm1
    vmovsd  8(%r13,%rcx,8), %xmm2

    /* Load up */
    vmovsd  (%r10,%rcx,8), %xmm5

    /* Load down */
    leaq    (%r10,%r11,2), %r13
    vmovsd  (%r13,%rcx,8), %xmm6

    /* Load front */
    leaq    (%rdx,%rax), %r13
    vmovsd  (%r13,%rcx,8), %xmm3

    /* Load back */
    leaq    (%rsi,%rax), %r13
    vmovsd  (%r13,%rcx,8), %xmm4

    /* Compute */
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm1
    vmulsd  %xmm7, %xmm1, %xmm1
    vmulsd  %xmm8, %xmm0, %xmm0
    vaddsd  %xmm1, %xmm0, %xmm0

    /* Store */
    leaq    (%rdi,%rax), %r13
    vmovsd  %xmm0, (%r13,%rcx,8)

    incq    %rcx
    jmp     scalar_loop

scalar_end:
    /* Restore sweep_counter and n_minus_2 */
    popq    %r13
    popq    %r10

    /* Next j */
    incq    %r8
    jmp     j_loop

j_loop_end:
    /* Next i */
    incq    %r9
    jmp     i_loop

i_loop_end:
    /* Swap src and dst for next sweep */
    xchgq   %r14, %r15

    /* Decrement sweep counter and loop */
    decq    %r13
    jnz     sweep_loop

    /* Restore callee-saved registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
