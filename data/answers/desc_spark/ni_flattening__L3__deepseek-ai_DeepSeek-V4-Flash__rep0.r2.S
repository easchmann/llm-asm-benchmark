.globl ni_flattening
.type ni_flattening, @function

.text

ni_flattening:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # arguments:
    # rdi = n
    # rsi = q
    # rdx = flat

    xorl %eax, %eax
    testq %rdi, %rdi
    jle .Lloop_end

.Lloop_start:
    # q layout: 7 doubles per cell, cell index -2..n+1
    # base for cell i-2: q + 7*i*8 = q + 56*i
    movq %rsi, %r8
    movq %rax, %rcx
    imulq $7, %rcx, %rcx        # 7*i
    leaq (%r8,%rcx,8), %rbx     # rbx = q + 56*i   (cell i-2 start)

    # cell i-1 : rbx + 56
    leaq 56(%rbx), %r10
    # cell i   : rbx + 112
    leaq 112(%rbx), %r14
    # cell i+1 : rbx + 168
    leaq 168(%rbx), %r12
    # cell i+2 : rbx + 224
    leaq 224(%rbx), %r13

    # Load pressures (offset 4)
    vmovsd 32(%r10), %xmm0      # p(i-1)
    vmovsd 32(%r12), %xmm1      # p(i+1)
    vsubsd %xmm0, %xmm1, %xmm0  # d = p(i+1) - p(i-1)
    vandpd .Labs_mask(%rip), %xmm0, %xmm1   # abs(d)

    # denominator = p(i+2) - p(i-2)
    vmovsd 32(%r13), %xmm2
    vmovsd 32(%rbx), %xmm3
    vsubsd %xmm3, %xmm2, %xmm2
    vandpd .Labs_mask(%rip), %xmm2, %xmm2
    vmovsd .Lconst_1e99_val(%rip), %xmm3
    vmaxsd %xmm3, %xmm2, %xmm2

    vdivsd %xmm2, %xmm1, %xmm1  # b = abs(d)/max(abs(denom),1e-99)

    # z = abs(d) / (gamma * p_i)
    vmovsd 40(%rbx), %xmm2      # gamma_i  (offset 5)
    vmovsd 32(%rbx), %xmm3      # p_i
    vmulsd %xmm2, %xmm3, %xmm2
    vdivsd %xmm2, %xmm1, %xmm3  # z = abs(d)/(gamma*p_i)

    # term1 = (0.85 - b)/0.10, clamp [0,1]
    vmovsd .Lconst_085_val(%rip), %xmm4
    vsubsd %xmm1, %xmm4, %xmm4
    vdivsd .Lconst_010_val(%rip), %xmm4, %xmm4
    vmaxsd .Lconst_zero_val(%rip), %xmm4, %xmm4
    vminss .Lconst_one_val(%rip), %xmm4, %xmm4

    # term2 = (0.75 - z)/0.50, clamp [0,1]
    vmovsd .Lconst_075_val(%rip), %xmm5
    vsubsd %xmm3, %xmm5, %xmm5
    vdivsd .Lconst_050_val(%rip), %xmm5, %xmm5
    vmaxsd .Lconst_zero_val(%rip), %xmm5, %xmm5
    vminss .Lconst_one_val(%rip), %xmm5, %xmm5

    vmaxsd %xmm5, %xmm4, %xmm6  # max(term1, term2)

    # check condition vx(i+1) < vx(i)
    vmovsd 8(%r12), %xmm7       # vx(i+1)
    vmovsd 8(%r14), %xmm8       # vx(i)
    vcomisd %xmm8, %xmm7
    jae .Lelse_flat_one

    # flat[i] = max(term1, term2) already in xmm6
    jmp .Lstore

.Lelse_flat_one:
    vmovsd .Lconst_one_val(%rip), %xmm6

.Lstore:
    vmovsd %xmm6, (%rdx,%rax,8)

    incq %rax
    cmpq %rdi, %rax
    jl .Lloop_start

.Lloop_end:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size ni_flattening, .-ni_flattening

.section .rodata
.align 32
.Lconst_one:
    .double 1.0
    .fill 3,8,0
.Lconst_zero:
    .fill 4,8,0
.Lconst_085:
    .double 0.85
    .fill 3,8,0
.Lconst_075:
    .double 0.75
    .fill 3,8,0
.Lconst_010:
    .double 0.10
    .fill 3,8,0
.Lconst_050:
    .double 0.50
    .fill 3,8,0
.Lconst_1e99:
    .double 1e-99
    .fill 3,8,0
.Labs_mask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
.Lconst_1e99_val:
    .double 1e-99
.Lconst_zero_val:
    .double 0.0
.Lconst_one_val:
    .double 1.0
.Lconst_085_val:
    .double 0.85
.Lconst_075_val:
    .double 0.75
.Lconst_010_val:
    .double 0.10
.Lconst_050_val:
    .double 0.50
