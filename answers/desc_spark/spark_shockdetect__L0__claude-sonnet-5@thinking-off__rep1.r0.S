# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
#
# Args (SysV):
#   rdi = n
#   rsi = q
#   xmm0 = tiny
#   rdx = shock
#
# Layout: Q(i,v) = q[7*(i+1)+v], G=1
# enum: DENS=0 VELX=1 VELY=2 VELZ=3 PRES=4 GAMC=5 RHOE=6

.text
.globl spark_shockdetect
.type spark_shockdetect, @function
spark_shockdetect:
    # Save args
    testq   %rdi, %rdi
    jle     .Ldone

    # We'll use:
    #   r8  = n
    #   r9  = q
    #   r10 = shock
    #   xmm15 = tiny (broadcast not needed, scalar)
    movq    %rdi, %r8
    movq    %rsi, %r9
    movq    %rdx, %r10
    movsd   %xmm0, %xmm15

    xorq    %rcx, %rcx          # i = 0

.Lloop:
    # compute base index for cell ii: 7*(ii+1)
    # i-1, i, i+1
    movq    %rcx, %rax
    decq    %rax                # ii = i-1
    movq    %rax, %r11
    incq    %r11                # ii+1
    leaq    (%r11,%r11,2), %r11 # 3*(ii+1)
    leaq    (%r11,%r11,1), %r11 # 6*(ii+1)
    addq    %r11, %r11
    # wait, need 7*(ii+1). Let's recompute cleanly below.

    # --- recompute indices properly ---
    # idx(ii) = 7*(ii+1) ; we need idx for ii = i-1, i, i+1
    movq    %rcx, %rax
    decq    %rax                 # i-1
    incq    %rax                 # (i-1)+1 = i
    imulq   $7, %rax, %r11        # idx for ii=i-1 : 7*i
    # idx for ii = i   : 7*(i+1)
    movq    %rcx, %rax
    incq    %rax
    imulq   $7, %rax, %r12
    # idx for ii = i+1 : 7*(i+2)
    movq    %rcx, %rax
    addq    $2, %rax
    imulq   $7, %rax, %r13

    # base pointers
    leaq    (%r9,%r11,8), %rax    # &Q(i-1,0)
    leaq    (%r9,%r12,8), %rbx    # &Q(i,0)
    leaq    (%r9,%r13,8), %rdx    # &Q(i+1,0)

    # DBL_MAX for minp, minc
    movq    $0x7FEFFFFFFFFFFFFF, %r14
    movq    %r14, %xmm1           # minp
    movq    %r14, %xmm2           # minc

    # loop over ii = -1,0,1 relative (cells at rax, rbx, rdx)
    # pointer array on stack
    subq    $24, %rsp
    movq    %rax, (%rsp)
    movq    %rbx, 8(%rsp)
    movq    %rdx, 16(%rsp)

    xorq    %rsi, %rsi
.Linner:
    movq    (%rsp,%rsi,8), %rdi   # pointer to Q(ii,0)

    movsd   32(%rdi), %xmm3       # PRES
    movsd   0(%rdi), %xmm4        # DENS
    movsd   40(%rdi), %xmm5       # GAMC

    # c = sqrt(gamc*pres / max(dens,tiny))
    movapd  %xmm4, %xmm6
    maxsd   %xmm15, %xmm6         # xmm6 = dens > tiny ? dens : tiny  (max handles tiny correctly: r>tiny?r:tiny == max(r,tiny) when not NaN)
    movapd  %xmm5, %xmm7
    mulsd   %xmm3, %xmm7          # gamc*pres
    divsd   %xmm6, %xmm7
    sqrtsd  %xmm7, %xmm7          # c

    minsd   %xmm3, %xmm1          # minp = min(minp, p)
    minsd   %xmm7, %xmm2          # minc = min(minc, c)

    incq    %rsi
    cmpq    $3, %rsi
    jl      .Linner

    addq    $24, %rsp

    # divv = 0.5*(Q(i+1,VELX) - Q(i-1,VELX))
    movsd   8(%rdx), %xmm3        # Q(i+1,VELX)
    movsd   8(%rax), %xmm4        # Q(i-1,VELX)
    subsd   %xmm4, %xmm3
    mulsd   .Lhalf(%rip), %xmm3   # divv

    # gradp = fabs(0.5*(Q(i+1,PRES)-Q(i-1,PRES)))
    movsd   32(%rdx), %xmm5
    movsd   32(%rax), %xmm6
    subsd   %xmm6, %xmm5
    mulsd   .Lhalf(%rip), %xmm5
    andpd   .Labsmask(%rip), %xmm5   # gradp = fabs(...)

    # cond1: gradp >= 0.5*minp
    movapd  %xmm1, %xmm6
    mulsd   .Lhalf(%rip), %xmm6      # 0.5*minp
    comisd  %xmm6, %xmm5             # gradp >= 0.5*minp ?
    setae   %r11b                    # cond1 in r11b (unsigned above-or-equal for comisd => >=)

    # cond2: -(0.1*minc) >= divv
    movapd  %xmm2, %xmm7
    mulsd   .Lpoint1(%rip), %xmm7    # 0.1*minc
    xorpd   .Lsignmask(%rip), %xmm7  # negate -> -(0.1*minc)
    comisd  %xmm3, %xmm7             # xmm7 >= divv ?
    setae   %r12b

    andb    %r12b, %r11b
    movzbl  %r11b, %eax
    movq    %rax, (%r10,%rcx,8)

    incq    %rcx
    cmpq    %r8, %rcx
    jl      .Lloop

.Ldone:
    ret

.size spark_shockdetect, .-spark_shockdetect

.section .rodata
.align 16
.Lhalf:
    .double 0.5
.align 16
.Lpoint1:
    .double 0.1
.align 16
.Labsmask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
.align 16
.Lsignmask:
    .quad 0x8000000000000000
    .quad 0x8000000000000000
