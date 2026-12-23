# x86-64, System V ABI
# double spark_cfldt(long n, const double *q, double dx, double cfl)
#   rdi = n
#   rsi = q (pointer to array of 7 doubles per cell)
#   xmm0 = dx
#   xmm1 = cfl
# return value in xmm0

.text
.globl spark_cfldt
.type spark_cfldt, @function

spark_cfldt:
    # Save callee-saved registers we will use
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsp, %rbp

    # rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl

    # Save registers
    movq    %rdi, %r12     # r12 = n
    movq    %rsi, %r13     # r13 = q pointer

    # Move dx and cfl to callee-saved xmm registers
    movapd  %xmm0, %xmm14  # xmm14 = dx
    movapd  %xmm1, %xmm15  # xmm15 = cfl

    # Compute inv = 1.0 / dx
    # Load 1.0 from constant
    movsd   .Lone - spark_cfldt(%rip), %xmm0
    divsd   %xmm14, %xmm0    # xmm0 = 1.0/dx = inv

    # Initialize maxrate = 0.0 in xmm1
    xorpd   %xmm1, %xmm1

.Lloop:
    # Check if done: if r12 == 0, break
    testq   %r12, %r12
    je      .Lend

    # Load c[DENS] = q[7*i+0]
    movsd   0*8(%r13), %xmm2       # xmm2 = density
    # Load c[VELX] = q[7*i+1]
    movsd   1*8(%r13), %xmm3       # xmm3 = velx
    # Load c[PRES] = q[7*i+4]
    movsd   4*8(%r13), %xmm4       # xmm4 = pressure
    # Load c[GAMC] = q[7*i+5]
    movsd   5*8(%r13), %xmm5       # xmm5 = gamma

    # u = abs(velx): use andpd with sign mask
    andpd   .Lsignmask - spark_cfldt(%rip), %xmm3   # xmm3 = abs(velx)

    # Compute gamma * pres
    mulsd   %xmm4, %xmm5         # xmm5 = gamma * pres

    # Divide by density: (gamma * pres) / dens
    divsd   %xmm2, %xmm5         # xmm5 = gamma*pres/dens

    # sqrt
    sqrtsd  %xmm5, %xmm5         # xmm5 = sqrt(gamma*pres/dens) = sound speed

    # rate = (u + sound_speed) * inv
    addsd   %xmm5, %xmm3         # xmm3 = u + sound_speed
    mulsd   %xmm0, %xmm3         # xmm3 = rate (since xmm0 = inv)

    # Compare rate > maxrate: compare xmm3 with xmm1
    # maxrate is in xmm1
    comisd  %xmm1, %xmm3
    # If xmm3 > xmm1, CF=0 and ZF=0
    jbe     .Lskip_update        # if xmm3 <= xmm1, skip
    movapd  %xmm3, %xmm1         # maxrate = rate
.Lskip_update:

    # Advance pointer by 7*8 = 56 bytes
    addq    $56, %r13
    decq    %r12
    jmp     .Lloop

.Lend:
    # Now determine return value:
    # if maxrate != 0.0: return cfl / maxrate
    # else: return DBL_MAX

    # Check if maxrate == 0.0 (maxrate is in xmm1)
    ucomisd %xmm1, %xmm1
    # If equal, ZF=1
    je      .Lreturn_max

    # Return cfl / maxrate: xmm15 / xmm1
    divsd   %xmm1, %xmm15        # xmm15 = cfl / maxrate
    movapd  %xmm15, %xmm0
    jmp     .Ldone

.Lreturn_max:
    # Return DBL_MAX = 1.797693134862315708145274237317043567980705675258449965989174768031572607807986208e+308
    # That is 0x7FEFFFFFFFFFFFFF
    movq    .Ldbl_max - spark_cfldt(%rip), %xmm0

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

.size spark_cfldt, .-spark_cfldt

.section .rodata
.align 8
.Lone:
    .quad   0x3FF0000000000000     # 1.0
.align 8
.Lsignmask:
    .quad   0x7FFFFFFFFFFFFFFF
    .quad   0x7FFFFFFFFFFFFFFF
.align 8
.Ldbl_max:
    .quad   0x7FEFFFFFFFFFFFFF

.section .note.GNU-stack, ""
