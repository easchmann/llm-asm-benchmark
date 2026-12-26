# spark_shockdetect: mark shocked cells
# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
#
# ABI arguments:
#   rdi = n
#   rsi = q
#   xmm0 = tiny
#   rdx = shock
#
# q layout: cell k (k = -1 .. n) occupies 7 doubles starting at
#   byte offset 56*(k+1) from q, with sub-offsets:
#     0  density
#     8  x-velocity
#     16 y-velocity
#     24 z-velocity
#     32 pressure
#     40 gamma
#     48 internal energy per volume
#
# For cell i: cell (i-1) base = q + 56*i
#             cell i     base = q + 56*(i+1)
#             cell (i+1) base = q + 56*(i+2)

    .section .rodata
    .align 16
abs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
negpoint2:
    .double -0.2

    .section .text
    .globl spark_shockdetect
    .type spark_shockdetect,@function
spark_shockdetect:
    # keep tiny and constants in high xmm regs, untouched across loop
    movsd   %xmm0, %xmm15          # xmm15 = tiny
    movapd  abs_mask(%rip), %xmm14 # xmm14 = abs mask
    movsd   negpoint2(%rip), %xmm13 # xmm13 = -0.2

    xor     %r8, %r8               # i = 0
    test    %rdi, %rdi
    jle     .Ldone

.Lloop:
    cmp     %rdi, %r8              # compare i (dst) with n (src)
    jge     .Ldone                 # exit when i >= n

    mov     %r8, %rcx
    imul    $56, %rcx, %rcx        # rcx = 56*i
    lea     (%rsi,%rcx), %r9       # r9  = base(i-1)
    lea     56(%r9), %r10          # r10 = base(i)
    lea     112(%r9), %r11         # r11 = base(i+1)

    movsd   (%r9),  %xmm1          # dens_im1
    movsd   32(%r9), %xmm2         # pres_im1
    movsd   40(%r9), %xmm3         # gamma_im1
    movsd   8(%r9),  %xmm4         # u_im1

    movsd   (%r10), %xmm5          # dens_i
    movsd   32(%r10), %xmm6        # pres_i
    movsd   40(%r10), %xmm7        # gamma_i

    movsd   (%r11), %xmm8          # dens_ip1
    movsd   32(%r11), %xmm9        # pres_ip1
    movsd   40(%r11), %xmm10       # gamma_ip1
    movsd   8(%r11), %xmm11        # u_ip1

    # ---- condition 1: |p(i+1) - p(i-1)| >= min(p(i-1),p(i),p(i+1)) ----
    movsd   %xmm9, %xmm12
    subsd   %xmm2, %xmm12          # xmm12 = p(i+1) - p(i-1)
    andpd   %xmm14, %xmm12         # xmm12 = |diff|

    movsd   %xmm2, %xmm0
    minsd   %xmm6, %xmm0
    minsd   %xmm9, %xmm0           # xmm0 = min_p

    ucomisd %xmm0, %xmm12          # dst=|diff|, src=min_p; CF=1 if |diff|<min_p
    jb      .Lzero                 # condition 1 false -> shock = 0

    # ---- condition 2: u(i+1)-u(i-1) <= -0.2 * min(cs_im1,cs_i,cs_ip1) ----
    maxsd   %xmm15, %xmm1          # dens_im1_eff = max(dens_im1, tiny)
    mulsd   %xmm2, %xmm3           # gamma_im1 * pres_im1
    divsd   %xmm1, %xmm3           # .../dens_im1_eff
    sqrtsd  %xmm3, %xmm3           # cs_im1

    maxsd   %xmm15, %xmm5          # dens_i_eff
    mulsd   %xmm6, %xmm7           # gamma_i * pres_i
    divsd   %xmm5, %xmm7
    sqrtsd  %xmm7, %xmm7           # cs_i

    maxsd   %xmm15, %xmm8          # dens_ip1_eff
    mulsd   %xmm9, %xmm10          # gamma_ip1 * pres_ip1
    divsd   %xmm8, %xmm10
    sqrtsd  %xmm10, %xmm10         # cs_ip1

    minsd   %xmm7, %xmm3           # min(cs_im1, cs_i)
    minsd   %xmm10, %xmm3          # min_cs

    mulsd   %xmm13, %xmm3          # rhs = min_cs * (-0.2)

    subsd   %xmm4, %xmm11          # u_diff = u(i+1) - u(i-1)

    ucomisd %xmm3, %xmm11          # dst=u_diff, src=rhs; CF=1/ZF=1 if u_diff<=rhs
    jbe     .Lone

.Lzero:
    xor     %rax, %rax
    jmp     .Lstore

.Lone:
    mov     $1, %rax

.Lstore:
    mov     %rax, (%rdx,%r8,8)
    inc     %r8
    jmp     .Lloop

.Ldone:
    ret

    .size spark_shockdetect, .-spark_shockdetect
