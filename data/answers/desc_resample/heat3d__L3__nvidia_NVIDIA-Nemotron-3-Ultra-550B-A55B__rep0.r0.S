.section .rodata
.align 32
c_0_125_vec:
    .double 0.125, 0.125, 0.125, 0.125
c_0_25_vec:
    .double 0.25, 0.25, 0.25, 0.25
c_0_125_scl:
    .double 0.125
c_0_25_scl:
    .double 0.25

.section .text
.globl heat3d
.type heat3d, @function
heat3d:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments:
       rdi = tsteps
       rsi = n
       rdx = A
       rcx = B
    */
    movq    %rdi, %rbx        /* tsteps */
    movq    %rsi, %r12        /* n */
    movq    %rdx, %r13        /* src (A) */
    movq    %rcx, %r14        /* dst (B) */

    /* Compute n2 = n * n */
    movq    %r12, %rax
    imulq   %r12, %rax
    movq    %rax, %r15        /* n2 */

    /* Outer loop over tsteps */
    testq   %rbx, %rbx
    jz      .Lend_tsteps
.Ltsteps_loop:
    /* Two sweeps per tstep: first B from A, then A from B */
    movq    $2, %rbp          /* sweep count */
.Lsweep_loop:
    /* --- Sweep body: compute dst from src --- */
    /* Load vector constants */
    vmovupd c_0_125_vec(%rip), %ymm0   /* 0.125 */
    vmovupd c_0_25_vec(%rip),  %ymm1   /* 0.25 */
    /* Load scalar constants */
    vmovsd  c_0_125_scl(%rip), %xmm7
    vmovsd  c_0_25_scl(%rip),  %xmm8

    /* Compute strides in bytes */
    movq    %r15, %r8
    shlq    $3, %r8                /* i_stride = n2 * 8 */
    movq    %r12, %rdx
    shlq    $3, %rdx                /* j_stride = n * 8 */

    /* max_k_offset_vector = (n-5)*8 (signed) */
    movq    %r12, %rdi
    subq    $5, %rdi
    shlq    $3, %rdi

    /* i loop: i = 1 .. n-2 */
    movq    $1, %r9
    movq    %r12, %rax
    subq    $2, %rax                /* n-2 */
.Li_loop:
    cmpq    %rax, %r9
    jg      .Li_loop_end

    /* Compute base_center for j=1, k=0: src + i*i_stride + j_stride */
    movq    %r9, %rax
    imulq   %r8, %rax               /* i * i_stride */
    movq    %r13, %rsi
    addq    %rax, %rsi
    addq    %rdx, %rsi              /* rsi = base_center (j=1) */

    /* j loop: j = 1 .. n-2 */
    movq    $1, %r10
    movq    %r12, %rcx
    subq    $2, %rcx                /* n-2 */
.Lj_loop:
    cmpq    %rcx, %r10
    jg      .Lj_loop_end

    /* dst_base = dst + (base_center - src) */
    movq    %rsi, %rcx
    subq    %r13, %rcx
    addq    %r14, %rcx

    /* k loop: vectorized part (k = 1 .. n-5, step 4) */
    movq    $8, %r11                /* k_offset = 1*8 bytes */
.Lk_vector_loop:
    cmpq    %rdi, %r11
    jg      .Lk_vector_end

    /* Load 7 vectors */
    vmovupd (%rsi,%r11), %ymm2              /* center */
    vmovupd -8(%rsi,%r11), %ymm3            /* kminus */
    vmovupd 8(%rsi,%r11), %ymm4             /* kplus */

    leaq    (%rsi,%r11), %rax
    subq    %r8, %rax
    vmovupd (%rax), %ymm5                   /* iminus */

    leaq    (%rsi,%r11), %rax
    addq    %r8, %rax
    vmovupd (%rax), %ymm6                   /* iplus */

    leaq    (%rsi,%r11), %rax
    subq    %rdx, %rax
    vmovupd (%rax), %ymm7                   /* jminus */

    leaq    (%rsi,%r11), %rax
    addq    %rdx, %rax
    vmovupd (%rax), %ymm8                   /* jplus */

    /* Sum six neighbors */
    vaddpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm8, %ymm7, %ymm7
    vaddpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm7, %ymm5, %ymm5
    vaddpd  %ymm3, %ymm5, %ymm5

    /* 0.125 * sum */
    vmulpd  %ymm0, %ymm5, %ymm5
    /* 0.25 * center */
    vmulpd  %ymm1, %ymm2, %ymm2
    /* Add */
    vaddpd  %ymm2, %ymm5, %ymm5

    /* Store */
    vmovupd %ymm5, (%rcx,%r11)

    addq    $32, %r11
    jmp     .Lk_vector_loop
.Lk_vector_end:

    /* Scalar remainder loop (k = current .. n-2) */
.Lk_scalar_loop:
    /* max_k_offset_scalar = (n-2)*8 */
    movq    %r12, %rax
    subq    $2, %rax
    shlq    $3, %rax
    cmpq    %rax, %r11
    jg      .Lk_scalar_end

    vmovsd  (%rsi,%r11), %xmm0              /* center */
    vmovsd  -8(%rsi,%r11), %xmm1            /* kminus */
    vmovsd  8(%rsi,%r11), %xmm2             /* kplus */

    leaq    (%rsi,%r11), %rax
    subq    %r8, %rax
    vmovsd  (%rax), %xmm3                   /* iminus */

    leaq    (%rsi,%r11), %rax
    addq    %r8, %rax
    vmovsd  (%rax), %xmm4                   /* iplus */

    leaq    (%rsi,%r11), %rax
    subq    %rdx, %rax
    vmovsd  (%rax), %xmm5                   /* jminus */

    leaq    (%rsi,%r11), %rax
    addq    %rdx, %rax
    vmovsd  (%rax), %xmm6                   /* jplus */

    /* Sum six neighbors */
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm1

    /* 0.125 * sum */
    vmulsd  %xmm7, %xmm1, %xmm1
    /* 0.25 * center */
    vmulsd  %xmm8, %xmm0, %xmm0
    /* Add */
    vaddsd  %xmm0, %xmm1, %xmm0

    /* Store */
    vmovsd  %xmm0, (%rcx,%r11)

    addq    $8, %r11
    jmp     .Lk_scalar_loop
.Lk_scalar_end:

    /* Next j */
    addq    %rdx, %rsi
    incq    %r10
    jmp     .Lj_loop
.Lj_loop_end:

    /* Next i */
    incq    %r9
    jmp     .Li_loop
.Li_loop_end:

    /* --- End of sweep body --- */

    /* Swap src and dst for next sweep */
    xchgq   %r13, %r14
    decq    %rbp
    jnz     .Lsweep_loop

    decq    %rbx
    jnz     .Ltsteps_loop
.Lend_tsteps:

    /* Epilogue */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size heat3d, .-heat3d
