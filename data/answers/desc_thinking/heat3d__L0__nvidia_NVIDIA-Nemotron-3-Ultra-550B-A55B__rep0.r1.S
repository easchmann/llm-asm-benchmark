.section .rodata
.align 32
.LC_0_125:
    .double 0.125, 0.125, 0.125, 0.125

.section .text
.globl heat3d
.type heat3d, @function

# Macro for one stencil phase: dst = stencil(src)
# Arguments: src_base_reg, dst_base_reg (registers holding base pointers)
# Uses preserved registers: rbx (stride_i), rbp (stride_j), r13 (n), ymm0 (0.125)
# Clobbers: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11, ymm2-ymm11
.macro STENCIL_PHASE src_base dst_base
    # Limit for interior indices: n - 2
    movq    %r13, %rdi
    subq    $2, %rdi
    jle     .L_phase_done_\@

    # Copy base pointers to r8/r9 (will become row_start pointers)
    movq    \src_base, %r8
    movq    \dst_base, %r9

    # Loop i = 1 .. n-2
    movq    $1, %r10
.L_i_loop_\@:
    cmpq    %rdi, %r10
    jg      .L_i_loop_end_\@

    # Compute row_start pointers for this i, j=1, k=1
    # row_start = base + i*stride_i + stride_j + 8
    imulq   %r10, %rbx, %rsi      # rsi = i * stride_i
    addq    %rsi, %r8
    addq    %rsi, %r9
    addq    %rbp, %r8             # + stride_j (j=1)
    addq    %rbp, %r9
    addq    $8, %r8               # + 8 (k=1)
    addq    $8, %r9

    # Loop j = 1 .. n-2
    movq    $1, %r11
.L_j_loop_\@:
    cmpq    %rdi, %r11
    jg      .L_j_loop_end_\@

    # Set up running pointers for k-loop
    movq    %r8, %rax             # k_ptr_src
    movq    %r9, %rcx             # k_ptr_dst

    # Vectorized k-loop (4 doubles per iteration)
    movq    %rdi, %rdx
    shrq    $2, %rdx              # (n-2) / 4
    testq   %rdx, %rdx
    jz      .L_k_scalar_\@

.L_k_vector_\@:
    # Load center, z-1, z+1
    vmovupd (%rax), %ymm2
    vmovupd -8(%rax), %ymm3
    vmovupd 8(%rax), %ymm4

    # Load x+1 (i+1)
    vmovupd (%rax, %rbx), %ymm6
    # Load x-1 (i-1)
    movq    %rax, %rsi
    subq    %rbx, %rsi
    vmovupd (%rsi), %ymm5

    # Load y+1 (j+1)
    vmovupd (%rax, %rbp), %ymm8
    # Load y-1 (j-1)
    movq    %rax, %rsi
    subq    %rbp, %rsi
    vmovupd (%rsi), %ymm7

    # Stencil computation
    vaddpd  %ymm5, %ymm6, %ymm9     # xm + xp
    vaddpd  %ymm7, %ymm8, %ymm10    # ym + yp
    vaddpd  %ymm3, %ymm4, %ymm11    # zm + zp
    vaddpd  %ymm9, %ymm10, %ymm9    # xy sum
    vaddpd  %ymm9, %ymm11, %ymm9    # all neighbors sum
    vaddpd  %ymm2, %ymm2, %ymm10    # 2 * center
    vaddpd  %ymm9, %ymm10, %ymm9    # neighbors + 2*center
    vmulpd  %ymm0, %ymm9, %ymm9     # * 0.125

    # Store result
    vmovupd %ymm9, (%rcx)

    # Advance k by 4
    addq    $32, %rax
    addq    $32, %rcx
    decq    %rdx
    jnz     .L_k_vector_\@

.L_k_scalar_\@:
    # Scalar remainder loop for (n-2) % 4 elements
    movq    %rdi, %rdx
    andq    $3, %rdx
    testq   %rdx, %rdx
    jz      .L_k_done_\@

.L_k_scalar_loop_\@:
    vmovsd  (%rax), %xmm2
    vmovsd  -8(%rax), %xmm3
    vmovsd  8(%rax), %xmm4
    vmovsd  (%rax, %rbx), %xmm6
    movq    %rax, %rsi
    subq    %rbx, %rsi
    vmovsd  (%rsi), %xmm5
    vmovsd  (%rax, %rbp), %xmm8
    movq    %rax, %rsi
    subq    %rbp, %rsi
    vmovsd  (%rsi), %xmm7

    vaddsd  %xmm5, %xmm6, %xmm9
    vaddsd  %xmm7, %xmm8, %xmm10
    vaddsd  %xmm3, %xmm4, %xmm11
    vaddsd  %xmm9, %xmm10, %xmm9
    vaddsd  %xmm9, %xmm11, %xmm9
    vaddsd  %xmm2, %xmm2, %xmm10
    vaddsd  %xmm9, %xmm10, %xmm9
    vmulsd  %xmm0, %xmm9, %xmm9
    vmovsd  %xmm9, (%rcx)

    addq    $8, %rax
    addq    $8, %rcx
    decq    %rdx
    jnz     .L_k_scalar_loop_\@

.L_k_done_\@:
    # Next j: advance row_start pointers by stride_j
    addq    %rbp, %r8
    addq    %rbp, %r9
    incq    %r11
    jmp     .L_j_loop_\@

.L_j_loop_end_\@:
    # Next i
    incq    %r10
    jmp     .L_i_loop_\@

.L_i_loop_end_\@:
.L_phase_done_\@:
.endm

heat3d:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments
    movq    %rdi, %r12          # tsteps
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # B

    # Compute strides in bytes
    # stride_i = n * n * 8
    movq    %r13, %rax
    imulq   %r13, %rax
    salq    $3, %rax
    movq    %rax, %rbx          # rbx = stride_i

    # stride_j = n * 8
    movq    %r13, %rax
    salq    $3, %rax
    movq    %rax, %rbp          # rbp = stride_j

    # Load constant 0.125 into ymm0
    vmovupd .LC_0_125(%rip), %ymm0

    # Main time-step loop
.L_tsteps_loop:
    testq   %r12, %r12
    jle     .L_tsteps_end

    # Phase 1: B from A (src=A, dst=B)
    STENCIL_PHASE %r14, %r15

    # Phase 2: A from B (src=B, dst=A)
    STENCIL_PHASE %r15, %r14

    decq    %r12
    jmp     .L_tsteps_loop

.L_tsteps_end:
    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size heat3d, .-heat3d
