    .text
    .globl spark_cfldt
    .type spark_cfldt, @function
    .section .rodata
    .align 8
.Ldbl_max:
    .double 1.79769313486231570815e+308
.Lone:
    .double 1.0
.Labs_mask:
    .double 9223372036854775807   # 0x7FFFFFFFFFFFFFFF
    .text

spark_cfldt:
    # %rdi = n, %rsi = q, %rdx = dx, %rcx = cfl
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8
    pushq   %r9

    # Load dx
    movsd   (%rdx), %xmm0
    # Compute 1/dx
    movsd   .Lone(%rip), %xmm1
    divsd   %xmm0, %xmm1

    # Save cfl - we'll load it at the end from %rcx

    # Check n
    testq   %rdi, %rdi
    jle     .Lret_max

    # max_rate = 0.0
    xorpd   %xmm5, %xmm5

    movq    %rsi, %r14     # r14 = q
    xorq    %r12, %r12     # i = 0

.Lloop:
    # base = q + i*56
    imulq   $56, %r12, %r8   # r8 = i * 56
    addq    %r14, %r8         # r8 = &q[7*i]

    # Load values
    movsd   (%r8), %xmm2       # density
    movsd   8(%r8), %xmm3      # v_x
    movsd   32(%r8), %xmm4     # pressure
    movsd   40(%r8), %xmm6     # gamma

    # |v_x|
    andpd   .Labs_mask(%rip), %xmm3   # %xmm3 = |v_x|

    # sound = sqrt(gamma * pressure / density)
    mulsd   %xmm4, %xmm6     # gamma * pressure
    divsd   %xmm2, %xmm6     # (gamma*pressure)/density
    sqrtsd  %xmm6, %xmm6     # sound

    # rate_unscaled = |v_x| + sound
    addsd   %xmm6, %xmm3     # %xmm3 = |v_x| + sound

    # rate = rate_unscaled / dx  (equivalently * (1/dx))
    mulsd   %xmm1, %xmm3     # %xmm3 = rate

    # max_rate = max(max_rate, rate)
    maxsd   %xmm5, %xmm3
    movsd   %xmm3, %xmm5

    incq    %r12
    cmpq    %rdi, %r12
    jl      .Lloop

    # Check if max_rate == 0
    comisd  $0.0, %xmm5
    je      .Lret_max

    # result = cfl / max_rate
    movsd   (%rcx), %xmm0
    divsd   %xmm5, %xmm0

    popq    %r9
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.Lret_max:
    movsd   .Ldbl_max(%rip), %xmm0
    popq    %r9
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size spark_cfldt, .-spark_cfldt
