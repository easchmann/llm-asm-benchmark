    .text
    .globl spark_cfldt
    .type spark_cfldt, @function

spark_cfldt:
    push    %rbp
    mov     %rsp, %rbp

    # Save cfl in xmm8 (non-volatile)
    vmovapd %xmm1, %xmm8

    # Initialize max_rate = 0.0 in xmm9
    vxorpd  %xmm9, %xmm9, %xmm9

    # Broadcast dx to all lanes? We'll keep in xmm10
    vmovsd  %xmm0, %xmm10, %xmm10

    xor     %rax, %rax
.Lloop:
    cmp     %rdi, %rax
    jge     .Ldone

    # rcx = 7*i
    mov     %rax, %rcx
    imul    $7, %rcx, %rcx
    lea     (%rsi, %rcx, 8), %r8     # q + 7*i doubles

    # Load density, velocity, pressure, gamma
    vmovsd  (%r8), %xmm0             # density
    vmovsd  8(%r8), %xmm1            # x-velocity
    vmovsd  32(%r8), %xmm2           # pressure
    vmovsd  40(%r8), %xmm3           # gamma

    # sound = sqrt(gamma * pressure / density)
    vmulsd  %xmm3, %xmm2, %xmm4      # gamma * pressure
    vdivsd  %xmm0, %xmm4, %xmm4      # / density
    vsqrtsd %xmm4, %xmm4, %xmm4      # sound

    # abs(x-velocity)
    vandpd  .Labs_mask(%rip), %xmm1, %xmm1

    # rate = (|x-vel| + sound) / dx
    vaddsd  %xmm1, %xmm4, %xmm4
    vdivsd  %xmm10, %xmm4, %xmm4

    # Update max
    maxsd   %xmm4, %xmm9

    inc     %rax
    jmp     .Lloop

.Ldone:
    # Check if max_rate == 0
    vxorpd  %xmm0, %xmm0, %xmm0
    vucomisd %xmm0, %xmm9
    je      .Lzero

    # result = cfl / max_rate
    vmovsd  %xmm8, %xmm0, %xmm0      # cfl
    vdivsd  %xmm9, %xmm0, %xmm0
    pop     %rbp
    ret

.Lzero:
    mov     $0x7FEFFFFFFFFFFFFF, %rax
    movq    %rax, %xmm0
    pop     %rbp
    ret

    .section .rodata
.Labs_mask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x0000000000000000
