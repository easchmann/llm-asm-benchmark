# ni_flattening - compute flattening coefficients for n cells
# System V x86-64 calling convention:
#   rdi = n
#   rsi = q
#   rdx = flat

.text
.globl ni_flattening
.type ni_flattening, @function

ni_flattening:
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    movq  %rdi, %r12   # r12 = n
    movq  %rsi, %r13   # r13 = q
    movq  %rdx, %r14   # r14 = flat

    # Pointers to constants
    leaq  constants(%rip), %r15

    # Loop variable
    movq  $0, %rcx

.Lloop:
    cmpq  %rcx, %r12
    jge   .Ldone

    # Compute base address: q + 56*i
    movq  %rcx, %rax
    imulq $56, %rax
    addq  %r13, %rax       # rax = q + 56*i

    # Load values:
    # p(i-1) at offset 88
    movsd 88(%rax), %xmm0
    # p(i+1) at offset 200
    movsd 200(%rax), %xmm1
    # p(i-2) at offset 64
    movsd 64(%rax), %xmm2
    # p(i+2) at offset 256
    movsd 256(%rax), %xmm3
    # p(i) at offset 144
    movsd 144(%rax), %xmm4
    # gamma(i) at offset 152
    movsd 152(%rax), %xmm5
    # xvel(i) at offset 120
    movsd 120(%rax), %xmm6
    # xvel(i+1) at offset 176
    movsd 176(%rax), %xmm7

    # d = |p(i+1) - p(i-1)|
    movsd %xmm0, %xmm8
    subsd %xmm1, %xmm8
    comisd %xmm8, %xmm8
    jnl   .Ld_abs_ok
    # negate xmm8: xor with 0x8000000000000000
    xorpd %xmm12, %xmm12   # xmm12 = 0.0
    movsd .Lneg_mask(%rip), %xmm12  # load 0x8000000000000000
    xorpd %xmm12, %xmm8
.Ld_abs_ok:
    movsd %xmm8, %xmm12      # xmm12 = d

    # diff2 = |p(i+2) - p(i-2)|
    movsd %xmm2, %xmm9
    subsd %xmm3, %xmm9
    comisd %xmm9, %xmm9
    jnl   .Ldiff2_abs_ok
    # negate xmm9
    xorpd %xmm12, %xmm9
.Ldiff2_abs_ok:
    # xmm9 = diff2

    # min_diff = max(diff2, 1e-99)
    movsd 0(%r15), %xmm10
    comisd %xmm10, %xmm9
    jge   .Luse_diff2
    movsd %xmm10, %xmm11
    jmp   .Lmin_diff_done
.Luse_diff2:
    movsd %xmm9, %xmm11
.Lmin_diff_done:
    # xmm11 = min_diff

    # b = d / min_diff
    movsd %xmm12, %xmm8
    divsd %xmm11, %xmm8      # xmm8 = b

    # gamma_p = gamma * p(i)
    movsd %xmm5, %xmm10
    mulsd %xmm4, %xmm10      # xmm10 = gamma * p(i)

    # z = d / (gamma * p(i))
    movsd %xmm12, %xmm13
    divsd %xmm10, %xmm13     # xmm13 = z

    # Compare xvel(i+1) < xvel(i)
    comisd %xmm6, %xmm7
    jnl   .Lvel_not_less     # if xvel(i+1) >= xvel(i), result = 1

    # Then branch: compute flattening coefficient
    # a = clamp((0.85 - b) / 0.10, 0, 1)
    movsd 8(%r15), %xmm10    # 0.85
    subsd %xmm8, %xmm10      # xmm10 = 0.85 - b
    movsd 16(%r15), %xmm14   # 0.10
    divsd %xmm14, %xmm10     # xmm10 = (0.85-b)/0.10

    # Clamp to [0, 1]
    comisd 48(%r15), %xmm10  # compare with 0.0
    jl    .Lclamp_low
    jmp   .Lclamp_high
.Lclamp_low:
    movsd 48(%r15), %xmm10   # set to 0
.Lclamp_high:
    comisd 40(%r15), %xmm10  # compare with 1.0
    jle   .La_clamped
    movsd 40(%r15), %xmm10   # set to 1
.La_clamped:
    # xmm10 = a

    # b2 = min((0.75 - z) / 0.50, 1)
    movsd 24(%r15), %xmm14   # 0.75
    subsd %xmm13, %xmm14     # xmm14 = 0.75 - z
    movsd 32(%r15), %xmm15   # 0.50
    divsd %xmm15, %xmm14     # xmm14 = (0.75-z)/0.50

    # Cap at 1
    comisd 40(%r15), %xmm14
    jle   .Lb2_done
    movsd 40(%r15), %xmm14   # set to 1
.Lb2_done:
    # xmm14 = b2

    # result = max(a, b2)
    maxsd %xmm14, %xmm10     # xmm10 = max(a, b2)

    # Final cap at 1
    comisd 40(%r15), %xmm10
    jle   .Lresult_done
    movsd 40(%r15), %xmm10   # set to 1
.Lresult_done:
    # xmm10 = result

    # Store to flat[i]
    movq  %rcx, %rax
    imulq $8, %rax
    addq  %r14, %rax
    movsd %xmm10, (%rax)

    jmp   .Lnext

.Lvel_not_less:
    # result = 1.0
    movsd 40(%r15), %xmm10
    movq  %rcx, %rax
    imulq $8, %rax
    addq  %r14, %rax
    movsd %xmm10, (%rax)

.Lnext:
    incq  %rcx
    jmp   .Lloop

.Ldone:
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbp
    ret

.Lneg_mask:
    .double 0x8000000000000000

.section .rodata
.align 8
constants:
    .double 1e-99
    .double 0.85
    .double 0.10
    .double 0.75
    .double 0.50
    .double 1.0
    .double 0.0

.section .note.GNU-stack,"",@progbits
