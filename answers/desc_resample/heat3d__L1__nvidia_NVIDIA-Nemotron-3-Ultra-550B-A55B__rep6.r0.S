.section .rodata
.align 32
.LC_1:
    .quad 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000
.LC_2:
    .quad 0x4000000000000000, 0x4000000000000000, 0x4000000000000000, 0x4000000000000000
.LC_0125:
    .quad 0x3fc0000000000000, 0x3fc0000000000000, 0x3fc0000000000000, 0x3fc0000000000000
.LC_025:
    .quad 0x3fd0000000000000, 0x3fd0000000000000, 0x3fd0000000000000, 0x3fd0000000000000

.section .text
.globl heat3d
.type heat3d, @function
heat3d:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Allocate space for n-1 and n-2 on stack (16 bytes) */
    subq    $16, %rsp

    /* Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B */
    movq    %rdi, %rbx            /* rbx = tsteps */
    movq    %rsi, %r12            /* r12 = n (will become stride_j_bytes) */
    movq    %rdx, %r13            /* r13 = A */
    movq    %rcx, %r14            /* r14 = B */

    /* Compute n-1 and n-2, store on stack */
    movq    %r12, %r10
    decq    %r10                  /* r10 = n-1 */
    movq    %r10, %r11
    decq    %r11                  /* r11 = n-2 */
    movq    %r10, (%rsp)          /* stack[0] = n-1 */
    movq    %r11, 8(%rsp)         /* stack[8] = n-2 */

    /* Compute strides in bytes */
    movq    %r12, %r15
    imulq   %r12, %r15            /* r15 = n*n */
    shlq    $3, %r12              /* r12 = n*8 (stride_j_bytes) */
    shlq    $3, %r15              /* r15 = n*n*8 (stride_i_bytes) */

    /* Load constants into YMM registers */
    vmovapd .LC_1(%rip), %ymm0    /* ymm0 = 1.0 */
    vmovapd .LC_2(%rip), %ymm1    /* ymm1 = 2.0 */
    vmovapd .LC_0125(%rip), %ymm2 /* ymm2 = 0.125 */
    vmovapd .LC_025(%rip), %ymm3  /* ymm3 = 0.25 */

    /* Set up src/dst for phase loop (phase 0: A->B, phase 1: B->A) */
    movq    %r13, %rsi            /* src = A */
    movq    %r14, %rdi            /* dst = B */
    movq    $2, %rbp              /* phase counter */

.L_tsteps_loop:
    testq   %rbx, %rbx
    jz      .L_tsteps_done
    decq    %rbx

.L_phase_loop:
    /* ----- Inner loops for current src (rsi) and dst (rdi) ----- */
    /* i loop: 1 <= i <= n-2 */
    movq    $1, %r8               /* i = 1 */
    movq    (%rsp), %r10          /* load n-1 */
.L_i_loop:
    cmpq    %r10, %r8
    jge     .L_i_loop_end

    /* i_stride_bytes = i * stride_i_bytes */
    movq    %r8, %rax
    imulq   %r15, %rax            /* rax = i * stride_i_bytes */

    /* j loop: 1 <= j <= n-2 */
    movq    $1, %r9               /* j = 1 */
.L_j_loop:
    cmpq    %r10, %r9
    jge     .L_j_loop_end

    /* j_stride_bytes = j * stride_j_bytes */
    movq    %r9, %rcx
    imulq   %r12, %rcx            /* rcx = j * stride_j_bytes */

    /* src_base = rsi + rax + rcx */
    leaq    (%rsi,%rax,%rcx), %rdx
    /* dst_base = rdi + rax + rcx */
    leaq    (%rdi,%rax,%rcx), %r13

    /* Precompute neighbor plane bases */
    leaq    (%rdx,%r15), %rax     /* i_plus_base  = src_base + stride_i_bytes */
    leaq    (%rdx,%r12), %rcx     /* j_plus_base  = src_base + stride_j_bytes */
    leaq    -8(%rdx,%r15), %r10   /* i_minus_base = src_base - stride_i_bytes (using -8 offset? wait, we need base for k=0. We'll compute base without k offset. Actually we need base address for the plane at k=0. So i_minus_base = src_base - stride_i_bytes. We can do leaq -8(%rdx,%r15) is not correct because -8 is constant. Better: movq %rdx, %r10; subq %r15, %r10. But we have free registers? Let's use r10 and r11 for i_minus_base and j_minus_base. We'll compute them with sub. */
    /* We'll recompute using sub to avoid addressing mode limitations. */
    movq    %rdx, %r10
    subq    %r15, %r10            /* r10 = i_minus_base */
    movq    %rdx, %r11
    subq    %r12, %r11            /* r11 = j_minus_base */
    /* Now rax = i_plus_base, rcx = j_plus_base, r10 = i_minus_base, r11 = j_minus_base */

    /* k vector loop: 1 <= k <= n-2, step 4 */
    movq    $1, %r14              /* k = 1 */
    movq    8(%rsp), %rax         /* load n-2 */
    subq    $3, %rax              /* rax = n-5 (max k for vector loop) */
