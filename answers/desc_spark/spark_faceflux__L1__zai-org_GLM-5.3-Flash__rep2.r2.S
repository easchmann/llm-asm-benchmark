/* call-id: 623505 */
        .text
        .globl  spark_faceflux
        .type   spark_faceflux, @function
# ------------------------------------------------------------------
# void spark_faceflux(long n, const double *q, const long *shock,
#                     long hybrid, double tiny, double smalldens,
#                     double smallpres, double cvisc, double *flux)
# ------------------------------------------------------------------
# Stack frame:
#   [rsp      .. rsp+319] : fixed const/scratch block (296 bytes used)
#       0..39   F_L   40..79  F_R   80..119  U_L  120..159 U_R
#       160 SL  168 SR  176 cL 184 cR 192 E_L 200 E_R
#       208 ps  216 qs  224 S  232 d  240 Z  248/256 scratch
#       264 cvisc  272 hybrid  280 flux  288 tiny
#   [rsp+320 ..] dynamic: flat[n+2], left[7(n+2)], right[7(n+2)]
#       flat[c]   at rbx+8*(c+1)
#       left[c]   at rbx+8(n+2)+56*(c+1)
#       right[c]  at rbx+64(n+2)+56*(c+1)
# ------------------------------------------------------------------
spark_faceflux:
        push    %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        mov     %rsp, %rbp                 # rbp = entry_rsp - 48
        mov     %rdi, %r12                 # n
        mov     %rsi, %r13                 # q
        mov     %rdx, %r14                 # shock
        lea     2(%r12), %rax              # n+2
        imul    $120, %rax, %rax           # bytes for flat+left+right
        add     $320, %rax
        sub     %rax, %rsp
        lea     320(%rsp), %rbx            # dynamic base
        mov     %r8, 280(%rsp)             # flux pointer
        mov     %rcx, 272(%rsp)            # hybrid
        movsd   %xmm0, 288(%rsp)           # tiny
        movsd   %xmm1, 248(%rsp)           # smalldens
        movsd   %xmm2, 256(%rsp)           # smallpres
        movsd   %xmm3, 264(%rsp)           # cvisc
        # floating constants held in registers for step 1
        movsd   c_085(%rip), %xmm10
        movsd   c_075(%rip), %xmm9
        movaps  %xmm10, %xmm13
        subsd   %xmm9, %xmm13              # 0.85-0.75
        movaps  %xmm9, %xmm14
        subsd   c_025(%rip), %xmm14        # 0.75-0.25
        movsd   c_one(%rip), %xmm11
        movsd   c_zero(%rip), %xmm12
        movups  absmask(%rip), %xmm15

# ============================ 1. flattening =======================
        mov     %rbx, %r8                  # flat write pointer
        mov     $-1, %r10                  # c = -1
.Lflat_cell:
        movaps  %xmm11, %xmm0              # m = 1
        lea     -1(%r10), %r9              # j = c-1
        mov     $3, %ecx
.Lflat_j:
        imul    $56, %r9, %rax
        lea     224(%r13,%rax,1), %rax     # cell base of j
        movsd   88(%rax), %xmm1            # p[j+1]
        subsd   -24(%rax), %xmm1           #  - p[j-1]
        andpd   %xmm15, %xmm1              # d1
        movsd   144(%rax), %xmm2           # p[j+2]
        subsd   -80(%rax), %xmm2           #  - p[j-2]
        andpd   %xmm15, %xmm2              # d2
        maxsd   c_1e99(%rip), %xmm2        # max(d2, 1e-99)
        movaps  %xmm1, %xmm3
        divsd   %xmm2, %xmm3               # beta
        movsd   40(%rax), %xmm4            # gamma[j]
        mulsd   32(%rax), %xmm4            # gamma[j]*p[j]
        movaps  %xmm1, %xmm5
        divsd   %xmm4, %xmm5               # z
        movaps  %xmm10, %xmm6              # 0.85
        subsd   %xmm3, %xmm6               # 0.85-beta
        divsd   %xmm13, %xmm6              # /(0.85-0.75)
        maxsd   c_zero(%rip), %xmm6
        minsd   c_one(%rip), %xmm6         # g
        movsd   64(%rax), %xmm4            # u[j+1]
        comisd  -48(%rax), %xmm4           # u[j+1] vs u[j-1]
        jae     .Lflat_else
        movaps  %xmm9, %xmm4               # 0.75
        subsd   %xmm5, %xmm4               # 0.75-z
        divsd   %xmm14, %xmm4              # /(0.75-0.25)
        maxsd   c_zero(%rip), %xmm4
        minsd   c_one(%rip), %xmm4
        maxsd   %xmm4, %xmm6               # g = max(g, ...)
        jmp     .Lflat_min
.Lflat_else:
        movaps  %xmm11, %xmm6              # g = 1
