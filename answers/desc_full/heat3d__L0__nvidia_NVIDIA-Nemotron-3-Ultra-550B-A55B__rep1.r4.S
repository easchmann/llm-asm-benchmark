.section .rodata
.align 32
const_0_125:
    .double 0.125

.section .text
.align 16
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

    /* Load arguments:
       RDI = tsteps
       RSI = n
       RDX = A
       RCX = B
    */
    movq    %rsi, %rbx            /* RBX = n */
    movq    %rdx, %r14            /* R14 = A */
    movq    %rcx, %r15            /* R15 = B */
    movq    %rdi, %rbp            /* RBP = tsteps counter */

    /* Compute strides in bytes:
       stride_i = n * n * 8
       stride_j = n * 8
    */
    movq    %rbx, %r12
    imulq   %rbx, %r12            /* R12 = n*n */
    shlq    $3, %r12              /* R12 = stride_i = n*n*8 */
    movq    %rbx, %r13
    shlq    $3, %r13              /* R13 = stride_j = n*8 */

    /* Main loop over tsteps */
.tsteps_loop:
    testq   %rbp, %rbp
    jz      .tsteps_done

    /* Phase 1: src = A (R14), dst = B (R15) */
    movq    %r14, %rdi            /* RDI = src */
    movq    %r15, %rsi            /* RSI = dst */
    call    compute_step

    /* Phase 2: src = B (R15), dst = A (R14) */
    movq    %r15, %rdi            /* RDI = src */
    movq    %r14, %rsi            /* RSI = dst */
    call    compute_step

    decq    %rbp
    jnz     .tsteps_loop

