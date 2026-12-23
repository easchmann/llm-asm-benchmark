# void spark_flattening(long n, const double *q, double *flat)
#
# rdi = n, rsi = q, rdx = flat
#
# Q(i,v) = q[7*(i+3)+v]   (double, i.e. byte offset = 8*(7*(i+3)+v))
#
# For each i in [0,n): m = min over ii in {i-1,i,i+1} of f(ii)
# computed per the reference C code, using scalar SSE2 double arithmetic.

    .text
    .globl spark_flattening
    .type spark_flattening, @function

spark_flattening:
    # Save callee-saved regs we use
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp

    # rdi = n, rsi = q, rdx = flat
    movq %rdi, %r15      # r15 = n
    movq %rsi, %r14      # r14 = q
    movq %rdx, %r13      # r13 = flat

    xorq %r12, %r12      # r12 = i, loop counter

    # constant 1e-99
    movsd .Lconst_eps(%rip), %xmm15
    # constant 1.0
    movsd .Lconst_one(%rip), %xmm14
    # constant 0.0
    pxor %xmm13, %xmm13
    # constant 0.85
    movsd .Lconst_085(%rip), %xmm12
    # constant 0.1 (0.85-0.75)
    movsd .Lconst_01(%rip), %xmm11
    # constant 0.75
    movsd .Lconst_075(%rip), %xmm10
    # constant 0.5 (0.75-0.25)
    movsd .Lconst_05(%rip), %xmm9

.Louter_loop:
    cmpq %r15, %r12
    jge .Louter_done

    # m = 1.0  -> keep in xmm8
    movsd %xmm14, %xmm8

    # ii from i-1 to i+1
    movq %r12, %rbx
    decq %rbx            # rbx = ii = i-1
    movq %rbx, %rbp
    addq $3, %rbp         # will use as counter bound... simpler: just loop 3 times incrementing ii

    movq $3, %rcx          # loop count