.Lflat_min:
        minsd   %xmm6, %xmm0               # m = min(m, g)
        inc     %r9
        dec     %ecx
        jnz     .Lflat_j
        movsd   %xmm0, (%r8)               # flat[c]
        add     $8, %r8
        inc     %r10
        cmp     %r12, %r10
        jle     .Lflat_cell

# ============================ 2. face states ======================
        movsd   c_13(%rip), %xmm8
        divsd   c_12(%rip), %xmm8          # xmm8 = 13/12
        mov     %r12, %rdi
        sal     $3, %rdi                   # 8n
        lea     16(%rdi,%rbx,1), %rsi      # left  base = rbx+8(n+2)
        shl     $3, %rdi                   # 64n
        lea     128(%rdi,%rbx,1), %rdi     # right base = rbx+64(n+2)
        mov     %rbx, %r8                  # flat pointer
        lea     56(%r13), %rax             # q base of cell c-2 (c=-1)
        mov     $-1, %r10                  # c
.Lweno_cell:
        movsd   (%r8), %xmm9               # flat[c]
        add     $8, %r8
        xor     %r11d, %r11d               # 8*k
        mov     $7, %ecx
.Lweno_k:
        movsd   (%rax,%r11,1), %xmm0       # s0
        movsd   56(%rax,%r11,1), %xmm1     # s1
        movsd   112(%rax,%r11,1), %xmm2    # s2
        movsd   168(%rax,%r11,1), %xmm3    # s3
        movsd   224(%rax,%r11,1), %xmm4    # s4
        # b1 -> xmm6
        movaps  %xmm1, %xmm5
        addsd   %xmm1, %xmm5               # 2*s1
        movaps  %xmm0, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm2, %xmm6               # (s0-2s1)+s2
        mulsd   %xmm6, %xmm6
        mulsd   %xmm8, %xmm6               # (13/12)*t1^2
        movaps  %xmm1, %xmm11
        addsd   %xmm11, %xmm11
        addsd   %xmm11, %xmm11             # 4*s1
        movaps  %xmm0, %xmm5
        subsd   %xmm11, %xmm5              # s0-4s1
        movaps  %xmm2, %xmm15
        addsd   %xmm15, %xmm15
        addsd   %xmm2, %xmm15              # 3*s2
        addsd   %xmm15, %xmm5              # t2
        mulsd   %xmm5, %xmm5
        mulsd   c_025(%rip), %xmm5
        addsd   %xmm5, %xmm6               # b1
        # b2 -> xmm5
        movaps  %xmm2, %xmm7
        addsd   %xmm7, %xmm7               # 2*s2
        movaps  %xmm1, %xmm5
        subsd   %xmm7, %xmm5
        addsd   %xmm3, %xmm5               # (s1-2s2)+s3
        mulsd   %xmm5, %xmm5
        mulsd   %xmm8, %xmm5
        movaps  %xmm1, %xmm7
        subsd   %xmm3, %xmm7               # s1-s3
        mulsd   %xmm7, %xmm7
        mulsd   c_025(%rip), %xmm7
        addsd   %xmm7, %xmm5               # b2
        # b3 -> xmm15
        movaps  %xmm3, %xmm11
        addsd   %xmm11, %xmm11             # 2*s3
        movaps  %xmm2, %xmm15
        subsd   %xmm11, %xmm15
        addsd   %xmm4, %xmm15              # (s2-2s3)+s4
        mulsd   %xmm15, %xmm15
        mulsd   %xmm8, %xmm15
        movaps  %xmm2, %xmm11
        addsd   %xmm11, %xmm11
        addsd   %xmm2, %xmm11              # 3*s2
        movaps  %xmm3, %xmm10
        addsd   %xmm10, %xmm10
        addsd   %xmm10, %xmm10             # 4*s3
        subsd   %xmm10, %xmm11
        addsd   %xmm4, %xmm11              # (3s2-4s3)+s4
        mulsd   %xmm11, %xmm11
        mulsd   c_025(%rip), %xmm11
        addsd   %xmm11, %xmm15             # b3
        # tau and smoothness indicators
        movups  absmask(%rip), %xmm10
        movaps  %xmm6, %xmm7
        subsd   %xmm15, %xmm7              # b1-b3
        andpd   %xmm10, %xmm7              # tau
        # ck = 1 + tau/(b+1e-36)
        movaps  %xmm6, %xmm10
        addsd   c_1e36(%rip), %xmm10
        movaps  %xmm7, %xmm12
        divsd   %xmm10, %xmm12
        addsd   c_one(%rip), %xmm12        # ck1
        movaps  %xmm5, %xmm10
        addsd   c_1e36(%rip), %xmm10
        movaps  %xmm7, %xmm13
        divsd   %xmm10, %xmm13
        addsd   c_one(%rip), %xmm13        # ck2
        movaps  %xmm15, %xmm10
        addsd   c_1e36(%rip), %xmm10
        movaps  %xmm7, %xmm14
        divsd   %xmm10, %xmm14
        addsd   c_one(%rip), %xmm14        # ck3
        # right weights (0.1, 0.6, 0.3)
        movaps  %xmm12, %xmm5
        mulsd   c_010(%rip), %xmm5         # a1
        movaps  %xmm13, %xmm6
        mulsd   c_060(%rip), %xmm6         # a2
        movaps  %xmm14, %xmm7
        mulsd   c_030(%rip), %xmm7         # a3
        movaps  %xmm5, %xmm10
        addsd   %xmm6, %xmm10
        addsd   %xmm7, %xmm10              # sum
        divsd   %xmm10, %xmm5              # w1
        divsd   %xmm10, %xmm6              # w2
        divsd   %xmm10, %xmm7              # w3
        # r = w1*(2s0-7s1+11s2)/6 + w2*(-s1+5s2+2s3)/6 + w3*(2s2+5s3-s4)/6
        movaps  %xmm0, %xmm10
        addsd   %xmm0, %xmm10              # 2s0
        movaps  %xmm1, %xmm11
        mulsd   c_7(%rip), %xmm11          # 7s1
        subsd   %xmm11, %xmm10             # 2s0-7s1
        movaps  %xmm2, %xmm11
        mulsd   c_11(%rip), %xmm11         # 11s2
        addsd   %xmm11, %xmm10
        mulsd   %xmm5, %xmm10
        divsd   c_6(%rip), %xmm10          # r accumulator
        movaps  %xmm2, %xmm11
        mulsd   c_5(%rip), %xmm11          # 5s2
        subsd   %xmm1, %xmm11              # -s1+5s2
        movaps  %xmm3, %xmm15
        addsd   %xmm3, %xmm15              # 2s3
        addsd   %xmm15, %xmm11
        mulsd   %xmm6, %xmm11
        divsd   c_6(%rip), %xmm11
        addsd   %xmm11, %xmm10
        movaps  %xmm2, %xmm11
        addsd   %xmm2, %xmm11              # 2s2
        movaps  %xmm3, %xmm15
        mulsd   c_5(%rip), %xmm15          # 5s3
        addsd   %xmm15, %xmm11
        subsd   %xmm4, %xmm11
        mulsd   %xmm7, %xmm11
        divsd   c_6(%rip), %xmm11
        addsd   %xmm11, %xmm10             # r
        # left weights (0.3, 0.6, 0.1)
        movaps  %xmm12, %xmm5
        mulsd   c_030(%rip), %xmm5
        movaps  %xmm13, %xmm6
        mulsd   c_060(%rip), %xmm6
        movaps  %xmm14, %xmm7
        mulsd   c_010(%rip), %xmm7
        movaps  %xmm5, %xmm15              # sum (xmm10 holds r)
        addsd   %xmm6, %xmm15
        addsd   %xmm7, %xmm15
        divsd   %xmm15, %xmm5
        divsd   %xmm15, %xmm6
        divsd   %xmm15, %xmm7              # wl1, wl2, wl3
        # l = w1*(-s0+5s1+2s2)/6 + w2*(2s1+5s2-s3)/6 + w3*(11s2-7s3+2s4)/6
        movaps  %xmm1, %xmm11
        mulsd   c_5(%rip), %xmm11          # 5s1
        subsd   %xmm0, %xmm11              # -s0+5s1
        movaps  %xmm2, %xmm15
        addsd   %xmm2, %xmm15              # 2s2
        addsd   %xmm15, %xmm11
        mulsd   %xmm5, %xmm11
        divsd   c_6(%rip), %xmm11          # l accumulator
        movaps  %xmm1, %xmm15
        addsd   %xmm1, %xmm15              # 2s1
        movaps  %xmm2, %xmm5
        mulsd   c_5(%rip), %xmm5           # 5s2
        addsd   %xmm5, %xmm15
        subsd   %xmm3, %xmm15
        mulsd   %xmm6, %xmm15
        divsd   c_6(%rip), %xmm15
        addsd   %xmm15, %xmm11
        movaps  %xmm2, %xmm15
        mulsd   c_11(%rip), %xmm15         # 11s2
        movaps  %xmm3, %xmm5
        mulsd   c_7(%rip), %xmm5           # 7s3
        subsd   %xmm5, %xmm15
        movaps  %xmm4, %xmm5
        addsd   %xmm4, %xmm5               # 2s4
        addsd   %xmm5, %xmm15
        mulsd   %xmm7, %xmm15
        divsd   c_6(%rip), %xmm15
        addsd   %xmm15, %xmm11             # l
        # flatten toward s2
        mulsd   %xmm9, %xmm10              # flat*r
        mulsd   %xmm9, %xmm11              # flat*l
        movsd   c_one(%rip), %xmm15
        subsd   %xmm9, %xmm15              # 1-flat
        movaps  %xmm15, %xmm5
        mulsd   %xmm2, %xmm5
        addsd   %xmm5, %xmm10              # r
        mulsd   %xmm2, %xmm15
        addsd   %xmm15, %xmm11             # l
        # limiter: if (r-s2)*(s2-l) <= 0 -> r = l = s2
        movaps  %xmm10, %xmm5
        subsd   %xmm2, %xmm5               # r-s2
        movaps  %xmm2, %xmm15
        subsd   %xmm11, %xmm15             # s2-l
        mulsd   %xmm15, %xmm5
        comisd  c_zero(%rip), %xmm5
        ja      .Lweno_keep
        movaps  %xmm2, %xmm10
        movaps  %xmm2, %xmm11
