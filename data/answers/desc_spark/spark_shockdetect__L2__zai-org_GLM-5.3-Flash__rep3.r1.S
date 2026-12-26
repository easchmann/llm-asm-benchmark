# spark_shockdetect(long n, const double *q, double tiny, long *shock)
# rdi = n, rsi = q, xmm0 = tiny, rdx = shock
    .text
    .globl spark_shockdetect
    .type  spark_shockdetect, @function
spark_shockdetect:
    test  %rdi, %rdi
    je    .Ldone

    mov     %rsi, %r8               # r8 walks through q: points at cell (i-1)
    vmovsd  %xmm0, %xmm15, %xmm15   # xmm15 = tau (tiny)
    vmovsd  .Lhalf(%rip), %xmm14    # xmm14 = 0.5
    vmovsd  .Lntenth(%rip), %xmm13  # xmm13 = -0.1
    vmovapd .Labsmask(%rip), %xmm12 # xmm12 = |mask| (all bits except sign)

.Lloop:
    # ---- sound speed of cell i-1 ----
    vmovsd  0(%r8), %xmm0           # rho_{i-1}
    vmaxsd  %xmm15, %xmm0, %xmm0    # max(rho, tau)
    vmovsd  40(%r8), %xmm1          # gamma_{i-1}
    vmovsd  32(%r8), %xmm2          # p_{i-1}
    vmulsd  %xmm2, %xmm1, %xmm1     # gamma * p
    vdivsd  %xmm0, %xmm1, %xmm1     # gamma*p/max(rho,tau)
    vsqrtsd %xmm1, %xmm1, %xmm1     # c_{i-1}

    # ---- sound speed of cell i ----
    vmovsd  56(%r8), %xmm0          # rho_i
    vmaxsd  %xmm15, %xmm0, %xmm0
    vmovsd  96(%r8), %xmm4          # gamma_i
    vmovsd  88(%r8), %xmm5          # p_i
    vmulsd  %xmm5, %xmm4, %xmm4
    vdivsd  %xmm0, %xmm4, %xmm4
    vsqrtsd %xmm4, %xmm4, %xmm4     # c_i

    # ---- sound speed of cell i+1 ----
    vmovsd  112(%r8), %xmm0         # rho_{i+1}
    vmaxsd  %xmm15, %xmm0, %xmm0
    vmovsd  152(%r8), %xmm6         # gamma_{i+1}
    vmovsd  144(%r8), %xmm7         # p_{i+1}
    vmulsd  %xmm7, %xmm6, %xmm6
    vdivsd  %xmm0, %xmm6, %xmm6
    vsqrtsd %xmm6, %xmm6, %xmm6     # c_{i+1}

    # c_min = min(c_{i-1}, c_i, c_{i+1});  build -0.1*c_min
    vminsd  %xmm1, %xmm4, %xmm1
    vminsd  %xmm6, %xmm1, %xmm1     # c_min
    vmulsd  %xmm13, %xmm1, %xmm1    # -0.1*c_min

    # p_min = min(p_{i-1}, p_i, p_{i+1});  build 0.5*p_min
    vminsd  %xmm2, %xmm5, %xmm2
    vminsd  %xmm7, %xmm2, %xmm2     # p_min
    vmulsd  %xmm14, %xmm2, %xmm2    # 0.5*p_min

    # D_i = 0.5*(u_{i+1} - u_{i-1})
    vmovsd  120(%r8), %xmm0         # u_{i+1}
    vsubsd  8(%r8), %xmm0, %xmm0    # u_{i+1} - u_{i-1}
    vmulsd  %xmm14, %xmm0, %xmm0    # D_i

    # G_i = |0.5*(p_{i+1} - p_{i-1})|
    vmovsd  144(%r8), %xmm8         # p_{i+1}
    vsubsd  32(%r8), %xmm8, %xmm8   # p_{i+1} - p_{i-1}
    vmulsd  %xmm14, %xmm8, %xmm8    # 0.5*(...)
    vandpd  %xmm12, %xmm8, %xmm8    # G_i

    # condition 1: G_i >= 0.5*p_min
    comisd  %xmm2, %xmm8            # compare G_i with 0.5*p_min
    setae   %al

    # condition 2: D_i <= -0.1*c_min
    comisd  %xmm1, %xmm0            # compare D_i with -0.1*c_min
    setbe   %cl

    and     %cl, %al
    movzbl  %al, %eax
    mov     %rax, (%rdx)            # shock[i]

    add     $8, %rdx
    add     $56, %r8
    dec     %rdi
    jne     .Lloop

.Ldone:
    ret

    .size spark_shockdetect, . - spark_shockdetect

    .section .rodata
    .align 8
.Lhalf:    .double 0.5
.Lntenth:  .double -0.1
.Labsmask: .quad 0x7fffffffffffffff   # clears sign bit for absolute value
