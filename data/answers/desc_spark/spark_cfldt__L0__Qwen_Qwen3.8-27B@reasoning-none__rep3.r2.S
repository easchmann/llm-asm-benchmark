# spark_cfldt - compute CFL time step
# Arguments (System V ABI):
#   %rdi = n
#   %rsi = q
#   %xmm0 = dx
#   %xmm1 = cfl
# Return in %xmm0

.text
.globl spark_cfldt
.type spark_cfldt, @function

spark_cfldt:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Compute inv = 1.0 / dx
    movsd   %xmm0, %xmm2
    movsd   .LC0(%rip), %xmm3     # xmm3 = 1.0
    divsd   %xmm2, %xmm3           # xmm3 = inv = 1.0 / dx

    # maxrate = 0.0
    xorpd   %xmm4, %xmm4           # xmm4 = maxrate = 0.0

    # cfl is in xmm1, save it
    movapd  %xmm1, %xmm5           # xmm5 = cfl

    # i = 0
    movq    $0, %rcx               # rcx = i
    # r12 = n
    movq    %rdi, %r12

.loop:
    # Check if i >= n
    cmpq    %r12, %rcx
    jae     .done

    # c = q + 7*i*8 = q + 56*i
    # Use imul to compute 56*i
    movq    %rcx, %rax
    imulq   $56, %rax              # rax = 56 * i
    leaq    (%rsi, %rax), %r8      # r8 = q + 56*i

    # Load values:
    # c[VELX] = c[1] at offset 8
    # c[GAMC] = c[5] at offset 40
    # c[PRES] = c[4] at offset 32
    # c[DENS] = c[0] at offset 0

    movsd   8(%r8), %xmm6          # xmm6 = c[VELX]
    movsd   40(%r8), %xmm7         # xmm7 = c[GAMC] = gamma
    movsd   32(%r8), %xmm8         # xmm8 = c[PRES] = pressure
    movsd   0(%r8), %xmm9          # xmm9 = c[DENS] = density

    # u = abs(c[VELX])
    movapd  %xmm6, %xmm10
    andpd   .LC1(%rip), %xmm10     # xmm10 = abs(xmm6)

    # sound = sqrt(gamma * pres / dens)
    mulsd   %xmm8, %xmm7           # xmm7 = gamma * pres
    divsd   %xmm9, %xmm7           # xmm7 = gamma * pres / dens
    sqrtsd  %xmm7, %xmm7           # xmm7 = sound speed

    # rate = (u + sound) * inv
    addsd   %xmm7, %xmm10          # xmm10 = u + sound
    mulsd   %xmm3, %xmm10          # xmm10 = rate

    # Check if rate > maxrate (equivalent to rate*cfl > maxrate*cfl since cfl > 0)
    ucomisd %xmm4, %xmm10          # compare rate with maxrate
    ja      .update_maxrate
    jmp     .next

.update_maxrate:
    movapd  %xmm10, %xmm4          # maxrate = rate

.next:
    incq    %rcx
    jmp     .loop

.done:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

    # Return maxrate != 0.0 ? cfl / maxrate : DBL_MAX

    # Check if maxrate == 0.0
    xorpd   %xmm6, %xmm6           # xmm6 = 0.0
    ucomisd %xmm4, %xmm6           # compare 0.0 with maxrate
    # If maxrate == 0.0, ZF=1
    jz      .return_dbl_max        # If maxrate == 0.0, return DBL_MAX

    # Return cfl / maxrate
    divsd   %xmm4, %xmm5           # xmm5 = cfl / maxrate
    movapd  %xmm5, %xmm0           # return in xmm0
    ret

.return_dbl_max:
    # DBL_MAX = 0x7FEFFFFFFFFFFFFF
    movq    $0x7FEFFFFFFFFFFFFF, %r10
    movq    %r10, %xmm0
    ret

.size spark_cfldt, .-spark_cfldt

.section .rodata
.align 8
.LC0:
    .double 1.0                      # 1.0
.LC1:
    .quad 0x7FFFFFFFFFFFFFFF         # mask for absolute value

.section .note.GNU-stack,"",@progbits