.tsteps_done:
    /* Epilogue: restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    retq

/* ------------------------------------------------------------------ */
/* compute_step: updates dst from src for all interior points.         */
/* Inputs:                                                             */
/*   RDI = src array base                                              */
/*   RSI = dst array base                                              */
/*   RBX = n                                                           */
/*   R12 = stride_i (bytes)                                            */
/*   R13 = stride_j (bytes)                                            */
/* Clobbers: RAX, RCX, RDX, R8, R9, R10, R11, RSI, YMM0-YMM7         */
/* Preserves: RBX, R12, R13, R14, R15, RBP (per System V)             */
/* ------------------------------------------------------------------ */
.align 16
compute_step:
    /* Save callee-saved registers we modify */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %rbp
    pushq   %r14
    pushq   %r15

    /* Load constant 0.125 into YMM0 (broadcast to 4 lanes) */
    vmovq   const_0_125(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0

    /* R8 = src base, R9 = dst base (preserved across i loop) */
    movq    %rdi, %r8
    movq    %rsi, %r9

    /* Compute n-1 for loop bounds */
    leaq    -1(%rbx), %r10        /* R10 = n-1 */

    /* Compute negative strides for i_minus and j_minus addressing */
    movq    %r12, %r11
    negq    %r11                  /* R11 = -stride_i */
    movq    %r13, %rsi
    negq    %rsi                  /* RSI = -stride_j (RSI free after saving dst base) */

    /* i loop: i = 1 .. n-2 */
    movq    $1, %rbp              /* RBP = i */
.i_loop:
    cmpq    %r10, %rbp            /* compare i with n-1 */
    jge     .i_loop_end

    /* base_src_i = src + i * stride_i -> store in R14 */
    movq    %rbp, %rax
    imulq   %r12, %rax
    addq    %r8, %rax
    movq    %rax, %r14            /* R14 = base_src_i */

    /* base_dst_i = dst + i * stride_i -> store in R15 */
    movq    %rbp, %rax
    imulq   %r12, %rax
    addq    %r9, %rax
    movq    %rax, %r15            /* R15 = base_dst_i */

    /* j loop: j = 1 .. n-2 */
    movq    $1, %rdi              /* RDI = j */
.j_loop:
    cmpq    %r10, %rdi            /* compare j with n-1 */
    jge     .j_loop_end

    /* base_src_j = base_src_i + j * stride_j */
    movq    %rdi, %rdx
    imulq   %r13, %rdx
    addq    %r14, %rdx            /* RDX = base_src_j */

    /* base_dst_j = base_dst_i + j * stride_j */
    movq    %rdi, %rax
    imulq   %r13, %rax
    addq    %r15, %rax            /* RAX = base_dst_j */

    /* Advance to k=1 (first interior element) */
    addq    $8, %rdx              /* RDX = &src[i][j][1] */
    addq    $8, %rax              /* RAX = &dst[i][j][1] */

    /* Vector loop: process 4 doubles per iteration (AVX2) */
    /* vec_iter = (n-2) / 4 */
    movq    %rbx, %rcx
    subq    $2, %rcx
    shrq    $2, %rcx              /* RCX = vec_iter */
    testq   %rcx, %rcx
    jz      .vector_loop_end

    /* Use RDX as center pointer, RAX as dst pointer for vector loop */
.vector_loop:
    /* Load 4 doubles each: center, left, right, i_plus, i_minus, j_plus, j_minus */
    vmovupd (%rdx), %ymm1           /* center */
    vmovupd -8(%rdx), %ymm2         /* left (k-1) */
    vmovupd 8(%rdx), %ymm3          /* right (k+1) */
    vmovupd (%rdx,%r12), %ymm4      /* i_plus (i+1) */
    vmovupd (%rdx,%r11), %ymm5      /* i_minus (i-1) using R11 = -stride_i */
    vmovupd (%rdx,%r13), %ymm6      /* j_plus (j+1) */
    vmovupd (%rdx,%rsi), %ymm7      /* j_minus (j-1) using RSI = -stride_j */

    /* Compute second differences:
       k_dir = left - 2*center + right
       i_dir = i_minus - 2*center + i_plus
       j_dir = j_minus - 2*center + j_plus
    */
    vsubpd  %ymm1, %ymm2, %ymm2     /* left - center */
    vsubpd  %ymm1, %ymm3, %ymm3     /* right - center */
    vaddpd  %ymm3, %ymm2, %ymm2     /* k_dir = left + right - 2*center */

    vsubpd  %ymm1, %ymm5, %ymm5     /* i_minus - center */
    vsubpd  %ymm1, %ymm4, %ymm4     /* i_plus - center */
    vaddpd  %ymm4, %ymm5, %ymm5     /* i_dir = i_minus + i_plus - 2*center */

    vsubpd  %ymm1, %ymm7, %ymm7     /* j_minus - center */
    vsubpd  %ymm1, %ymm6, %ymm6     /* j_plus - center */
    vaddpd  %ymm6, %ymm7, %ymm7     /* j_dir = j_minus + j_plus - 2*center */

    /* Sum three directions */
    vaddpd  %ymm5, %ymm2, %ymm2     /* k_dir + i_dir */
    vaddpd  %ymm7, %ymm2, %ymm2     /* + j_dir */

    /* Multiply by 0.125 and add center */
    vmulpd  %ymm0, %ymm2, %ymm2     /* *0.125 */
    vaddpd  %ymm1, %ymm2, %ymm1     /* + center */

    /* Store result */
    vmovupd %ymm1, (%rax)

    /* Advance pointers by 32 bytes (4 doubles) */
    addq    $32, %rdx
    addq    $32, %rax

    decq    %rcx
    jnz     .vector_loop

.vector_loop_end:
    /* Remainder loop for (n-2) % 4 elements */
    movq    %rbx, %rcx
    subq    $2, %rcx
    andq    $3, %rcx                /* RCX = remainder count (0..3) */
    testq   %rcx, %rcx
    jz      .remainder_done

    /* RDX = center_ptr, RAX = dst_ptr (already at correct position after vector loop) */
.remainder_loop:
    /* Scalar computation for one element */
    vmovsd  (%rdx), %xmm1           /* center */
    vmovsd  -8(%rdx), %xmm2         /* left */
    vmovsd  8(%rdx), %xmm3          /* right */
    vmovsd  (%rdx,%r12), %xmm4      /* i_plus */
    vmovsd  (%rdx,%r11), %xmm5      /* i_minus */
    vmovsd  (%rdx,%r13), %xmm6      /* j_plus */
    vmovsd  (%rdx,%rsi), %xmm7      /* j_minus */

    /* k_dir = left - 2*center + right */
    vsubsd  %xmm1, %xmm2, %xmm2
    vsubsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    /* i_dir = i_minus - 2*center + i_plus */
    vsubsd  %xmm1, %xmm5, %xmm5
    vsubsd  %xmm1, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm5, %xmm5

    /* j_dir = j_minus - 2*center + j_plus */
    vsubsd  %xmm1, %xmm7, %xmm7
    vsubsd  %xmm1, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm7, %xmm7

    /* sum = k_dir + i_dir + j_dir */
    vaddsd  %xmm5, %xmm2, %xmm2
    vaddsd  %xmm7, %xmm2, %xmm2

    /* result = sum * 0.125 + center */
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm1, %xmm2, %xmm1

    vmovsd  %xmm1, (%rax)

    addq    $8, %rdx
    addq    $8, %rax
    decq    %rcx
    jnz     .remainder_loop

.remainder_done:
    /* Next j */
    incq    %rdi
    jmp     .j_loop

.j_loop_end:
    /* Next i */
    incq    %rbp
    jmp     .i_loop

.i_loop_end:
    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %rbp
    popq    %r13
    popq    %r12
    popq    %rbx
    retq

.size heat3d, .-heat3d
