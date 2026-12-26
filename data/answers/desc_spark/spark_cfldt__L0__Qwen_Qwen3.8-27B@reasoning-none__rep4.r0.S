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

    # Save dx and cfl to memory (callee-saved xmm not needed for args, but let's keep them in regs)
    # rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl

    # We'll use:
    #   %r12 = n
    #   %r13 = q pointer (will be advanced)
    #   %r14 = loop index or just use r12 as counter
    #   %r15 = spare
    #   xmm0 = dx (keep), but we need inv = 1.0/dx
    #   Let's move dx to xmm4 for inv computation, keep cfl in xmm5
    
    movapd  %xmm0, %xmm4   # xmm4 = dx
    movapd  %xmm1, %xmm5   # xmm5 = cfl
    movq    %rdi, %r12     # r12 = n
    movq    %rsi, %r13     # r13 = q pointer

    # Compute inv = 1.0 / dx
    # Load 1.0
    movsd   (.Lone - .Lspark_cfldt)(%rip), %xmm6
    divsd   %xmm4, %xmm6    # xmm6 = 1.0/dx = inv

    # Initialize maxrate = 0.0 in xmm7
    xorpd   %xmm7, %xmm7

    # We need a zero constant for comparisons
    # We'll use xmm7 = 0.0 (maxrate starts at 0)

    # Loop:
    # For each cell i:
    #   c = q + 7*i
    #   u = abs(c[VELX])  where VELX=1
    #   sound_speed = sqrt(c[GAMC] * c[PRES] / c[DENS])  where GAMC=5, PRES=4, DENS=0
    #   rate = (u + sound_speed) * inv
    #   if (rate * cfl > maxrate * cfl) maxrate = rate
    #   Note: since cfl > 0, rate*cfl > maxrate*cfl iff rate > maxrate

    # We can simplify: just compare rate > maxrate directly since cfl > 0.

.Lloop:
    # Check if done: if r12 == 0, break
    testq   %r12, %r12
    je      .Lend

    # Load c[DENS] = q[7*i+0]
    movsd   0*8(%r13), %xmm8       # xmm8 = density
    # Load c[VELX] = q[7*i+1]
    movsd   1*8(%r13), %xmm9       # xmm9 = velx
    # Load c[PRES] = q[7*i+4]
    movsd   4*8(%r13), %xmm10      # xmm10 = pressure
    # Load c[GAMC] = q[7*i+5]
    movsd   5*8(%r13), %xmm11      # xmm11 = gamma

    # u = abs(velx): use andpd with 0x7FFFFFFF7FFFFFFF or just compare
    # Easier: andpd with sign mask
    # Load sign mask for double (clear sign bit)
    # We can use: andpd with a vector that has 0x7FFFFFFFFFFFFFFF in both lanes
    # Let's load it from a constant
    andpd   (.Lsignmask - .Lspark_cfldt)(%rip), %xmm9   # xmm9 = abs(velx)

    # Compute gamma * pres
    mulsd   %xmm10, %xmm11         # xmm11 = gamma * pres

    # Divide by density: (gamma * pres) / dens
    divsd   %xmm8, %xmm11          # xmm11 = gamma*pres/dens

    # sqrt
    sqrtsd  %xmm11, %xmm11         # xmm11 = sqrt(gamma*pres/dens) = sound speed

    # rate = (u + sound_speed) * inv
    addsd   %xmm11, %xmm9          # xmm9 = u + sound_speed
    mulsd   %xmm6, %xmm9           # xmm9 = rate (since xmm6 = inv)

    # Compare rate > maxrate: compare xmm9 with xmm7
    # maxrate is in xmm7
    comisd  %xmm7, %xmm9           # set flags: if xmm9 > xmm7, CF=0 and ZF=0; if equal, ZF=1; if less, CF=1
    # We want: if xmm9 > xmm7 (strictly), then maxrate = rate
    # comisd: CF=1 if xmm9 < xmm7, CF=0 if xmm9 >= xmm7
    # ZF=1 if equal
    # So we want to branch if xmm9 > xmm7, which is CF=0 and ZF=0
    jbe     .Lskip_update           # if xmm9 <= xmm7, skip
    movapd  %xmm9, %xmm7           # maxrate = rate
.Lskip_update:

    # Advance pointer by 7*8 = 56 bytes
    addq    $56, %r13
    decq    %r12
    jmp     .Lloop

.Lend:
    # Now determine return value:
    # if maxrate != 0.0: return cfl / maxrate
    # else: return DBL_MAX

    # Check if maxrate == 0.0
    comisd  %xmm7, %xmm7
    # If equal, ZF=1
    je      .Lreturn_max

    # Return cfl / maxrate: xmm5 / xmm7
    divsd   %xmm7, %xmm5           # xmm5 = cfl / maxrate
    movapd  %xmm5, %xmm0
    jmp     .Ldone

.Lreturn_max:
    # Return DBL_MAX = 1.797693134862315708145274237317043567980705675258449965989174768031572607807986208e+308
    # That is 0x7FEFFFFFFFFFFFFF
    movq    .Ldbl_max - .Lspark_cfldt(%rip), %xmm0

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