.Lweno_keep:
        movsd   %xmm10, (%rdi,%r11,1)      # right[c][k]
        movsd   %xmm11, (%rsi,%r11,1)      # left[c][k]
        add     $8, %r11
        dec     %ecx
        jnz     .Lweno_k
        # floor rho and p in left[c] / right[c]
        movsd   (%rdi), %xmm0
        maxsd   248(%rsp), %xmm0
        movsd   %xmm0, (%rdi)
        movsd   (%rsi), %xmm0
        maxsd   248(%rsp), %xmm0
        movsd   %xmm0, (%rsi)
        movsd   32(%rdi), %xmm0
        maxsd   256(%rsp), %xmm0
        movsd   %xmm0, 32(%rdi)
        movsd   32(%rsi), %xmm0
        maxsd   256(%rsp), %xmm0
        movsd   %xmm0, 32(%rsi)
        add     $56, %rax
        add     $56, %rsi
        add     $56, %rdi
        inc     %r10
        cmp     %r12, %r10
        jle     .Lweno_cell

# ==================== 3./4. Riemann flux + viscosity ===============
# rsi = &right[f-1], rdi = &left[f], rax = &cell(f-1), rdx = &shock[f]
# r8  = &flux[5f], r10 = f
        mov     %r12, %rsi
        sal     $3, %rsi                   # 8n
        shl     $3, %rsi                   # 64n
        add     $128, %rsi
        add     %rbx, %rsi                 # right[f-1] for f=0 (right[-1])
        mov     %r12, %rdi
        sal     $3, %rdi                   # 8n
        lea     72(%rdi,%rbx,1), %rdi      # left[0] = rbx+8(n+2)+56
        lea     168(%r13), %rax            # cell A base for f=0
        mov     %r14, %rdx                 # shock pointer
        mov     280(%rsp), %r8             # flux pointer
        xor     %r10d, %r10d               # f = 0
