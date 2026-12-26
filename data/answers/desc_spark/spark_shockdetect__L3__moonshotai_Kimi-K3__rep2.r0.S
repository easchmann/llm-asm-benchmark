/* call-id: 014903 */
    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function
spark_shockdetect:
    movsd   .LC_half(%rip), %xmm14          # 0.5
    movsd   .LC_mone_tenth(%rip), %xmm13    # -0.1
    movsd   .LC_absmask(%rip), %xmm15       # clear sign bit

    movq    %rsi, %r8                       # cell i-1 base: q + 56*i
    movq    %rdx, %r9                       # &shock[i]
    xorl    %ecx, %ecx                      # i = 0
    testq   %rdi, %rdi
    jle     .Ldone

.Lloop:
    movsd   32(%r8), %xmm1                  # p(i-1)
    movsd   88(%r8), %xmm2                  # p(i)
    movsd   144(%r8), %xmm3                 # p(i+1)

    movsd   %xmm1, %xmm4
    minsd   %xmm2, %xmm4
    minsd   %xmm3, %xmm4                    # min pressure

    movsd   %xmm3, %xmm5
    subsd   %xmm1, %xmm5                    # p(i+1) - p(i-1)
    andpd   %xmm15, %xmm5                   # abs(...)
    mulsd   %xmm14, %xmm5                   # 0.5 * abs pressure difference
    mulsd   %xmm14, %xmm4                   # 0.5 * min pressure

    comisd  %xmm4, %xmm5
    jb      .Lzero                          # pressure test failed

    # Sound-speed radicands: gamma * pressure / max(density, tiny)
    movsd   40(%r8), %xmm6
    mulsd   %xmm1, %xmm6
    movsd   0(%r8), %xmm7
    maxsd   %xmm0, %xmm7
    divsd   %xmm7, %xmm6                    # left radicand

    movsd   96(%r8), %xmm8
    mulsd   %xmm2, %xmm8
    movsd   56(%r8), %xmm9
    maxsd   %xmm0, %xmm9
    divsd   %xmm9, %xmm8                    # center radicand

    movsd   152(%r8), %xmm10
    mulsd   %xmm3, %xmm10
    movsd   112(%r8), %xmm11
    maxsd   %xmm0, %xmm11
    divsd   %xmm11, %xmm10                  # right radicand

    minsd   %xmm8, %xmm6
    minsd   %xmm10, %xmm6
    sqrtsd  %xmm6, %xmm6                    # smallest sound speed
    mulsd   %xmm13, %xmm6                   # -0.1 * smallest sound speed

    movsd   120(%r8), %xmm7                 # u(i+1)
    subsd   8(%r8), %xmm7                   # u(i+1) - u(i-1)
    mulsd   %xmm14, %xmm7                   # half x-velocity difference

    comisd  %xmm6, %xmm7
    ja      .Lzero                          # velocity test failed

    movl    $1, %eax
    jmp     .Lstore

.Lzero:
    xorl    %eax, %eax

.Lstore:
    movq    %rax, (%r9)
    addq    $56, %r8
    addq    $8, %r9
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Lloop

.Ldone:
    ret
    .size spark_shockdetect, .-spark_shockdetect

    .section .rodata.cst8,"aM",@progbits,8
    .p2align 3
.LC_half:
    .double 0.5
.LC_mone_tenth:
    .double -0.1
.LC_absmask:
    .quad 0x7fffffffffffffff

    .section .note.GNU-stack,"",@progbits
