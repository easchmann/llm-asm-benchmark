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
    .globl ni_flattening
    .type ni_flattening, @function

ni_flattening:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    subq    $32, %rsp
    # Allocate 32 bytes on stack (aligned)

    # Load arguments
    movq    %rdi, %r15      # r15 = n
    movq    %rsi, %r14      # r14 = q
    movq    %rdx, %r13      # r13 = flat

    # Load constants
    leaq    .LLC_mask(%rip), %r12  # r12 = pointer to mask

    testq   %r15, %r15
    jle     .Ldone

    # Loop counter
    xorl    %ecx, %ecx      # c = 0

.Lloop:
    # For cell i = ecx
    # Compute base pointer for cell i: q + 56*(i+2) = q + 56*i + 112
    # Use: rax = i * 56
    movl    %ecx, %eax
    imull   $56, %eax
    leaq    (%r14, %rax), %rbx
    addq    $112, %rbx      # rbx = &q[7*(i+2)] = start of cell i

    # Save the index for later
    movl    %ecx, 24(%rsp)  # save index at 24(%rsp)

    # Load needed values
    # Cell i: x-vel at +8, pressure at +32, gamma at +40
    movsd   8(%rbx), %xmm0       # u_i
    movsd   32(%rbx), %xmm1      # p_i
    movsd   40(%rbx), %xmm2      # gamma_i

    # Cell i-1: pressure at -24
    movsd   -24(%rbx), %xmm3     # p_{i-1}

    # Cell i+1: x-vel at +64, pressure at +88
    movsd   64(%rbx), %xmm4      # u_{i+1}
    movsd   88(%rbx), %xmm5      # p_{i+1}

    # Cell i-2: pressure at -80
    movsd   -80(%rbx), %xmm6     # p_{i-2}

    # Cell i+2: pressure at +144
    movsd   144(%rbx), %xmm7     # p_{i+2}

    # Compute Delta p_i = |p_{i+1} - p_{i-1}|
    subsd   %xmm3, %xmm5         # xmm5 = p_{i+1} - p_{i-1}
    andpd   (%r12), %xmm5        # xmm5 = |p_{i+1} - p_{i-1}| = Delta p_i

    # Save Delta p_i
    movsd   %xmm5, 0(%rsp)

    # Compute |p_{i+2} - p_{i-2}|
    subsd   %xmm6, %xmm7         # xmm7 = p_{i+2} - p_{i-2}
    andpd   (%r12), %xmm7        # xmm7 = |p_{i+2} - p_{i-2}|

    # Compute max(eta, |p_{i+2} - p_{i-2}|)
    leaq    .LLC_eta(%rip), %r8
    movsd   (%r8), %xmm8
    maxsd   %xmm7, %xmm8         # xmm8 = max(eta, |p_{i+2} - p_{i-2}|)

    # b_i = Delta p_i / max(eta, |p_{i+2} - p_{i-2}|)
    movsd   0(%rsp), %xmm9
    divsd   %xmm8, %xmm9         # xmm9 = b_i

    # Z_i = Delta p_i / (gamma_i * p_i)
    mulsd   %xmm1, %xmm2         # xmm2 = gamma_i * p_i
    movsd   0(%rsp), %xmm10
    divsd   %xmm2, %xmm10        # xmm10 = Z_i

    # a_i = max(0, min(1, (0.85 - b_i) / 0.10))
    leaq    .LLC_0_85(%rip), %r8
    movsd   (%r8), %xmm11
    subsd   %xmm9, %xmm11        # xmm11 = 0.85 - b_i

    leaq    .LLC_0_10(%rip), %r8
    movsd   (%r8), %xmm8
    divsd   %xmm8, %xmm11        # xmm11 = (0.85 - b_i) / 0.10

    # min(1, xmm11)
    leaq    .LLC_1_0(%rip), %r8
    movsd   (%r8), %xmm8
    minsd   %xmm8, %xmm11        # xmm11 = min(1.0, (0.85-b_i)/0.10)

    # max(0, xmm11)
    leaq    .LLC_0_0(%rip), %r8
    movsd   (%r8), %xmm8
    maxsd   %xmm8, %xmm11        # xmm11 = a_i

    # Check if u_{i+1} < u_i
    ucomisd %xmm0, %xmm4         # Compare xmm4 (u_{i+1}) with xmm0 (u_i)
    # CF set if xmm4 < xmm0, i.e., u_{i+1} < u_i
    jnb     .Lf_is_one           # If u_{i+1} >= u_i, f_i = 1

    # f_i = max(a_i, min(1, (0.75 - Z_i) / 0.50))
    leaq    .LLC_0_75(%rip), %r8
    movsd   (%r8), %xmm8
    subsd   %xmm10, %xmm8        # xmm8 = 0.75 - Z_i

    leaq    .LLC_0_50(%rip), %r8
    movsd   (%r8), %xmm9
    divsd   %xmm9, %xmm8         # xmm8 = (0.75 - Z_i) / 0.50

    leaq    .LLC_1_0(%rip), %r8
    movsd   (%r8), %xmm9
    minsd   %xmm9, %xmm8         # xmm8 = min(1.0, (0.75-Z_i)/0.50)

    maxsd   %xmm8, %xmm11        # xmm11 = max(a_i, min(1, ...)) = f_i
    jmp     .Lstore

.Lf_is_one:
    leaq    .LLC_1_0(%rip), %r8
    movsd   (%r8), %xmm11        # f_i = 1.0

.Lstore:
    # Store f_i to flat[i] using the saved index
    movl    24(%rsp), %eax       # eax = i
    movsd   %xmm11, (%r13, %rax, 8)

    # Increment loop counter
    addl    $1, %ecx
    cmpl    %r15d, %ecx
    jl      .Lloop

    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.Ldone:
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size ni_flattening, .-ni_flattening
