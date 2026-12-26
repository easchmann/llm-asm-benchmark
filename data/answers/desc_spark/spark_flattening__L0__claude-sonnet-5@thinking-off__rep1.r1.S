# void spark_flattening(long n, const double *q, double *flat)
# rdi = n, rsi = q, rdx = flat
#
# Q(i, v) = q[7*((i)+3)+v]
# enum { DENS=0, VELX=1, VELY=2, VELZ=3, PRES=4, GAMC=5, RHOE=6 };

    .text
    .globl spark_flattening
    .type spark_flattening,@function

spark_flattening:
    # rdi = n, rsi = q, rdx = flat
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    movq    %rdi, %r15      # n
    movq    %rsi, %r14      # q
    movq    %rdx, %r13      # flat

    xorq    %r12, %r12      # i = 0

    movsd   .Lc_1e99(%rip), %xmm13     # 1e-99
    movsd   .Lc_1_0(%rip), %xmm14      # 1.0
    movsd   .Lc_0_0(%rip), %xmm15      # 0.0

.Lloop_i:
    cmpq    %r15, %r12
    jge     .Lend_loop

    movsd   %xmm14, %xmm12   # m = 1.0

    leaq    -1(%r12), %rbp   # ii = i-1
    movq    $3, %rbx         # counter: 3 iterations

.Lloop_ii:
    # compute addresses: Q(idx, v) address = r14 + 8*(7*(idx+3)+v)

    movq    %rbp, %rax
    addq    $1, %rax         # ii+1
    addq    $3, %rax         # +G
    imulq   $7, %rax, %rax
    addq    $4, %rax         # +PRES
    leaq    (%r14,%rax,8), %r8   # addr of Q(ii+1, PRES)

    movq    %rbp, %rax
    subq    $1, %rax         # ii-1
    addq    $3, %rax
    imulq   $7, %rax, %rax
    addq    $4, %rax
    leaq    (%r14,%rax,8), %r9   # addr of Q(ii-1, PRES)

    movq    %rbp, %rax
    addq    $2, %rax         # ii+2
    addq    $3, %rax
    imulq   $7, %rax, %rax
    addq    $4, %rax
    leaq    (%r14,%rax,8), %r10  # addr of Q(ii+2, PRES)

    movq    %rbp, %rax
    subq    $2, %rax         # ii-2
    addq    $3, %rax
    imulq   $7, %rax, %rax
    addq    $4, %rax
    leaq    (%r14,%rax,8), %r11  # addr of Q(ii-2, PRES)

    movq    %rbp, %rax
    addq    $3, %rax         # ii
    imulq   $7, %rax, %rax
    leaq    (%r14,%rax,8), %rdx # &Q(ii,0)

    # dp = Q(ii+1,PRES) - Q(ii-1,PRES)
    movsd   (%r8), %xmm0
    movsd   (%r9), %xmm1
    subsd   %xmm1, %xmm0     # xmm0 = dp

    # dp2 = Q(ii+2,PRES) - Q(ii-2,PRES)
    movsd   (%r10), %xmm1
    movsd   (%r11), %xmm2
    subsd   %xmm2, %xmm1     # xmm1 = dp2

    # ad = fabs(dp)
    movsd   %xmm0, %xmm3
    andpd   .Labsmask(%rip), %xmm3   # xmm3 = ad

    # ad2 = fabs(dp2)
    movsd   %xmm1, %xmm4
    andpd   .Labsmask(%rip), %xmm4   # xmm4 = ad2

    # ad2clamped = ad2 > 1e-99 ? ad2 : 1e-99  (ad2 >= 0 always, so maxsd works)
    movsd   %xmm4, %xmm5
    maxsd   %xmm13, %xmm5

    # beta = ad / ad2clamped
    movsd   %xmm3, %xmm6
    divsd   %xmm5, %xmm6     # xmm6 = beta

    # z = ad / (Q(ii,GAMC) * Q(ii,PRES))
    movsd   40(%rdx), %xmm7  # Q(ii,GAMC)  (offset 5*8=40)
    movsd   32(%rdx), %xmm8  # Q(ii,PRES)  (offset 4*8=32)
    mulsd   %xmm8, %xmm7     # xmm7 = GAMC*PRES
    movsd   %xmm3, %xmm9
    divsd   %xmm7, %xmm9     # xmm9 = z

    # f = (0.85 - beta)/(0.85-0.75) = (0.85-beta)/0.10
    movsd   .Lc_0_85(%rip), %xmm10
    subsd   %xmm6, %xmm10    # 0.85 - beta
    movsd   .Lc_0_10(%rip), %xmm11
    divsd   %xmm11, %xmm10   # f
    minsd   %xmm14, %xmm10   # f = min(f,1.0)
    maxsd   %xmm15, %xmm10   # f = max(f,0.0)

    # VELX comparison: Q(ii+1,VELX) < Q(ii-1,VELX)
    movq    %rbp, %rax
    addq    $1, %rax
    addq    $3, %rax
    imulq   $7, %rax, %rax
    addq    $1, %rax
    leaq    (%r14,%rax,8), %rax
    movsd   (%rax), %xmm0    # Q(ii+1,VELX)

    movq    %rbp, %rax
    subq    $1, %rax
    addq    $3, %rax
    imulq   $7, %rax, %rax
    addq    $1, %rax
    leaq    (%r14,%rax,8), %rax
    movsd   (%rax), %xmm1    # Q(ii-1,VELX)

    comisd  %xmm1, %xmm0     # compare xmm0 (ii+1) vs xmm1 (ii-1)
    jb      .Lvelx_less
    movsd   %xmm14, %xmm10
    jmp     .Lvelx_done

.Lvelx_less:
    # fz = (0.75 - z)/(0.75-0.25) = (0.75-z)/0.5
    movsd   .Lc_0_75(%rip), %xmm2
    subsd   %xmm9, %xmm2
    movsd   .Lc_0_50(%rip), %xmm3
    divsd   %xmm3, %xmm2     # fz
    minsd   %xmm14, %xmm2    # fz = min(fz,1.0)
    maxsd   %xmm10, %xmm2    # f = max(f, fz)
    movsd   %xmm2, %xmm10

.Lvelx_done:
    # m = min(m, f)
    minsd   %xmm10, %xmm12

    incq    %rbp
    decq    %rbx
    jnz     .Lloop_ii

    # store flat[i] = m
    movsd   %xmm12, (%r13,%r12,8)

    incq    %r12
    jmp     .Lloop_i

.Lend_loop:
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

.Ldone:
    ret

    .size spark_flattening, .-spark_flattening

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

    .align 8
.Lc_1e99:
    .double 1e-99
.Lc_1_0:
    .double 1.0
.Lc_0_0:
    .double 0.0
.Lc_0_85:
    .double 0.85
.Lc_0_75:
    .double 0.75
.Lc_0_25:
    .double 0.25
.Lc_0_10:
    .double 0.10
.Lc_0_50:
    .double 0.50
