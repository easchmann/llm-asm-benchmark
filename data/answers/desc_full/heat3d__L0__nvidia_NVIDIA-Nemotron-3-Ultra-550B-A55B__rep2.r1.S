.section .rodata
.align 32
const_0_125:
    .double 0.125
const_0_25:
    .double 0.25

.section .text
.globl heat3d
.type heat3d, @function

/* Macro to perform one full sweep: src (r12) -> dst (r13) */
.macro DO_SWEEP
    /* r12 = src_base, r13 = dst_base, rbx = n, r15 = plane_stride */
    /* Outer loop over i = 1 .. n-2 */
    movq    $1, %r8
1:  /* .Li_loop_\@ */
    /* Inner loop over j = 1 .. n-2 */
    movq    $1, %r9
2:  /* .Lj_loop_\@ */

    /* Compute row_stride = n * 8 */
    movq    %rbx, %r11
    salq    $3, %r11

    /* Compute i * plane_stride in r14 */
    movq    %r8, %r14
    imulq   %r15, %r14

    /* Compute j * row_stride in rax */
    movq    %r9, %rax
    imulq   %r11, %rax

    /* center_row = src_base + i*plane_stride + j*row_stride */
    leaq    (%r12, %r14), %rsi
    addq    %rax, %rsi

    /* jm1_row = center_row - row_stride */
    movq    %rsi, %rdi
    subq    %r11, %rdi

    /* jp1_row = center_row + row_stride */
    leaq    (%rsi, %r11), %rdx

    /* im1_row = src_base + (i-1)*plane_stride + j*row_stride */
    movq    %r14, %rcx
    subq    %r15, %rcx
    addq    %r12, %rcx
    addq    %rax, %rcx

    /* ip1_row = src_base + (i+1)*plane_stride + j*row_stride */
    movq    %r14, %r10
    addq    %r15, %r10
    addq    %r12, %r10
    addq    %rax, %r10

    /* dst_row = dst_base + i*plane_stride + j*row_stride */
    leaq    (%r13, %r14), %r14
    addq    %rax, %r14

    /* Vectorized k-loop: process 4 doubles per iteration */
    movq    $1, %r11                /* k_vec = 1 */
    movq    %rbx, %rax
    subq    $5, %rax                /* n_minus_5 */
    cmpq    %r11, %rax
    jl      4f                      /* skip vector loop if n_minus_5 < 1 */

3:  /* .Lvec_loop_\@ */
    vmovupd (%rsi, %r11, 8), %ymm0          /* center */
    vmovupd -8(%rsi, %r11, 8), %ymm1        /* left (k-1) */
    vmovupd 8(%rsi, %r11, 8), %ymm2         /* right (k+1) */
    vmovupd (%rdi, %r11, 8), %ymm3          /* jm1 */
    vmovupd (%rdx, %r11, 8), %ymm4          /* jp1 */
    vmovupd (%rcx, %r11, 8), %ymm5          /* im1 */
    vmovupd (%r10, %r11, 8), %ymm6          /* ip1 */

    vaddpd  %ymm1, %ymm2, %ymm7
    vaddpd  %ymm3, %ymm7, %ymm7
    vaddpd  %ymm4, %ymm7, %ymm7
    vaddpd  %ymm5, %ymm7, %ymm7
    vaddpd  %ymm6, %ymm7, %ymm7
    vmulpd  %ymm14, %ymm7, %ymm7            /* neighbors_sum * 0.125 */
    vmulpd  %ymm15, %ymm0, %ymm0            /* center * 0.25 */
    vaddpd  %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, (%r14, %r11, 8)          /* store to dst */

    addq    $4, %r11
    cmpq    %r11, %rax
    jge     3b

4:  /* .Lscalar_start_\@ */
    /* Scalar remainder loop for k = r11 .. n-2 */
    movq    %rbx, %rax
    subq    $2, %rax                /* n_minus_2 */
    cmpq    %r11, %rax
    jl      5f

    /* Use low 64 bits of ymm14/ymm15 as scalar constants */
5:  /* .Lscalar_loop_\@ */
    movsd   (%rsi, %r11, 8), %xmm0
    movsd   -8(%rsi, %r11, 8), %xmm1
    movsd   8(%rsi, %r11, 8), %xmm2
    movsd   (%rdi, %r11, 8), %xmm3
    movsd   (%rdx, %r11, 8), %xmm4
    movsd   (%rcx, %r11, 8), %xmm5
    movsd   (%r10, %r11, 8), %xmm6

    addsd   %xmm1, %xmm2
    addsd   %xmm3, %xmm2
    addsd   %xmm4, %xmm2
    addsd   %xmm5, %xmm2
    addsd   %xmm6, %xmm2
    mulsd   %xmm14, %xmm2
    mulsd   %xmm15, %xmm0
    addsd   %xmm2, %xmm0
    movsd   %xmm0, (%r14, %r11, 8)

    incq    %r11
    cmpq    %r11, %rax
    jge     5b

    /* End of j iteration */
5:  /* .Lj_next_\@ */
    incq    %r9
    movq    %rbx, %rax
    subq    $2, %rax                /* n_minus_2 */
    cmpq    %r9, %rax
    jge     2b                      /* continue j loop */

    /* End of i iteration */
    incq    %r8
    movq    %rbx, %rax
    subq    $2, %rax                /* n_minus_2 */
    cmpq    %r8, %rax
    jge     1b                      /* continue i loop */
.endm

heat3d:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B */
    movq    %rdi, %rbp        /* tsteps */
    movq    %rsi, %rbx        /* n */
    movq    %rdx, %r12        /* A (src_base initially) */
    movq    %rcx, %r13        /* B (dst_base initially) */

    /* Compute plane_stride = n * n * 8 */
    movq    %rbx, %rax
    imulq   %rbx, %rax        /* n*n */
    salq    $3, %rax          /* *8 */
    movq    %rax, %r15        /* plane_stride */

    /* Load constants into vector registers */
    vbroadcastsd const_0_125(%rip), %ymm14
    vbroadcastsd const_0_25(%rip), %ymm15

    /* Main time-step loop */
    testq   %rbp, %rbp
    jz      .Lend

.Ltstep_loop:
    /* Sweep 1: A -> B (src=r12, dst=r13) */
    DO_SWEEP
    /* Swap src and dst for next sweep */
    xchgq   %r12, %r13

    /* Sweep 2: B -> A (src=r12, dst=r13) */
    DO_SWEEP
    /* Swap back so r12=A, r13=B for next tstep */
    xchgq   %r12, %r13

    decq    %rbp
    jnz     .Ltstep_loop

.Lend:
    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size heat3d, .-heat3d