.Lface:
        # load L = right[f-1], R = left[f]
        movsd   (%rsi), %xmm0              # rL
        movsd   8(%rsi), %xmm1             # uL
        movsd   16(%rsi), %xmm2            # vL
        movsd   24(%rsi), %xmm3            # wL
        movsd   32(%rsi), %xmm4            # pL
        movsd   40(%rsi), %xmm5            # gL
        movsd   48(%rsi), %xmm6            # reL
        movsd   (%rdi), %xmm8              # rR
        movsd   8(%rdi), %xmm9             # uR
        movsd   16(%rdi), %xmm10           # vR
        movsd   24(%rdi), %xmm11           # wR
        movsd   32(%rdi), %xmm12           # pR
        movsd   40(%rdi), %xmm13           # gR
        movsd   48(%rdi), %xmm14           # reR
        # tiny check: any of rL,rR,pL,pR in (0,tiny) -> zero flux
        comisd  c_zero(%rip), %xmm0
        jbe     .Ltk1
        comisd  288(%rsp), %xmm0
        jae     .Ltk1
        jmp     .Lzeroflux
.Ltk1:
        comisd  c_zero(%rip), %xmm4
        jbe     .Ltk2
        comisd  288(%rsp), %xmm4
        jae     .Ltk2
        jmp     .Lzeroflux
.Ltk2:
        comisd  c_zero(%rip), %xmm8
        jbe     .Ltk3
        comisd  288(%rsp), %xmm8
        jae     .Ltk3
        jmp     .Lzeroflux
.Ltk3:
        comisd  c_zero(%rip), %xmm12
        jbe     .Ltk4
        comisd  288(%rsp), %xmm12
        jae     .Ltk4
        jmp     .Lzeroflux
