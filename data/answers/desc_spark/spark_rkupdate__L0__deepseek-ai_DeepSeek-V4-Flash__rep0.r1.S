    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

spark_rkupdate:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    divsd  %xmm1, %xmm0          # r = dt/dx
    movsd  %xmm0, %xmm14
    movsd  %xmm5, %xmm12         # smalldens
    movsd  %xmm6, %xmm13         # smalle
    movapd %xmm2, %xmm15         # c1
    movapd %xmm3, %xmm11         # c2
    movapd %xmm4, %xmm10         # c3

    xor    %rax, %rax
.Lloop:
    cmp    %rdi, %rax
    jge    .Ldone

    # pointers
    imul   $48, %rax, %r8
    lea    (%rsi,%r8), %r9       # a
    lea    (%rdx,%r8), %r10      # b
    imul   $40, %rax, %rbx
    lea    (%rcx,%rbx), %r11     # fl
    lea    40(%r11), %r12        # fr

    sub    $160, %rsp

    # u0
    movsd  0(%r9), %xmm0
    movsd  %xmm0, 0(%rsp)
    movsd  0(%r9), %xmm0
    mulsd  8(%r9), %xmm0
    movsd  %xmm0, 8(%rsp)
    movsd  0(%r9), %xmm0
    mulsd  16(%r9), %xmm0
    movsd  %xmm0, 16(%rsp)
    movsd  0(%r9), %xmm0
    mulsd  24(%r9), %xmm0
    movsd  %xmm0, 24(%rsp)
    movsd  0(%r9), %xmm0
    mulsd  32(%r9), %xmm0
    movsd  %xmm0, 32(%rsp)

    # us
    movsd  0(%r10), %xmm0
    movsd  %xmm0, 40(%rsp)
    movsd  0(%r10), %xmm0
    mulsd  8(%r10), %xmm0
    movsd  %xmm0, 48(%rsp)
    movsd  0(%r10), %xmm0
    mulsd  16(%r10), %xmm0
    movsd  %xmm0, 56(%rsp)
    movsd  0(%r10), %xmm0
    mulsd  24(%r10), %xmm0
    movsd  %xmm0, 64(%rsp)
    movsd  0(%r10), %xmm0
    mulsd  32(%r10), %xmm0
    movsd  %xmm0, 72(%rsp)

    # u[v]
    xor    %r13, %r13
.Lvloop:
    cmp    $5, %r13
    jge    .Lvloop_done

    movsd  (%rsp,%r13,8), %xmm0
    mulsd  %xmm15, %xmm0
    movsd  40(%rsp,%r13,8), %xmm1
    mulsd  %xmm11, %xmm1
    addsd  %xmm1, %xmm0

    movsd  (%r12,%r13,8), %xmm7
    movsd  (%r11,%r13,8), %xmm8
    subsd  %xmm8, %xmm7
    mulsd  %xmm14, %xmm7
    xorps  %xmm9, %xmm9
    subsd  %xmm7, %xmm9
    mulsd  %xmm10, %xmm9
    addsd  %xmm0, %xmm9

    movsd  %xmm9, 80(%rsp,%r13,8)
    inc    %r13
    jmp    .Lvloop
.Lvloop_done:

    # rho = max(u0, smalldens)
    movsd  80(%rsp), %xmm0
    comisd %xmm12, %xmm0
    jbe    .Lsmalldens
    movsd  %xmm0, %xmm1
    jmp    .Lrho_ok
.Lsmalldens:
    movsd  %xmm12, %xmm1
.Lrho_ok:

    # vx
    movsd  88(%rsp), %xmm0
    divsd  %xmm1, %xmm0
    movsd  %xmm0, 112(%rsp)

    # vy
    movsd  96(%rsp), %xmm0
    divsd  %xmm1, %xmm0
    movsd  %xmm0, 120(%rsp)

    # vz
    movsd  104(%rsp), %xmm0
    divsd  %xmm1, %xmm0
    movsd  %xmm0, 128(%rsp)

    # e = max(smalle, u[4]/rho)
    movsd  112(%rsp), %xmm0       # u[4]? careful: u array is 80..112, so u[4] is at 80+32=112.
    divsd  %xmm1, %xmm0
    comisd %xmm13, %xmm0
    ja     .Le_ok
    movsd  %xmm13, %xmm0
.Le_ok:
    movsd  %xmm0, 136(%rsp)       # store e

    # ei = e - 0.5*(vx^2+vy^2+vz^2)
    movsd  112(%rsp), %xmm2       # vx
    mulsd  %xmm2, %xmm2
    movsd  120(%rsp), %xmm3
    mulsd  %xmm3, %xmm3
    addsd  %xmm2, %xmm3
    movsd  128(%rsp), %xmm2
    mulsd  %xmm2, %xmm2
    addsd  %xmm2, %xmm3
    mulsd  .Lhalf(%rip), %xmm3
    movsd  136(%rsp), %xmm0
    subsd  %xmm3, %xmm0
    comisd %xmm13, %xmm0
    ja     .Lei_ok
    movsd  %xmm13, %xmm0
.Lei_ok:

    # store to b
    movsd  %xmm1, 0(%r10)
    movsd  112(%rsp), %xmm2
    movsd  %xmm2, 8(%r10)
    movsd  120(%rsp), %xmm2
    movsd  %xmm2, 16(%r10)
    movsd  128(%rsp), %xmm2
    movsd  %xmm2, 24(%r10)
    movsd  136(%rsp), %xmm2
    movsd  %xmm2, 32(%r10)
    movsd  %xmm0, 40(%r10)

    add    $160, %rsp
    inc    %rax
    jmp    .Lloop

.Ldone:
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret

.section .rodata
.Lhalf:
    .double 0.5