.L_k_vec_loop:
    cmpq    %rax, %r14
    jg      .L_k_vec_end

    /* k_offset = k * 8 */
    movq    %r14, %r14            /* dummy to avoid warning? Actually we need to compute offset. Use a temporary register. */
    movq    %r14, %r15            /* r15 = k (but r15 is stride_i_bytes! We must not overwrite r15). We have a conflict: r15 is stride_i_bytes, we need it for neighbor loads. We cannot use r15 for k. Let's use another register for k_offset. We have rbx, rbp, r12, r13, r14, r15. r14 is k, r15 is stride_i_bytes. We can use r14 for k and compute offset in a different register, say r12? But r12 is stride_j_bytes. We can use a register that is free in the k loop: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11, rbx, rbp, r13 are used or constant. We have no free register! We need to compute k_offset. We can use the fact that we can scale index in addressing mode: we can use (%rdx, %r14, 8) for center. But we also need left and right which are -8 and +8 from center. We can do -8(%rdx, %r14, 8) and 8(%rdx, %r14, 8). That works! So we don't need a separate k_offset register. We can use %r14 as index with scale 8. Let's use that. */
    /* We'll use addressing modes with scale 8. */
    /* Center: (%rdx, %r14, 8) */
    /* Left:   -8(%rdx, %r14, 8) */
    /* Right:  8(%rdx, %r14, 8) */
    /* i_plus: (%rax, %r14, 8) */
    /* i_minus: (%r10, %r14, 8) */
    /* j_plus: (%rcx, %r14, 8) */
    /* j_minus: (%r11, %r14, 8) */
    /* Store: (%r13, %r14, 8) */

    /* Load center */
    vmovupd (%rdx,%r14,8), %ymm4
    /* Load left */
    vmovupd -8(%rdx,%r14,8), %ymm5
    /* Load right */
    vmovupd 8(%rdx,%r14,8), %ymm6
    /* Load i_plus */
    vmovupd (%rax,%r14,8), %ymm7
    /* Load i_minus */
    vmovupd (%r10,%r14,8), %ymm8
    /* Load j_plus */
    vmovupd (%rcx,%r14,8), %ymm9
    /* Load j_minus */
    vmovupd (%r11,%r14,8), %ymm10

    /* Compute sum of six neighbors */
    vaddpd  %ymm5, %ymm6, %ymm5        /* left + right */
    vaddpd  %ymm7, %ymm8, %ymm7        /* i_plus + i_minus */
    vaddpd  %ymm9, %ymm10, %ymm9       /* j_plus + j_minus */
    vaddpd  %ymm7, %ymm5, %ymm5        /* + i_sum */
    vaddpd  %ymm9, %ymm5, %ymm5        /* + j_sum = sum of 6 neighbors */

    /* Multiply by 0.125 */
    vmulpd  %ymm2, %ymm5, %ymm5        /* 0.125 * sum */

    /* Compute center * 0.25 */
    vmulpd  %ymm3, %ymm4, %ymm4        /* center * 0.25 */

    /* Result = center*0.25 + 0.125*sum */
    vaddpd  %ymm5, %ymm4, %ymm4

    /* Store to destination */
    vmovupd %ymm4, (%r13,%r14,8)

    /* Increment k by 4 */
    addq    $4, %r14
    jmp     .L_k_vec_loop