.Ltk4:
        # sound speeds
        movaps  %xmm5, %xmm7
        mulsd   %xmm4, %xmm7
        divsd   %xmm0, %xmm7
        sqrtsd  %xmm7, %xmm7
        movsd   %xmm7, 176(%rsp)           # cL
        movaps  %xmm13, %xmm7
        mulsd   %xmm12, %xmm7
        divsd   %xmm8, %xmm7
        sqrtsd  %xmm7, %xmm7
        movsd   %xmm7, 184(%rsp)           # cR
        # SL, SR
        movaps  %xmm1, %xmm7
        subsd   176(%rsp), %xmm7           # uL-cL
        movaps  %xmm9, %xmm15
        subsd   184(%rsp), %xmm15          # uR-cR
        minsd   %xmm15, %xmm7
        movsd   %xmm7, 160(%rsp)           # SL
        movaps  %xmm1, %xmm7
        addsd   176(%rsp), %xmm7           # uL+cL
        movaps  %xmm9, %xmm15
        addsd   184(%rsp), %xmm15          # uR+cR
        maxsd   %xmm15, %xmm7
        movsd   %xmm7, 168(%rsp)           # SR
        # E_L
        movaps  %xmm1, %xmm7
        mulsd   %xmm1, %xmm7
        movaps  %xmm2, %xmm15
        mulsd   %xmm2, %xmm15
        addsd   %xmm15, %xmm7
        movaps  %xmm3, %xmm15
        mulsd   %xmm3, %xmm15
        addsd   %xmm15, %xmm7
        mulsd   %xmm0, %xmm7
        mulsd   c_050(%rip), %xmm7
        addsd   %xmm6, %xmm7
        movsd   %xmm7, 192(%rsp)           # E_L
        # E_R
        movaps  %xmm9, %xmm7
        mulsd   %xmm9, %xmm7
        movaps  %xmm10, %xmm15
        mulsd   %xmm10, %xmm15
        addsd   %xmm15, %xmm7
        movaps  %xmm11, %xmm15
        mulsd   %xmm11, %xmm15
        addsd   %xmm15, %xmm7
        mulsd   %xmm8, %xmm7
        mulsd   c_050(%rip), %xmm7
        addsd   %xmm14, %xmm7
        movsd   %xmm7, 200(%rsp)           # E_R
        # U_L
        movsd   %xmm0, 80(%rsp)
        movaps  %xmm0, %xmm7
        mulsd   %xmm1, %xmm7
        movsd   %xmm7, 88(%rsp)
        movaps  %xmm0, %xmm7
        mulsd   %xmm2, %xmm7
        movsd   %xmm7, 96(%rsp)
        movaps  %xmm0, %xmm7
        mulsd   %xmm3, %xmm7
        movsd   %xmm7, 104(%rsp)
        movsd   192(%rsp), %xmm7
        movsd   %xmm7, 112(%rsp)
        # U_R
        movsd   %xmm8, 120(%rsp)
        movaps  %xmm8, %xmm7
        mulsd   %xmm9, %xmm7
        movsd   %xmm7, 128(%rsp)
        movaps  %xmm8, %xmm7
        mulsd   %xmm10, %xmm7
        movsd   %xmm7, 136(%rsp)
        movaps  %xmm8, %xmm7
        mulsd   %xmm11, %xmm7
        movsd   %xmm7, 144(%rsp)
        movsd   200(%rsp), %xmm7
        movsd   %xmm7, 152(%rsp)
        # F_L
        movaps  %xmm0, %xmm7
        mulsd   %xmm1, %xmm7               # rhoL*uL
        movsd   %xmm7, (%rsp)
        mulsd   %xmm1, %xmm7
        addsd   %xmm4, %xmm7
        movsd   %xmm7, 8(%rsp)
        movaps  %xmm0, %xmm7
        mulsd   %xmm1, %xmm7
        mulsd   %xmm2, %xmm7
        movsd   %xmm7, 16(%rsp)
        movaps  %xmm0, %xmm7
        mulsd   %xmm1, %xmm7
        mulsd   %xmm3, %xmm7
        movsd   %xmm7, 24(%rsp)
        movsd   192(%rsp), %xmm7
        addsd   %xmm4, %xmm7
        mulsd   %xmm1, %xmm7
        movsd   %xmm7, 32(%rsp)
        # F_R
        movaps  %xmm8, %xmm7
        mulsd   %xmm9, %xmm7
        movsd   %xmm7, 40(%rsp)
        mulsd   %xmm9, %xmm7
        addsd   %xmm12, %xmm7
        movsd   %xmm7, 48(%rsp)
        movaps  %xmm8, %xmm7
        mulsd   %xmm9, %xmm7
        mulsd   %xmm10, %xmm7
        movsd   %xmm7, 56(%rsp)
        movaps  %xmm8, %xmm7
        mulsd   %xmm9, %xmm7
        mulsd   %xmm11, %xmm7
        movsd   %xmm7, 64(%rsp)
        movsd   200(%rsp), %xmm7
        addsd   %xmm12, %xmm7
        mulsd   %xmm9, %xmm7
        movsd   %xmm7, 72(%rsp)
        # hybrid / shock test
        cmpq    $0, 272(%rsp)
        je      .Lhllc
        mov     (%rdx), %rcx
        or      8(%rdx), %rcx
        jz      .Lhllc
        # ---- simple HLL (hybrid, shocked) ----
        movsd   160(%rsp), %xmm7
        comisd  c_zero(%rip), %xmm7
        ja      .Lvisc                     # SL > 0 -> F = F_L
        movsd   168(%rsp), %xmm7
        comisd  c_zero(%rip), %xmm7
        jb      .LcopyFR                   # SR < 0 -> F = F_R
        movsd   168(%rsp), %xmm0
        mulsd   160(%rsp), %xmm0           # SR*SL
        movsd   168(%rsp), %xmm1
        subsd   160(%rsp), %xmm1           # SR-SL
        xor     %r11d, %r11d
