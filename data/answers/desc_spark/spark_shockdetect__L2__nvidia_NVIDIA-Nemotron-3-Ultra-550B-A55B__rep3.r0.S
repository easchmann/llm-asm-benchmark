.section .rodata
.align 16
c_half:      .double 0.5
c_tenth:     .double 0.1
c_abs_mask:  .quad 0x7FFFFFFFFFFFFFFF
c_sign_mask: .quad 0x8000000000000000

.section .text
.globl spark_shockdetect
.type spark_shockdetect, @function
spark_shockdetect:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    subq    $96, %rsp                 # space for xmm6-xmm11 (6*16)
    vmovdqa %xmm6, (%rsp)
    vmovdqa %xmm7, 16(%rsp)
    vmovdqa %xmm8, 32(%rsp)
    vmovdqa %xmm9, 48(%rsp)
    vmovdqa %xmm10, 64(%rsp)
    vmovdqa %xmm11, 80(%rsp)

    # Load constants
    vmovsd  c_half(%rip), %xmm4       # 0.5
    vmovsd  c_tenth(%rip), %xmm5      # 0.1
    vmovq   c_abs_mask(%rip), %xmm10  # abs mask
    vmovq   c_sign_mask(%rip), %xmm11 # sign mask (for negation)

    # Arguments: n in rdi, q in rsi, tiny in xmm0, shock in rdx
    vmovsd  %xmm0, %xmm3              # tiny (volatile)
    vmovsd  %xmm3, %xmm9              # tiny (saved in xmm9)

    movq    %rsi, %r12                # q
    movq    %rdx, %r13                # shock
    movq    %rdi, %rbx                # n (counter)

    # Pointer to cell 0: q + 56 bytes (7 doubles * 8)
    leaq    56(%r12), %r14            # ptr_i = base address of cell 0

.Lloop:
    testq   %rbx, %rbx
    jz      .Lend

    # --- Load pressures for cells i-1, i, i+1 ---
    vmovsd  32(%r14), %xmm0           # p_i
    vmovsd  -24(%r14), %xmm1          # p_{i-1}
    vmovsd  88(%r14), %xmm2           # p_{i+1}

    # p_min = min(p_{i-1}, p_i, p_{i+1})
    vminsd  %xmm1, %xmm0, %xmm0
    vminsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, %xmm6              # save p_min in xmm6

    # --- Load x-velocities for cells i-1 and i+1 ---
    vmovsd  -48(%r14), %xmm0          # u_{i-1}
    vmovsd  64(%r14), %xmm1           # u_{i+1}

    # D_i = 0.5 * (u_{i+1} - u_{i-1})
    vsubsd  %xmm0, %xmm1, %xmm0
    vmulsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, %xmm7              # save D_i in xmm7

    # --- Compute sound speeds and c_min ---
    # Cell i-1
    vmovsd  -56(%r14), %xmm0          # rho_{i-1}
    vmaxsd  %xmm9, %xmm0, %xmm0       # max(rho, tiny)
    vmovsd  -24(%r14), %xmm1          # p_{i-1}
    vmovsd  -16(%r14), %xmm2          # gamma_{i-1}
    vmulsd  %xmm1, %xmm2, %xmm1       # gamma * p
    vdivsd  %xmm0, %xmm1, %xmm1       # (gamma*p)/max_rho
    vsqrtsd %xmm1, %xmm8              # c_{i-1} -> c_min

    # Cell i
    vmovsd  0(%r14), %xmm0            # rho_i
    vmaxsd  %xmm9, %xmm0, %xmm0
    vmovsd  32(%r14), %xmm1           # p_i
    vmovsd  40(%r14), %xmm2           # gamma_i
    vmulsd  %xmm1, %xmm2, %xmm1
    vdivsd  %xmm0, %xmm1, %xmm1
    vsqrtsd %xmm1, %xmm0              # c_i
    vminsd  %xmm0, %xmm8, %xmm8       # c_min = min(c_min, c_i)

    # Cell i+1
    vmovsd  56(%r14), %xmm0           # rho_{i+1}
    vmaxsd  %xmm9, %xmm0, %xmm0
    vmovsd  88(%r14), %xmm1           # p_{i+1}
    vmovsd  96(%r14), %xmm2           # gamma_{i+1}
    vmulsd  %xmm1, %xmm2, %xmm1
    vdivsd  %xmm0, %xmm1, %xmm1
    vsqrtsd %xmm1, %xmm0              # c_{i+1}
    vminsd  %xmm0, %xmm8, %xmm8       # c_min = min(c_min, c_{i+1})

    # --- Compute G_i = 0.5 * |p_{i+1} - p_{i-1}| ---
    vmovsd  -24(%r14), %xmm0          # p_{i-1}
    vmovsd  88(%r14), %xmm1           # p_{i+1}
    vsubsd  %xmm0, %xmm1, %xmm0       # p_{i+1} - p_{i-1}
    vandpd  %xmm10, %xmm0, %xmm0      # absolute value
    vmulsd  %xmm4, %xmm0, %xmm0       # G_i = 0.5 * |...|

    # --- Condition 1: G_i >= 0.5 * p_min ---
    vmulsd  %xmm4, %xmm6, %xmm1       # 0.5 * p_min
    vcomisd %xmm1, %xmm0              # compare G_i (xmm0) with 0.5*p_min (xmm1)
    setae   %al                       # al = 1 if G_i >= 0.5*p_min
    movzbl  %al, %eax                 # eax = 0 or 1

    # --- Condition 2: D_i <= -0.1 * c_min ---
    vmulsd  %xmm5, %xmm8, %xmm1       # 0.1 * c_min
    vxorpd  %xmm11, %xmm1, %xmm1      # negate -> -0.1 * c_min
    vcomisd %xmm7, %xmm1              # compare -0.1*c_min (xmm1) with D_i (xmm7)
    setae   %dl                       # dl = 1 if D_i <= -0.1*c_min
    movzbl  %dl, %edx
    andl    %edx, %eax                # eax = 1 only if both conditions true

    # Store result
    movq    %rax, (%r13)

    # Advance pointers
    addq    $56, %r14                 # next cell
    addq    $8, %r13                  # shock++
    decq    %rbx
    jmp     .Lloop

.Lend:
    # Restore callee-saved XMM registers
    vmovdqa (%rsp), %xmm6
    vmovdqa 16(%rsp), %xmm7
    vmovdqa 32(%rsp), %xmm8
    vmovdqa 48(%rsp), %xmm9
    vmovdqa 64(%rsp), %xmm10
    vmovdqa 80(%rsp), %xmm11
    addq    $96, %rsp

    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size spark_shockdetect, .-spark_shockdetect
