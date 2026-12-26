.text
.globl ni_flattening
.type ni_flattening, @function

ni_flattening:
    pushq   %r12
    pushq   %r13
    pushq   %r14

    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rdi, %r12          # n
    movq    %rsi, %r13          # q
    movq    %rdx, %r14          # flat
    xorq    %rcx, %rcx          # loop index i

    vmovsd  .LC_0_85(%rip), %xmm8
    vmovsd  .LC_0_10(%rip), %xmm9
    vmovsd  .LC_0_75(%rip), %xmm10
    vmovsd  .LC_0_50(%rip), %xmm11
    vmovsd  .LC_eps(%rip), %xmm12
    vmovsd  .LC_one(%rip), %xmm13
    vmovsd  .LC_zero(%rip), %xmm14

.Lloop:
    movq    %rcx, %rax
    addq    $2, %rax
    imulq   $56, %rax, %rax     # byte offset of cell i within q

    leaq    56(%rax), %r8       # offset cell i+1
    leaq    -56(%rax), %r9      # offset cell i-1
    leaq    112(%rax), %r10     # offset cell i+2
    leaq    -112(%rax), %r11    # offset cell i-2

    vmovsd  32(%r13,%r8), %xmm0   # p[i+1]
    vmovsd  32(%r13,%r9), %xmm1   # p[i-1]
    vsubsd  %xmm1, %xmm0, %xmm2
    vandpd  .LC_absmask(%rip), %xmm2, %xmm2   # d

    vmovsd  32(%r13,%r10), %xmm3   # p[i+2]
    vmovsd  32(%r13,%r11), %xmm4   # p[i-2]
    vsubsd  %xmm4, %xmm3, %xmm5
    vandpd  .LC_absmask(%rip), %xmm5, %xmm5

    vmaxsd  %xmm12, %xmm5, %xmm5
    vdivsd  %xmm5, %xmm2, %xmm6    # b

    vmovsd  40(%r13,%rax), %xmm7   # gamma[i]
    vmovsd  32(%r13,%rax), %xmm15  # p[i]
    vmulsd  %xmm15, %xmm7, %xmm7
    vdivsd  %xmm7, %xmm2, %xmm7    # z

    vmovsd  8(%r13,%r8), %xmm0     # vx[i+1]
    vmovsd  8(%r13,%rax), %xmm1    # vx[i]
    vcomisd %xmm1, %xmm0
    jae     .Lelse

    vsubsd  %xmm6, %xmm8, %xmm2
    vdivsd  %xmm9, %xmm2, %xmm2
    vmaxsd  %xmm14, %xmm2, %xmm2
    vminsd  %xmm13, %xmm2, %xmm2

    vsubsd  %xmm7, %xmm10, %xmm3
    vdivsd  %xmm11, %xmm3, %xmm3
    vminsd  %xmm13, %xmm3, %xmm3

    vmaxsd  %xmm3, %xmm2, %xmm2
    vminsd  %xmm13, %xmm2, %xmm2

    vmovsd  %xmm2, (%r14,%rcx,8)
    jmp     .Lnext

.Lelse:
    vmovsd  %xmm13, (%r14,%rcx,8)

.Lnext:
    incq    %rcx
    cmpq    %r12, %rcx
    jl      .Lloop

.Ldone:
    popq    %r14
    popq    %r13
    popq    %r12
    ret

.section .rodata
.align 16
.LC_absmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.align 8
.LC_0_85:
    .double 0.85
.LC_0_10:
    .double 0.10
.LC_0_75:
    .double 0.75
.LC_0_50:
    .double 0.50
.LC_eps:
    .double 1e-99
.LC_one:
    .double 1.0
.LC_zero:
    .double 0.0