.Lhll:
        movsd   120(%rsp,%r11,1), %xmm15   # U_R[j]
        subsd   80(%rsp,%r11,1), %xmm15    #  - U_L[j]
        mulsd   %xmm0, %xmm15              # * SR*SL
        movsd   (%rsp,%r11,1), %xmm2       # F_L[j]
        mulsd   168(%rsp), %xmm2           # * SR
        movsd   40(%rsp,%r11,1), %xmm3     # F_R[j]
        mulsd   160(%rsp), %xmm3           # * SL
        subsd   %xmm3, %xmm2
        addsd   %xmm15, %xmm2
        divsd   %xmm1, %xmm2
        movsd   %xmm2, (%rsp,%r11,1)
        add     $8, %r11
        cmp     $40, %r11
        jl      .Lhll
        jmp     .Lvisc
.LcopyFR:
        movsd   40(%rsp), %xmm0
        movsd   %xmm0, (%rsp)
        movsd   48(%rsp), %xmm0
        movsd   %xmm0, 8(%rsp)
        movsd   56(%rsp), %xmm0
        movsd   %xmm0, 16(%rsp)
        movsd   64(%rsp), %xmm0
        movsd   %xmm0, 24(%rsp)
        movsd   72(%rsp), %xmm0
        movsd   %xmm0, 32(%rsp)
        jmp     .Lvisc
.Lzeroflux:
        xorps   %xmm15, %xmm15
        movsd   %xmm15, (%rsp)
        movsd   %xmm15, 8(%rsp)
        movsd   %xmm15, 16(%rsp)
        movsd   %xmm15, 24(%rsp)
        movsd   %xmm15, 32(%rsp)
        jmp     .Lvisc
        # ---- HLLC (Lax-type) ----
.Lhllc:
        movsd   160(%rsp), %xmm7
        comisd  c_zero(%rip), %xmm7
        jae     .Lvisc                     # SL >= 0 -> F = F_L
        # qs numerator / denominator
        movsd   168(%rsp), %xmm15
        subsd   %xmm9, %xmm15              # SR-uR
        movsd   %xmm15, 248(%rsp)          # X
        movaps  %xmm8, %xmm15
        mulsd   %xmm9, %xmm15              # rhoR*uR
        mulsd   248(%rsp), %xmm15          # *X
        movsd   160(%rsp), %xmm7
        subsd   %xmm1, %xmm7               # SL-uL
        movsd   %xmm7, 256(%rsp)           # Y
        movaps  %xmm0, %xmm7
        mulsd   %xmm1, %xmm7               # rhoL*uL
        mulsd   256(%rsp), %xmm7
        subsd   %xmm7, %xmm15              # num1 - num2
        addsd   %xmm4, %xmm15              # + pL
        subsd   %xmm12, %xmm15             # - pR
        movaps  %xmm8, %xmm7
        mulsd   248(%rsp), %xmm7           # rhoR*(SR-uR)
        movsd   %xmm7, 224(%rsp)
        movaps  %xmm0, %xmm7
        mulsd   256(%rsp), %xmm7           # rhoL*(SL-uL)
        movsd   %xmm7, 232(%rsp)
        movsd   224(%rsp), %xmm7
        subsd   232(%rsp), %xmm7           # denominator
        divsd   %xmm7, %xmm15              # qs
        movsd   %xmm15, 216(%rsp)
        # ps = rhoL*(SL-uL)*(qs-uL) + pL
        movsd   216(%rsp), %xmm7
        subsd   %xmm1, %xmm7
        mulsd   232(%rsp), %xmm7
        addsd   %xmm4, %xmm7
        movsd   %xmm7, 208(%rsp)           # ps
        # pick star state
        comisd  c_zero(%rip), %xmm15
        jae     .LstarL
        movsd   168(%rsp), %xmm7
        comisd  c_zero(%rip), %xmm7
        jae     .LstarR
        jmp     .LcopyFR                   # F = F_R
