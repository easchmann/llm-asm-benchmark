    .text
    .globl spark_cfldt
    .type spark_cfldt, @function

# double spark_cfldt(long n, const double *q, double dx, double cfl)
# System V AMD64 ABI:
#   rdi = n
#   rsi = q (pointer)
#   xmm0 = dx
#   xmm1 = cfl
#   return in xmm0

spark_cfldt:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp          # 32 bytes of local space

    # Save dx and cfl in local variables
    # rbp-8 = dx
    # rbp-16 = cfl
    movsd   %xmm0, -8(%rbp)    # save dx
    movsd   %xmm1, -16(%rbp)   # save cfl

    # inv = 1.0 / dx
    movsd   -8(%rbp), %xmm0    # dx
    # Load 1.0 into xmm1
    movq    $0x3ff0000000000000, %rax
    movq    %rax, %xmm1
    divsd   %xmm0, %xmm1        # xmm1 = 1.0 / dx
    # Keep inv in xmm3
    movsd   %xmm1, %xmm3        # xmm3 = inv

    # maxrate = 0.0
    xorpd   %xmm4, %xmm4        # xmm4 = maxrate = 0.0

    # cfl loaded into xmm5
    movsd   -16(%rbp), %xmm5    # xmm5 = cfl

    # Loop counter: i = 0
    xorl    %ebx, %ebx          # ebx = i

.loop_cond:
    cmpq    %rbx, %rdi
    jge     .loop_end

    # c = q + 7*i
    # 7*i as double count: multiply rbx by 7, then by 8 for byte offset
    movq    %rbx, %r12
    imulq   $56, %r12            # r12 = 56 * i (byte offset)
    leaq    (%rsi,%r12), %r12   # r12 = q + 56*i = c

    # Load values:
    # c[VELX] = c[1] = c + 8
    # c[GAMC] = c[5] = c + 40
    # c[PRES] = c[4] = c + 32
    # c[DENS] = c[0] = c + 0

    movsd   8(%r12), %xmm0      # u = c[VELX]
    movsd   40(%r12), %xmm1     # gamma
    movsd   32(%r12), %xmm2     # pres
    movsd   0(%r12), %xmm6      # dens

    # u = |u|: clear sign bit
    # Mask 0x7FFFFFFFFFFFFFFF
    movq    $0x7fffffffffffffff, %rax
    movq    %rax, %xmm15
    andpd   %xmm15, %xmm0       # xmm0 = |u|

    # sound_speed = sqrt(gamma * pres / dens)
    mulsd   %xmm2, %xmm1        # xmm1 = gamma * pres
    divsd   %xmm6, %xmm1        # xmm1 = gamma * pres / dens
    sqrtsd  %xmm1, %xmm1        # xmm1 = sqrt(gamma * pres / dens)

    # rate = (u + sound_speed) * inv
    addsd   %xmm1, %xmm0        # xmm0 = u + sound_speed
    mulsd   %xmm3, %xmm0        # xmm0 = rate

    # Compare: if rate > maxrate, then maxrate = rate
    # (since cfl > 0, rate * cfl > maxrate * cfl iff rate > maxrate)
    comisd  %xmm4, %xmm0
    ja      .update_max

.next_iter:
    incq    %rbx
    jmp     .loop_cond

.update_max:
    movsd   %xmm0, %xmm4        # maxrate = rate
    jmp     .next_iter

.loop_end:
    # Return: maxrate != 0.0 ? cfl / maxrate : DBL_MAX
    # Check if maxrate == 0.0
    xorpd   %xmm0, %xmm0
    comisd  %xmm0, %xmm4        # compare maxrate with 0.0
    jbe     .return_max          # if maxrate <= 0.0 (i.e., == 0.0), return DBL_MAX

    # If maxrate > 0: return cfl / maxrate
    movsd   -16(%rbp), %xmm0    # cfl
    divsd   %xmm4, %xmm0        # cfl / maxrate
    jmp     .return

.return_max:
    # Return DBL_MAX = 1.7976931348623157e+308
    # Bit pattern: 0x7FEFFFFFFFFFFFFF
    movq    $0x7fefffffffffffff, %rax
    movq    %rax, %xmm0

.return:
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size spark_cfldt, .-spark_cfldt