.L_k_vec_end:
    /* Scalar remainder loop for k */
    movq    8(%rsp), %rax         /* n-2 */
    incq    %rax                  /* n-1 (exclusive upper bound) */
.L_k_scalar_loop:
    cmpq    %rax, %r14
    jge     .L_k_scalar_end

    /* Compute scalar version for a single k */
    /* We'll use xmm registers for scalar doubles */
    /* Load center */
    vmovsd  (%rdx,%r14,8), %xmm4
    /* Load left */
    vmovsd  -8(%rdx,%r14,8), %xmm5
    /* Load right */
    vmovsd  8(%rdx,%r14,8), %xmm6
    /* Load i_plus */
    vmovsd  (%rax,%r14,8), %xmm7   /* wait, rax is n-1? We overwrote rax. We need the neighbor bases again. We have them in rax, rcx, r10, r11 but rax was overwritten. We should have saved neighbor bases in registers that survive the scalar loop. We used rax for i_plus_base, but we overwrote rax with n-1. Let's save neighbor bases in callee-saved registers or stack. We have r12, r13, r14, r15, rbx, rbp. r12 is stride_j_bytes, r13 is dst_base, r14 is k, r15 is stride_i_bytes. We can use rbx and rbp? They are used for outer loops. We can store neighbor bases on stack. Let's allocate more stack space. But we can also recompute them quickly. Since we have src_base in rdx, we can recompute i_plus_base = rdx + r15, etc. But r15 is stride_i_bytes. We can do that in the scalar loop. Let's recompute using rdx and strides. We'll use temporary registers. We have rax, rcx free? rax is loop bound, rcx is j_plus_base but we overwrote? Actually after vector loop, rcx still holds j_plus_base? We used rcx for j_plus_base and then we didn't change it. But we used rcx in vector loop as base for j_plus. It should still hold j_plus_base. Similarly rax was i_plus_base but we overwrote it with n-5 then n-1. So we lost i_plus_base. r10 is i_minus_base, r11 is j_minus_base. They are still valid. So we have i_minus_base (r10), j_plus_base (rcx), j_minus_base (r11). We need i_plus_base. We can recompute i_plus_base = rdx + r15. Let's do that in the scalar loop. */
    /* We'll recompute i_plus_base in rax. */
    leaq    (%rdx,%r15), %rax     /* i_plus_base */
    /* Now load */
    vmovsd  (%rax,%r14,8), %xmm7
    /* Load i_minus */
    vmovsd  (%r10,%r14,8), %xmm8
    /* Load j_plus */
    vmovsd  (%rcx,%r14,8), %xmm9
    /* Load j_minus */
    vmovsd  (%r11,%r14,8), %xmm10

    /* Compute */
    vaddsd  %xmm5, %xmm6, %xmm5        /* left+right */
    vaddsd  %xmm7, %xmm8, %xmm7        /* i_plus+i_minus */
    vaddsd  %xmm9, %xmm10, %xmm9       /* j_plus+j_minus */
    vaddsd  %xmm7, %xmm5, %xmm5
    vaddsd  %xmm9, %xmm5, %xmm5        /* sum6 */
    vmulsd  %xmm2, %xmm5, %xmm5        /* 0.125*sum6 (xmm2 has 0.125 in low element) */
    vmulsd  %xmm3, %xmm4, %xmm4        /* center*0.25 */
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r13,%r14,8)

    incq    %r14
    jmp     .L_k_scalar_loop

.L_k_scalar_end:
    /* Next j */
    incq    %r9
    jmp     .L_j_loop

.L_j_loop_end:
    /* Next i */
    incq    %r8
    jmp     .L_i_loop

.L_i_loop_end:
    /* End of phase: swap src and dst */
    movq    %rsi, %rax
    movq    %rdi, %rsi
    movq    %rax, %rdi
    decq    %rbp
    jnz     .L_phase_loop

    /* Reset phase counter for next tstep */
    movq    $2, %rbp
    jmp     .L_tsteps_loop

.L_tsteps_done:
    /* Restore stack and registers */
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    retq

.size heat3d, .-heat3d
