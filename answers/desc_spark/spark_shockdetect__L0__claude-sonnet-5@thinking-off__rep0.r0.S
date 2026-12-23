# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
#
# rdi = n, rsi = q, xmm0 = tiny, rdx = shock
#
# Q(i, v) = q[7*(i+1)+v], double, G=1

.globl spark_shockdetect
.text
.p2align 4
spark_shockdetect:
    # Save args we need
    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rdx, %r8          # r8 = shock pointer
    movq    %rsi, %r9          # r9 = q pointer
    movq    %rdi, %r10         # r10 = n
    movsd   %xmm0, %xmm15      # xmm15 = tiny

    xorq    %rcx, %rcx         # rcx = i, loop counter

.Lloop:
    # compute base index for cell ii = i-1, i, i+1
    # addr(ii, v) = q + 8*(7*(ii+1)+v)

    movq    %rcx, %rax
    decq    %rax               # i-1
    incq    %rax               # i-1+1 = i  -> base for ii=i-1 is (i)*7
    # Let's just compute addresses directly using (ii+1)*7*8 offset from q.

    # ii = i-1 : idx = i*7
    movq    %rcx, %rax
    imulq   $7, %rax, %rax
    leaq    (%r9,%rax,8), %r11   # r11 = &Q(i-1, 0)

    # ii = i : idx = (i+1)*7
    movq    %rcx, %rax
    incq    %rax
    imulq   $7, %rax, %rax
    leaq    (%r9,%rax,8), %r12   # r12 = &Q(i, 0)

    # ii = i+1 : idx = (i+2)*7
    movq    %rcx, %rax
    addq    $2, %rax
    imulq   $7, %rax, %rax
    leaq    (%r9,%rax,8), %r13   # r13 = &Q(i+1, 0)

    # Compute minp, minc over ii = i-1, i, i+1
    # PRES offset = 4*8=32, DENS offset=0, GAMC offset=5*8=40

    movsd   32(%r11), %xmm1     # p0 = Q(i-1,PRES)
    movsd   32(%r12), %xmm2     # p1 = Q(i,PRES)
    movsd   32(%r13), %xmm3     # p2 = Q(i+1,PRES)

    # sound(ii) = sqrt(GAMC*PRES / max(DENS, tiny))
    # ii = i-1
    movsd   0(%r11), %xmm4      # dens
    maxsd   %xmm15, %xmm4       # max(dens, tiny)  -- maxsd(a,b) = max? need check semantics
    movsd   40(%r11), %xmm5     # gamc
    mulsd   %xmm1, %xmm5        # gamc*pres
    divsd   %xmm4, %xmm5
    sqrtsd  %xmm5, %xmm5        # c0

    movsd   0(%r12), %xmm6
    maxsd   %xmm15, %xmm6
    movsd   40(%r12), %xmm7
    mulsd   %xmm2, %xmm7
    divsd   %xmm6, %xmm7
    sqrtsd  %xmm7, %xmm7        # c1

    movsd   0(%r13), %xmm8
    maxsd   %xmm15, %xmm8
    movsd   40(%r13), %xmm9
    mulsd   %xmm3, %xmm9
    divsd   %xmm8, %xmm9
    sqrtsd  %xmm9, %xmm9        # c2

    # minp = min(p0,p1,p2)
    movsd   %xmm1, %xmm10
    minsd   %xmm2, %xmm10
    minsd   %xmm3, %xmm10       # xmm10 = minp

    # minc = min(c0,c1,c2)
    movsd   %xmm5, %xmm11
    minsd   %xmm7, %xmm11
    minsd   %xmm9, %xmm11       # xmm11 = minc

    # divv = 0.5*(Q(i+1,VELX) - Q(i-1,VELX))   VELX offset = 1*8=8
    movsd   8(%r13), %xmm12
    subsd   8(%r11), %xmm12
    mulsd   .Lhalf(%rip), %xmm12   # xmm12 = divv

    # gradp = fabs(0.5*(Q(i+1,PRES)-Q(i-1,PRES)))
    movsd   %xmm3, %xmm13
    subsd   %xmm1, %xmm13
    mulsd   .Lhalf(%rip), %xmm13
    andpd   .Labsmask(%rip), %xmm13   # xmm13 = gradp (abs)

    # cond1: gradp >= 0.5*minp
    movsd   %xmm10, %xmm14
    mulsd   .Lhalf(%rip), %xmm14   # 0.5*minp
    comisd  %xmm14, %xmm13         # compare gradp (xmm13) >= xmm14
    setae   %al                    # al = 1 if gradp >= 0.5*minp (unsigned-above-or-equal => for unordered false, that's fine)
    movzbl  %al, %eax

    # cond2: -(0.1*minc) >= divv  <=> divv <= -(0.1*minc)
    movsd   %xmm11, %xmm14
    mulsd   .Ltenth(%rip), %xmm14   # 0.1*minc
    xorpd   .Lsignmask(%rip), %xmm14  # negate -> -(0.1*minc)
    comisd  %xmm12, %xmm14          # compare xmm14 >= xmm12  i.e. -(0.1*minc) >= divv
    setae   %cl_tmp_dummy           # placeholder, replaced below

    jmp .Lcontinue_cond2

.Lcontinue_cond2:
    comisd  %xmm12, %xmm14
    setae   %dl
    movzbl  %dl, %edx

    andl    %edx, %eax
    movq    %rax, (%r8,%rcx,8)

    incq    %rcx
    cmpq    %r10, %rcx
    jl      .Lloop

.Ldone:
    ret

.section .rodata
.p2align 4
.Lhalf:
    .quad 0x3FE0000000000000   # 0.5
.p2align 4
.Ltenth:
    .quad 0x3FB999999999999A   # 0.1
.p2align 4
.Labsmask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
.p2align 4
.Lsignmask:
    .quad 0x8000000000000000
    .quad 0x8000000000000000
