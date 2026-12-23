.section .rodata
.align 16
abs_mask:
    .quad 0x7fffffffffffffff
dbl_max:
    .quad 0x7fefffffffffffff

.section .text
.globl spark_cfldt
.type spark_cfldt, @function
spark_cfldt:
    pushq   %rbx                    # save callee-saved register
    movq    %rdi, %rbx              # rbx = n (loop counter)
    vxorpd  %xmm2, %xmm2, %xmm2     # xmm2 = max_rate = 0.0
    # rsi = q (pointer to data)
    # xmm0 = dx
    # xmm1 = cfl

.loop:
    vmovsd  (%rsi), %xmm3           # density
    vmovsd  8(%rsi), %xmm4          # x-velocity
    vmovsd  32(%rsi), %xmm5         # pressure
    vmovsd  40(%rsi), %xmm6         # gamma

    vandpd  abs_mask(%rip), %xmm4, %xmm4   # |x-velocity|

    vmulsd  %xmm5, %xmm6, %xmm6     # gamma * pressure
    vdivsd  %xmm3, %xmm6, %xmm6     # (gamma * pressure) / density
    vsqrtsd %xmm6, %xmm6, %xmm6     # sound speed = sqrt(...)

    vaddsd  %xmm6, %xmm4, %xmm4     # |x-velocity| + sound speed
    vdivsd  %xmm0, %xmm4, %xmm4     # rate = (|vx| + c) / dx

    vmaxsd  %xmm4, %xmm2, %xmm2     # max_rate = max(max_rate, rate)

    addq    $56, %rsi               # advance to next cell (7 doubles = 56 bytes)
    decq    %rbx
    jne     .loop

    # After loop: check if max_rate == 0
    vxorpd  %xmm3, %xmm3, %xmm3     # xmm3 = 0.0
    vucomisd %xmm3, %xmm2
    je      .return_dbl_max

    vdivsd  %xmm2, %xmm1, %xmm0     # xmm0 = cfl / max_rate
    jmp     .return

.return_dbl_max:
    vmovsd  dbl_max(%rip), %xmm0    # return DBL_MAX

.return:
    popq    %rbx
    ret

.size spark_cfldt, .-spark_cfldt
