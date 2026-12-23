# ni_flattening
# void ni_flattening(long n, const double *q, double *flat)
#
# System V x86-64 calling convention:
#   %rdi = n
#   %rsi = q
#   %rdx = flat

    .text
    .globl ni_flattening
    .type ni_flattening, @function

# Constants in rodata
    .section .rodata
    .p2align 3
.LLC_eta:
    .double 1e-99
.LLC_0_85:
    .double 0.85
.LLC_0_10:
    .double 0.10
.LLC_0_75:
    .double 0.75
.LLC_0_50:
    .double 0.50
.LLC_1_0:
    .double 1.0
.LLC_0_0:
    .double 0.0
.LLC_mask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF

    .section .text

ni_flattening:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load arguments
    movq    %rdi, %r15      # r15 = n
    movq    %rsi, %r14      # r14 = q
    movq    %rdx, %r13      # r13 = flat

    # Check if n <= 0
    testq   %r15, %r15
    jle     .Ldone

    # Load mask for absolute value
    leaq    .LLC_mask(%rip), %r12  # r12 = pointer to mask (128-bit)

    # Loop counter: use %rcx = 0
    xorl    %ecx, %ecx      # c = 0

.Lloop:
    # For cell i = ecx
    # q[i] starts at q + 7*(i+2)*8 = q + 56*(i+2) = q + 112 + 56*i
    # Compute offset = 112 + 56*i
    movl    %ecx, %eax
    imull   $56, %eax
    leaq    (%r14, %rax, 1), %rbx
    addq    $112, %rbx      # rbx = pointer to start of cell i (density)

    # Load needed values:
    # Cell i: x-vel at +8, pressure at +32, gamma at +40
    movsd   8(%rbx), %xmm0       # u_i
    movsd   32(%rbx), %xmm1      # p_i
    movsd   40(%rbx), %xmm2      # gamma_i

    # Cell i-1: pressure at q[7*(i+1)+4] = q + 56*(i+1) + 32 = rbx - 56 + 32 = rbx - 24
    movsd   -24(%rbx), %xmm3     # p_{i-1}

    # Cell i+1: x-vel at q[7*(i+3)+1] = q + 56*(i+3) + 8 = rbx + 56*2 + 8 = rbx + 112 + 8 = rbx + 120? 
    # Wait, let me recalculate. Cell i+1 starts at rbx + 56.
    # x-vel of cell i+1: rbx + 56 + 8 = rbx + 64
    # pressure of cell i+1: rbx + 56 + 32 = rbx + 88
    movsd   64(%rbx), %xmm4      # u_{i+1}
    movsd   88(%rbx), %xmm5      # p_{i+1}

    # Cell i-2: pressure at q[7*i+4] = q + 56*i + 32 = rbx - 112 + 32 = rbx - 80
    movsd   -80(%rbx), %xmm6     # p_{i-2}

    # Cell i+2: pressure at q[7*(i+4)+4] = q + 56*(i+4) + 32 = rbx + 56*3 + 32 = rbx + 168 + 32 = rbx + 200?
    # Wait: cell i+2 starts at rbx + 56*2 = rbx + 112
    # pressure of cell i+2: rbx + 112 + 32 = rbx + 144
    movsd   144(%rbx), %xmm7     # p_{i+2}

    # Compute Delta p_i = |p_{i+1} - p_{i-1}|
    subsd   %xmm3, %xmm5         # xmm5 = p_{i+1} - p_{i-1}
    andpd   (%r12), %xmm5        # xmm5 = |p_{i+1} - p_{i-1}| = Delta p_i

    # Save Delta p_i to a register we can reuse
    movsd   %xmm5, %xmm9         # xmm9 = Delta p_i

    # Compute |p_{i+2} - p_{i-2}|
    subsd   %xmm6, %xmm7         # xmm7 = p_{i+2} - p_{i-2}
    andpd   (%r12), %xmm7        # xmm7 = |p_{i+2} - p_{i-2}|

    # Compute max(eta, |p_{i+2} - p_{i-2}|)
    leaq    .LLC_eta(%rip), %r8
    movsd   (%r8), %xmm8
    maxsd   %xmm7, %xmm8         # xmm8 = max(eta, |p_{i+2} - p_{i-2}|)

    # b_i = Delta p_i / max(eta, |p_{i+2} - p_{i-2}|)
    movsd   %xmm9, %xmm10        # xmm10 = Delta p_i
    divsd   %xmm8, %xmm10        # xmm10 = b_i

    # Z_i = Delta p_i / (gamma_i * p_i)
    mulsd   %xmm1, %xmm2         # xmm2 = gamma_i * p_i
    movsd   %xmm9, %xmm11        # xmm11 = Delta p_i
    divsd   %xmm2, %xmm11        # xmm11 = Z_i

    # a_i = max(0, min(1, (0.85 - b_i) / 0.10))
    leaq    .LLC_0_85(%rip), %r8
    movsd   (%r8), %xmm8
    subsd   %xmm10, %xmm8        # xmm8 = 0.85 - b_i

    leaq    .LLC_0_10(%rip), %r8
    movsd   (%r8), %xmm0
    divsd   %xmm0, %xmm8         # xmm8 = (0.85 - b_i) / 0.10

    # min(1, xmm8)
    leaq    .LLC_1_0(%rip), %r8
    movsd   (%r8), %xmm0
    minsd   %xmm0, %xmm8         # xmm8 = min(1.0, (0.85-b_i)/0.10)

    # max(0, xmm8)
    leaq    .LLC_0_0(%rip), %r8
    movsd   (%r8), %xmm0
    maxsd   %xmm0, %xmm8         # xmm8 = a_i

    # Check if u_{i+1} < u_i
    ucomisd %xmm0, %xmm4         # Compare: if u_{i+1} < u_i, CF=1
    # Actually: ucomisd xmm4, xmm0 sets CF if xmm4 > xmm0 or unordered
    # Let me use: ucomisd %xmm4, %xmm0  -- no, let me think again.
    # We want to know if u_{i+1} < u_i
    # ucomisd %xmm4, %xmm0: compares xmm4 with xmm0
    # If xmm4 < xmm0 (u_{i+1} < u_i), then CF=1, ZF=0, PF=0
    # If xmm4 == xmm0, then CF=0, ZF=1, PF=0
    # If xmm4 > xmm0, then CF=0, ZF=0, PF=0
    # So: if CF=1, then u_{i+1} < u_i -> f_i = max(a_i, min(1, (0.75 - Z_i) / 0.50))
    # Otherwise f_i = 1
    ucomisd %xmm4, %xmm0         # Compare u_{i+1} with u_i
    jnb     .Lf_is_one           # If not below (i.e., u_{i+1} >= u_i), f_i = 1

    # f_i = max(a_i, min(1, (0.75 - Z_i) / 0.50))
    leaq    .LLC_0_75(%rip), %r8
    movsd   (%r8), %xmm0
    subsd   %xmm11, %xmm0        # xmm0 = 0.75 - Z_i

    leaq    .LLC_0_50(%rip), %r8
    movsd   (%r8), %xmm4
    divsd   %xmm4, %xmm0         # xmm0 = (0.75 - Z_i) / 0.50

    leaq    .LLC_1_0(%rip), %r8
    movsd   (%r8), %xmm4
    minsd   %xmm4, %xmm0         # xmm0 = min(1.0, (0.75-Z_i)/0.50)

    maxsd   %xmm0, %xmm8         # xmm8 = max(a_i, xmm0) = f_i
    jmp     .Lstore

.Lf_is_one:
    leaq    .LLC_1_0(%rip), %r8
    movsd   (%r8), %xmm8         # f_i = 1.0

.Lstore:
    # Store f_i to flat[i]
    movl    %ecx, %eax
    movsd   %xmm8, (%r13, %rax, 8)

    # Increment loop counter
    addl    $1, %ecx
    cmpl    %r15d, %ecx
    jl      .Lloop

.Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size ni_flattening, .-ni_flattening
