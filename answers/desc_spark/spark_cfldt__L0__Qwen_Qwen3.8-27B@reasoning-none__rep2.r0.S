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
    subq    $32, %rsp          # 32 bytes of local space, keep 16-byte alignment
                               # after 5 pushes: 5*8=40, +32=72. 72%16=8. 
                               # We need alignment. Original rsp was 16-aligned.
                               # After push rbp: 16-8=8 (not aligned)
                               # After 5 pushes: 8 - 40 = -32, mod 16 = 0. 
                               # Wait: each push subtracts 8. Start: rsp % 16 == 8 after first push.
                               # After 5 pushes total (including rbp): rsp % 16 == 8 - 5*8 mod 16 = 8 - 40 mod 16 = -32 mod 16 = 0.
                               # So rsp is 16-byte aligned before subq. After subq $32, still 16-byte aligned. Good.

    # Save dx and cfl in xmm registers we won't clobber, or on stack.
    # We need dx and cfl throughout. Let's save them on stack.
    movsd   %xmm0, 24(%rbp)    # save dx (but rbp+24 may overlap with pushed regs? 
                                # rbp points to saved rbp. 
                                # rbp+8 = saved rbx
                                # rbp+16 = saved r12
                                # rbp+24 = saved r13
                                # rbp+32 = saved r14
                                # rbp+40 = saved r15
                                # rbp+48 onwards = local space
                                # So use rbp+48, rbp+56 for dx and cfl.
    
    # Let me use different offsets. Local vars at negative offsets from rbp.
    # rbp-8, rbp-16, etc.
    movsd   %xmm0, -8(%rbp)    # save dx
    movsd   %xmm1, -16(%rbp)   # save cfl

    # inv = 1.0 / dx
    movsd   -8(%rbp), %xmm0     # dx
    movsd   $1.0, %xmm1
    divsd   %xmm0, %xmm1        # xmm1 = 1.0 / dx
    # Keep inv in xmm1, or save it. Let's save in a register.
    # I'll keep inv in xmm3 for now.
    movsd   %xmm1, %xmm3        # xmm3 = inv

    # maxrate = 0.0
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, %xmm4        # xmm4 = maxrate (keep in xmm4)

    # cfl is at -16(%rbp)
    # cfl is also needed. Let me load it into xmm5.
    movsd   -16(%rbp), %xmm5    # xmm5 = cfl

    # Loop counter: i = 0
    xorl    %ebx, %ebx          # ebx = i

.loop_cond:
    cmpq    %rbx, %rdi
    jge     .loop_end

    # c = q + 7*i
    # 7*i: multiply rbx by 7
    movq    %rbx, %r12
    imulq   $7, %r12
    # r12 = 7*i
    # c = q + 8 * (7*i) = q + 56*i  (since 7 doubles * 8 bytes = 56 bytes)
    # Actually, rsi + 56*i
    # Let's compute offset = 56 * i
    imulq   $56, %r12, %r12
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

    # u = |u|
    # We can use andpd with sign mask, or just check.
    # Let's use a trick: if u < 0, negate.
    # Or use: andpd with 0x7FFF... to clear sign bit. That gives absolute value.
    # 0x7FFFFFFFFFFFFFFF as double mask
    movq    $0x7fffffffffffffff, %r13
    movq    %r13, %xmm15
    andpd   %xmm15, %xmm0       # xmm0 = |u|

    # sound_speed = sqrt(gamma * pres / dens)
    # First: gamma * pres
    mulsd   %xmm2, %xmm1        # xmm1 = gamma * pres
    # Then: (gamma * pres) / dens
    divsd   %xmm6, %xmm1        # xmm1 = gamma * pres / dens
    # Then sqrt
    sqrtsd  %xmm1, %xmm1        # xmm1 = sqrt(gamma * pres / dens)

    # rate = (u + sound_speed) * inv
    addsd   %xmm1, %xmm0        # xmm0 = u + sound_speed
    mulsd   %xmm3, %xmm0        # xmm0 = rate (inv * (u + sound_speed))

    # Compare: if rate * cfl > maxrate * cfl, then maxrate = rate
    # Since cfl > 0, this is equivalent to: if rate > maxrate, then maxrate = rate
    # But the code says "if (rate * cfl > maxrate * cfl)". Since cfl > 0, same as rate > maxrate.
    # Let's just compare rate and maxrate directly.
    
    movsd   %xmm0, %xmm7        # xmm7 = rate
    # Compare xmm7 > xmm4 (maxrate)
    # Use ucomisd or comisd
    comisd  %xmm4, %xmm7
    ja      .update_max         # if rate > maxrate (unsigned jump after, i.e., not below or unordered)
    jmp     .next_iter

.update_max:
    movsd   %xmm0, %xmm4        # maxrate = rate

.next_iter:
    incq    %rbx
    jmp     .loop_cond

.loop_end:
    # Return: maxrate != 0.0 ? cfl / maxrate : DBL_MAX
    # Check if maxrate == 0
    comisd  %xmm4, %xmm4        # compare maxrate with itself, sets ZF if not NaN
    # Actually, to check if maxrate is zero, we can do:
    # xorpd with a temp, or just compare with zero.
    # Let me use:
    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm4        # compare maxrate with 0.0
    jbe     .return_max          # if maxrate <= 0.0 (which includes == 0.0 and NaN, but no NaN here)
                                  # Actually jbe jumps if maxrate <= 0 or unordered. Since maxrate >= 0, 
                                  # this jumps if maxrate == 0. Good.
    # If maxrate > 0: return cfl / maxrate
    movsd   -16(%rbp), %xmm0    # cfl
    divsd   %xmm4, %xmm0        # cfl / maxrate
    jmp     .return

.return_max:
    # Return DBL_MAX = 1.7976931348623157e+308
    # DBL_MAX as bits: 0x7FEFFFFFFFFFFFFF
    movq    $0x7fefffffffffffff, %r13
    movq    %r13, %xmm0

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