.Linner_loop:
    # rbx = ii
    # compute addresses: Q(idx, v) = q + 8*(7*(idx+3)+v)
    # We need:
    #  Q(ii+1, PRES), Q(ii-1, PRES) -> dp
    #  Q(ii+2, PRES), Q(ii-2, PRES) -> dp2
    #  Q(ii, GAMC), Q(ii, PRES)
    #  Q(ii+1, VELX), Q(ii-1, VELX)

    # PRES = 4, GAMC = 5, VELX = 1
    # base index for cell idx: 7*(idx+3)
    # Let's compute byte offset = 8*(7*(idx+3)+v) = 56*(idx+3) + 8*v

    leaq 3(%rbx), %rax     # idx+3 for ii
    imulq $56, %rax, %rax  # byte offset base for ii (v=0)
    # Q(ii, GAMC): offset + 8*5 = +40
    movsd 40(%r14,%rax), %xmm0   # gamc(ii)
    # Q(ii, PRES): offset + 8*4 = +32
    movsd 32(%r14,%rax), %xmm1   # pres(ii)

    # ii+1
    leaq 4(%rbx), %rax     # (ii+1)+3
    imulq $56, %rax, %rax
    movsd 32(%r14,%rax), %xmm2   # Q(ii+1,PRES)
    movsd 8(%r14,%rax), %xmm3    # Q(ii+1,VELX)

    # ii-1
    leaq 2(%rbx), %rax     # (ii-1)+3
    imulq $56, %rax, %rax
    movsd 32(%r14,%rax), %xmm4   # Q(ii-1,PRES)
    movsd 8(%r14,%rax), %xmm5    # Q(ii-1,VELX)

    # ii+2
    leaq 5(%rbx), %rax     # (ii+2)+3
    imulq $56, %rax, %rax
    movsd 32(%r14,%rax), %xmm6   # Q(ii+2,PRES)

    # ii-2
    leaq 1(%rbx), %rax     # (ii-2)+3
    imulq $56, %rax, %rax
    movsd 32(%r14,%rax), %xmm7   # Q(ii-2,PRES)

    # dp = Q(ii+1,PRES) - Q(ii-1,PRES)   xmm2 - xmm4
    subsd %xmm4, %xmm2            # xmm2 = dp
    # dp2 = Q(ii+2,PRES) - Q(ii-2,PRES)  xmm6 - xmm7
    subsd %xmm7, %xmm6            # xmm6 = dp2

    # ad = fabs(dp)
    movapd %xmm2, %xmm4            # reuse xmm4 for ad
    pxor %xmm2, %xmm2
    movsd .Lconst_signmask(%rip), %xmm2
    # Actually simpler: use andpd with abs mask
    # redo: compute ad using mask
    # xmm4 currently holds dp (we overwrote properly above? let's recompute cleanly)

    # NOTE: restart abs computation cleanly
    # At this point:
    #  xmm0 = gamc(ii)
    #  xmm1 = pres(ii)
    #  xmm3 = velx(ii+1)
    #  xmm5 = velx(ii-1)
    #  dp is in... we clobbered. Let's recompute dp/dp2 into fresh regs to be safe.

    # Recompute dp and dp2 freshly to avoid confusion (cheap, reloads not needed, values still in regs before clobber)
    # Since we already clobbered xmm2/xmm6/xmm4, redo using saved sources - but xmm4/xmm7 for ii-1/ii-2 pres got overwritten.
    # To keep this robust, reload from memory using same address regs - but address regs leaq done already with rax reused.
    # Simplify: recompute all addresses again (cost is fine, correctness first).

    leaq 4(%rbx), %rax
    imulq $56, %rax, %rax
    movsd 32(%r14,%rax), %xmm2   # Q(ii+1,PRES)

    leaq 2(%rbx), %rax
    imulq $56, %rax, %rax
    movsd 32(%r14,%rax), %xmm4   # Q(ii-1,PRES)

    leaq 5(%rbx), %rax
    imulq $56, %rax, %rax
    movsd 32(%r14,%rax), %xmm6   # Q(ii+2,PRES)

    leaq 1(%rbx), %rax
    imulq $56, %rax, %rax
    movsd 32(%r14,%rax), %xmm7   # Q(ii-2,PRES)

    movapd %xmm2, %xmm2
    subsd %xmm4, %xmm2            # dp = Q(ii+1,PRES)-Q(ii-1,PRES)  in xmm2
    subsd %xmm7, %xmm6            # dp2 in xmm6

    movsd .Lconst_absmask(%rip), %xmm4
    movapd %xmm2, %xmm7            # ad (will mask)
    andpd %xmm4, %xmm7             # ad = fabs(dp)   xmm7
    movapd %xmm6, %xmm2            # dp2 copy
    andpd %xmm4, %xmm2             # ad2 = fabs(dp2) xmm2

    # ad2 = max(ad2, 1e-99)
    maxsd %xmm15, %xmm2            # xmm2 = ad2_clamped

    # beta = ad / ad2_clamped
    movapd %xmm7, %xmm6             # xmm6 = ad (save copy for z calc)
    divsd %xmm2, %xmm7              # xmm7 = beta

    # z = ad / (gamc(ii) * pres(ii))
    movapd %xmm0, %xmm2             # gamc
    mulsd %xmm1, %xmm2              # gamc*pres
    movapd %xmm6, %xmm4              # ad copy
    divsd %xmm2, %xmm4              # z = ad/(gamc*pres)  -> xmm4

    # f = (0.85 - beta)/0.1
    movapd %xmm12, %xmm1             # 0.85
    subsd %xmm7, %xmm1               # 0.85 - beta
    divsd %xmm11, %xmm1              # f
    minsd %xmm14, %xmm1              # f = min(f,1.0)
    maxsd %xmm13, %xmm1              # f = max(f,0.0)

    # compare velx(ii+1) < velx(ii-1)  -> xmm3 < xmm5
    comisd %xmm5, %xmm3
    jae .Lelse_branch

    # fz = (0.75 - z)/0.5
    movapd %xmm10, %xmm6             # 0.75
    subsd %xmm4, %xmm6               # 0.75 - z
    divsd %xmm9, %xmm6               # fz
    minsd %xmm14, %xmm6              # fz = min(fz,1.0)
    maxsd %xmm6, %xmm1                # f = max(f, fz)
    jmp .Lafter_branch

.Lelse_branch:
    movsd %xmm14, %xmm1               # f = 1.0

.Lafter_branch:
    minsd %xmm1, %xmm8                 # m = min(m, f)

    incq %rbx
    decq %rcx
    jnz .Linner_loop

    # store flat[i] = m
    movsd %xmm8, (%r13,%r12,8)

    incq %r12
    jmp .Louter_loop

.Louter_done:
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size spark_flattening, .-spark_flattening

    .section .rodata
    .align 16
.Lconst_eps:
    .double 1e-99
    .align 16
.Lconst_one:
    .double 1.0
    .align 16
.Lconst_085:
    .double 0.85
    .align 16
.Lconst_01:
    .double 0.1
    .align 16
.Lconst_075:
    .double 0.75
    .align 16
.Lconst_05:
    .double 0.5
    .align 16
.Lconst_signmask:
    .quad 0x8000000000000000
    .quad 0
    .align 16
.Lconst_absmask:
    .quad 0x7fffffffffffffff
    .quad 0