.LstarL:                                   # K = L, S = SL
        movsd   160(%rsp), %xmm7
        movsd   %xmm7, 224(%rsp)           # S
        subsd   216(%rsp), %xmm7           # S-qs
        movsd   %xmm7, 232(%rsp)           # d
        movsd   224(%rsp), %xmm7
        subsd   %xmm1, %xmm7               # Z = S-uL
        movsd   %xmm7, 240(%rsp)
        movaps  %xmm0, %xmm15
        mulsd   %xmm7, %xmm15              # rhoL*Z
        divsd   232(%rsp), %xmm15
        movsd   %xmm15, 248(%rsp)          # A_st
        movaps  %xmm4, %xmm7
        mulsd   %xmm1, %xmm7               # pL*uL
        movsd   208(%rsp), %xmm15
        mulsd   216(%rsp), %xmm15          # ps*qs
        subsd   %xmm7, %xmm15
        divsd   232(%rsp), %xmm15          # Cst
        movsd   192(%rsp), %xmm7           # E_L
        mulsd   240(%rsp), %xmm7           # *Z
        divsd   232(%rsp), %xmm7
        addsd   %xmm15, %xmm7              # Us4
        # F4 = F_L4 + S*(Us4 - U_L4)
        movsd   32(%rsp), %xmm0            # F_L4
        movsd   %xmm7, %xmm15              # Us4
        subsd   112(%rsp), %xmm15          # Us4 - U_L4
        mulsd   224(%rsp), %xmm15          # *S
        addsd   %xmm15, %xmm0
        movsd   %xmm0, 32(%rsp)
        # F0
        movsd   (%rsp), %xmm7
        movsd   248(%rsp), %xmm15
        subsd   80(%rsp), %xmm15
        mulsd   224(%rsp), %xmm15
        addsd   %xmm15, %xmm7
        movsd   %xmm7, (%rsp)
        # F1
        movsd   8(%rsp), %xmm7
        movsd   248(%rsp), %xmm15
        mulsd   216(%rsp), %xmm15          # A_st*qs
        subsd   88(%rsp), %xmm15
        mulsd   224(%rsp), %xmm15
        addsd   %xmm15, %xmm7
        movsd   %xmm7, 8(%rsp)
        # F2
        movsd   16(%rsp), %xmm7
        movsd   248(%rsp), %xmm15
        mulsd   %xmm2, %xmm15              # A_st*vL
        subsd   96(%rsp), %xmm15
        mulsd   224(%rsp), %xmm15
        addsd   %xmm15, %xmm7
        movsd   %xmm7, 16(%rsp)
        # F3
        movsd   24(%rsp), %xmm7
        movsd   248(%rsp), %xmm15
        mulsd   %xmm3, %xmm15              # A_st*wL
        subsd   104(%rsp), %xmm15
        mulsd   224(%rsp), %xmm15
        addsd   %xmm15, %xmm7
        movsd   %xmm7, 24(%rsp)
        jmp     .Lvisc
.LstarR:                                   # K = R, S = SR
        movsd   168(%rsp), %xmm7
        movsd   %xmm7, 224(%rsp)           # S
        subsd   216(%rsp), %xmm7
        movsd   %xmm7, 232(%rsp)           # d
        movsd   224(%rsp), %xmm7
        subsd   %xmm9, %xmm7               # Z = S-uR
        movsd   %xmm7, 240(%rsp)
        movaps  %xmm8, %xmm15
        mulsd   %xmm7, %xmm15              # rhoR*Z
        divsd   232(%rsp), %xmm15
        movsd   %xmm15, 248(%rsp)          # A_st
        movaps  %xmm12, %xmm7
        mulsd   %xmm9, %xmm7               # pR*uR
        movsd   208(%rsp), %xmm15
        mulsd   216(%rsp), %xmm15          # ps*qs
        subsd   %xmm7, %xmm15
        divsd   232(%rsp), %xmm15          # Cst
        movsd   200(%rsp), %xmm7           # E_R
        mulsd   240(%rsp), %xmm7
        divsd   232(%rsp), %xmm7
        addsd   %xmm15, %xmm7              # Us4
        # F4 = F_R4 + S*(Us4 - U_R4)
        movsd   72(%rsp), %xmm0            # F_R4
        movsd   %xmm7, %xmm15              # Us4
        subsd   152(%rsp), %xmm15          # Us4 - U_R4
        mulsd   224(%rsp), %xmm15          # *S
        addsd   %xmm15, %xmm0
        movsd   %xmm0, 32(%rsp)
        # F0
        movsd   40(%rsp), %xmm7
        movsd   248(%rsp), %xmm15
        subsd   120(%rsp), %xmm15
        mulsd   224(%rsp), %xmm15
        addsd   %xmm15, %xmm7
        movsd   %xmm7, (%rsp)
        # F1
        movsd   48(%rsp), %xmm7
        movsd   248(%rsp), %xmm15
        mulsd   216(%rsp), %xmm15
        subsd   128(%rsp), %xmm15
        mulsd   224(%rsp), %xmm15
        addsd   %xmm15, %xmm7
        movsd   %xmm7, 8(%rsp)
        # F2
        movsd   56(%rsp), %xmm7
        movsd   248(%rsp), %xmm15
        mulsd   %xmm10, %xmm15             # A_st*vR
        subsd   136(%rsp), %xmm15
        mulsd   224(%rsp), %xmm15
        addsd   %xmm15, %xmm7
        movsd   %xmm7, 16(%rsp)
        # F3
        movsd   64(%rsp), %xmm7
        movsd   248(%rsp), %xmm15
        mulsd   %xmm11, %xmm15             # A_st*wR
        subsd   144(%rsp), %xmm15
        mulsd   224(%rsp), %xmm15
        addsd   %xmm15, %xmm7
        movsd   %xmm7, 24(%rsp)
        # ---------------- 4. artificial viscosity ----------------
