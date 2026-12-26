    .section .rodata
    .align 16
abs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .align 8
pt2:
    .double 0.2

    .text
    .globl spark_shockdetect
    .type spark_shockdetect,@function
spark_shockdetect:
    # rdi = n, rsi = q, xmm0 = tiny, rdx = shock
    testq   %rdi, %rdi
    jle     .Ldone

    movsd   %xmm0, %xmm15          # xmm15 = tiny (kept for whole loop)
    movapd  abs_mask(%rip), %xmm14 # xmm14 = sign-clear mask
    movsd   pt2(%rip), %xmm13      # xmm13 = 0.2
    xorpd   %xmm12, %xmm12         # xmm12 = 0.0

    movq    %rsi, %r8              # r8 = q base pointer
    movq    %rdx, %r9              # r9 = shock pointer
    xorq    %rcx, %rcx             # rcx = i = 0

.Lloop:
    movq    %rcx, %rax
    imulq   $7, %rax
    leaq    (%r8,%rax,8), %r10     # r10 = addr of cell (i-1) = q + i*56

    # --- pressures ---
    movsd   32(%r10), %xmm0        # p_m1
    movsd   88(%r10), %xmm1        # p_0
    movsd   144(%r10), %xmm2       # p_p1

    movsd   %xmm2, %xmm3
    subsd   %xmm0, %xmm3           # p_p1 - p_m1
    andpd   %xmm14, %xmm3          # |p_p1 - p_m1|

    movsd   %xmm0, %xmm4
    minsd   %xmm1, %xmm4
    minsd   %xmm2, %xmm4           # min(p_m1,p_0,p_p1)

    ucomisd %xmm4, %xmm3           # dst=|diff|, src=min_p
    setae   %al                    # al = (|diff| >= min_p)

    # --- velocities ---
    movsd   8(%r10), %xmm5         # u_m1
    movsd   120(%r10), %xmm6       # u_p1
    movsd   %xmm6, %xmm7
    subsd   %xmm5, %xmm7           # diff_u = u_p1 - u_m1

    # --- sound speed squared for cell i-1 ---
    movsd   0(%r10), %xmm8         # rho_m1
    maxsd   %xmm15, %xmm8          # rho_eff_m1
    movsd   40(%r10), %xmm9        # gamma_m1
    mulsd   %xmm0, %xmm9           # gamma_m1 * p_m1
    divsd   %xmm8, %xmm9           # cs_sq_m1

    # --- sound speed squared for cell i ---
    movsd   56(%r10), %xmm8        # rho_0
    maxsd   %xmm15, %xmm8          # rho_eff_0
    movsd   96(%r10), %xmm10       # gamma_0
    mulsd   %xmm1, %xmm10          # gamma_0 * p_0
    divsd   %xmm8, %xmm10          # cs_sq_0

    # --- sound speed squared for cell i+1 ---
    movsd   112(%r10), %xmm8       # rho_p1
    maxsd   %xmm15, %xmm8          # rho_eff_p1
    movsd   152(%r10), %xmm11      # gamma_p1
    mulsd   %xmm2, %xmm11          # gamma_p1 * p_p1
    divsd   %xmm8, %xmm11          # cs_sq_p1

    minsd   %xmm10, %xmm9          # min(cs_sq_m1, cs_sq_0)
    minsd   %xmm11, %xmm9          # min_sq

    sqrtsd  %xmm9, %xmm9           # cs_min = sqrt(min_sq)
    mulsd   %xmm13, %xmm9          # thresh = 0.2 * cs_min

    addsd   %xmm9, %xmm7           # val = diff_u + thresh

    ucomisd %xmm7, %xmm12          # dst=0.0, src=val
    setae   %dl                    # dl = (0 >= val)  i.e. val <= 0

    andb    %dl, %al               # al = cond1 && cond2

    movzbl  %al, %eax
    movq    %rax, (%r9,%rcx,8)

    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret

    .size spark_shockdetect, .-spark_shockdetect
