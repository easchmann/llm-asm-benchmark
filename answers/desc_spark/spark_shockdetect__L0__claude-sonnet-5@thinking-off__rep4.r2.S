    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function

# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
# rdi = n, rsi = q, xmm0 = tiny, rdx = shock
#
# Q(i,v) = q[7*(i+1)+v], indices DENS=0 VELX=1 VELY=2 VELZ=3 PRES=4 GAMC=5 RHOE=6

spark_shockdetect:
    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rdx, %r9          # shock pointer
    movsd   %xmm0, %xmm15      # tiny
    xorq    %rcx, %rcx         # i = 0

.Lloop:
    movsd   .Ldblmax(%rip), %xmm1   # minp
    movsd   .Ldblmax(%rip), %xmm2   # minc

    leaq    -1(%rcx), %r8      # ii = i-1
    movq    $3, %r10           # loop counter (3 iterations: ii, ii+1, ii+2)

.Linner:
    # compute base index for cell ii: addr = q + (ii+1)*56
    leaq    1(%r8), %rax
    imulq   $56, %rax, %rax
    addq    %rsi, %rax         # rax = &Q(ii,0)

    movsd   32(%rax), %xmm3    # PRES
    movsd   0(%rax), %xmm4     # DENS
    movsd   40(%rax), %xmm5    # GAMC

    # r = DENS > tiny ? DENS : tiny
    movapd  %xmm4, %xmm6
    maxsd   %xmm15, %xmm6      # DENS,tiny both > 0; max picks the larger, equiv when not NaN

    mulsd   %xmm3, %xmm5       # GAMC*PRES
    divsd   %xmm6, %xmm5       # /r
    sqrtsd  %xmm5, %xmm5       # c

    minsd   %xmm3, %xmm1       # minp = min(minp, p)
    minsd   %xmm5, %xmm2       # minc = min(minc, c)

    incq    %r8
    decq    %r10
    jnz     .Linner

    # Q(i+1,VELX), Q(i+1,PRES)
    leaq    1(%rcx), %rax      # i+1
    imulq   $56, %rax, %rax
    addq    %rsi, %rax         # &Q(i+1,0)
    movsd   8(%rax), %xmm3     # Q(i+1,VELX)
    movsd   32(%rax), %xmm4    # Q(i+1,PRES)

    # Q(i-1,VELX), Q(i-1,PRES)
    leaq    -1(%rcx), %rax     # i-1
    imulq   $56, %rax, %rax
    addq    %rsi, %rax         # &Q(i-1,0)
    movsd   8(%rax), %xmm5     # Q(i-1,VELX)
    movsd   32(%rax), %xmm6    # Q(i-1,PRES)

    subsd   %xmm5, %xmm3       # Q(i+1,VELX)-Q(i-1,VELX)
    mulsd   .Lhalf(%rip), %xmm3  # divv

    subsd   %xmm6, %xmm4       # Q(i+1,PRES)-Q(i-1,PRES)
    mulsd   .Lhalf(%rip), %xmm4  # gradp (signed)
    andpd   .Labsmask(%rip), %xmm4   # gradp = |gradp|

    # cond1: gradp >= 0.5*minp
    movapd  %xmm1, %xmm9
    mulsd   .Lhalf(%rip), %xmm9     # 0.5*minp
    xorl    %eax, %eax
    ucomisd %xmm9, %xmm4             # compare gradp(dst) vs 0.5*minp(src)
    setae   %al                      # al = (gradp >= 0.5*minp)

    # cond2: -(0.1*minc) >= divv  <=>  divv <= -(0.1*minc)
    movapd  %xmm2, %xmm10
    mulsd   .Ltenth(%rip), %xmm10   # 0.1*minc
    xorpd   .Lsignmask(%rip), %xmm10  # -(0.1*minc)
    xorl    %r11d, %r11d
    ucomisd %xmm3, %xmm10            # compare (-(0.1*minc))(dst) vs divv(src)
    setae   %r11b                    # r11b = (-(0.1*minc) >= divv)

    andl    %r11d, %eax
    movq    %rax, (%r9,%rcx,8)

    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret
    .size spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .align 16
.Ldblmax:
    .quad 0x7FEFFFFFFFFFFFFF
    .quad 0
.Lhalf:
    .quad 0x3FE0000000000000   # 0.5
    .quad 0
.Ltenth:
    .quad 0x3FB999999999999A   # 0.1
    .quad 0
.Labsmask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
.Lsignmask:
    .quad 0x8000000000000000
    .quad 0x8000000000000000