.Lvisc:                                    # rax = &cell(f-1), B = cell(rax+56)
        movsd   8(%rax), %xmm7             # uA
        subsd   64(%rax), %xmm7            # uA - uB
        maxsd   c_zero(%rip), %xmm7
        mulsd   264(%rsp), %xmm7           # nu
        # v0
        movsd   (%rax), %xmm15
        subsd   56(%rax), %xmm15
        mulsd   %xmm7, %xmm15
        addsd   (%rsp), %xmm15
        movsd   %xmm15, (%r8)
        # v1
        movsd   (%rax), %xmm15
        mulsd   8(%rax), %xmm15
        movsd   56(%rax), %xmm0
        mulsd   64(%rax), %xmm0
        subsd   %xmm0, %xmm15
        mulsd   %xmm7, %xmm15
        addsd   8(%rsp), %xmm15
        movsd   %xmm15, 8(%r8)
        # v2
        movsd   (%rax), %xmm15
        mulsd   16(%rax), %xmm15
        movsd   56(%rax), %xmm0
        mulsd   72(%rax), %xmm0
        subsd   %xmm0, %xmm15
        mulsd   %xmm7, %xmm15
        addsd   16(%rsp), %xmm15
        movsd   %xmm15, 16(%r8)
        # v3
        movsd   (%rax), %xmm15
        mulsd   24(%rax), %xmm15
        movsd   56(%rax), %xmm0
        mulsd   80(%rax), %xmm0
        subsd   %xmm0, %xmm15
        mulsd   %xmm7, %xmm15
        addsd   24(%rsp), %xmm15
        movsd   %xmm15, 24(%r8)
        # v4
        movsd   8(%rax), %xmm15
        mulsd   %xmm15, %xmm15
        movsd   16(%rax), %xmm0
        mulsd   %xmm0, %xmm0
        addsd   %xmm0, %xmm15
        movsd   24(%rax), %xmm0
        mulsd   %xmm0, %xmm0
        addsd   %xmm0, %xmm15
        mulsd   c_050(%rip), %xmm15
        mulsd   (%rax), %xmm15
        addsd   48(%rax), %xmm15           # C_A4
        movsd   64(%rax), %xmm0
        mulsd   %xmm0, %xmm0
        movsd   72(%rax), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        movsd   80(%rax), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        mulsd   c_050(%rip), %xmm0
        mulsd   56(%rax), %xmm0
        addsd   104(%rax), %xmm0           # C_B4
        subsd   %xmm0, %xmm15
        mulsd   %xmm7, %xmm15
        addsd   32(%rsp), %xmm15
        movsd   %xmm15, 32(%r8)
        # advance face pointers
        add     $56, %rax
        add     $8, %rdx
        add     $40, %r8
        add     $56, %rsi
        add     $56, %rdi
        inc     %r10
        cmp     %r12, %r10
        jle     .Lface
.Ldone:
        mov     %rbp, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret
        .size   spark_faceflux, .-spark_faceflux

        .section .rodata
        .align  16
absmask:
        .quad   0x7fffffffffffffff
        .quad   0x0
c_zero:  .double 0.0
c_one:   .double 1.0
c_050:   .double 0.5
c_025:   .double 0.25
c_010:   .double 0.1
c_030:   .double 0.3
c_060:   .double 0.6
c_5:     .double 5.0
c_6:     .double 6.0
c_7:     .double 7.0
c_11:    .double 11.0
c_13:    .double 13.0
c_12:    .double 12.0
c_1e36:  .double 1e-36
c_1e99:  .double 1e-99
c_085:   .double 0.85
c_075:   .double 0.75
