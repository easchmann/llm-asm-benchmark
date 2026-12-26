# ni_faceflux - x86-64 SysV, AT&T syntax
# void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
#                   double tiny, double smalldens, double smallpres,
#                   double cvisc, double *flux)

.text
.globl ni_faceflux
.type ni_faceflux,@function

# Integer/pointer args: n, q, shock, hybrid, flux -> rdi, rsi, rdx, rcx, r8
# Double args: tiny, smalldens, smallpres, cvisc -> xmm0, xmm1, xmm2, xmm3

ni_faceflux:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    mov     %rsp, %rbp        # frame pointer; we'll restore rsp from this at the end
    sub     $64, %rsp         # scratch area for saved scalar args

    movsd   %xmm0, 0(%rsp)   # tiny
    movsd   %xmm1, 8(%rsp)   # smalldens
    movsd   %xmm2, 16(%rsp)  # smallpres
    movsd   %xmm3, 24(%rsp)  # cvisc

    mov     %rdi, %r12       # n
    mov     %rsi, %r13       # q
    mov     %rdx, %r14       # shock
    mov     %rcx, %r15       # hybrid
    mov     %r8,  %rbx       # flux

    # Allocate dynamic arrays: flat[n+2], left[(n+2)*7], right[(n+2)*7]
    mov     %r12, %rax
    add     $2, %rax          # n+2
    imul    $120, %rax, %rcx  # (n+2)*15*8  (1+7+7)=15 doubles, *8 bytes
    add     $15, %rcx
    and     $-16, %rcx
    sub     %rcx, %rsp
    mov     %rsp, %r9         # base of temp arrays (flat area start)

    # bases
    lea     (,%rax,8), %rcx    # size of flat area in bytes = (n+2)*8
    mov     %r9, %r10
    add     %rcx, %r10          # r10 = left base
    imul    $56, %rax, %rcx     # (n+2)*56
    mov     %r10, %r11
    add     %rcx, %r11          # r11 = right base

    mov     %r9,  32(%rsp)
    mov     %r10, 40(%rsp)
    mov     %r11, 48(%rsp)

    # allocate per-iteration scratch for face loop (512 bytes), done once
    sub     $512, %rsp
    mov     %rsp, %r9
    mov     %r9, 56(%rbp - 0)   # not used; we'll just reference via fixed negative offsets from rbp
    # Actually store the scratch base pointer into a stack slot above it isn't straightforward since
    # we already used 0..48 of the top frame (which is now buried). Use dedicated register-saved slot:
    mov     %r9, %r8
    # Save scratch base into unused high stack slot area: put it right below rbp at known offset.
    mov     %r9, -8(%rbp)

    #######################################################################
    # Step 1: compute flat[c] for c = -1 .. n
    #######################################################################
    mov     $-1, %rax           # c
.flat_loop:
    cmp     %r12, %rax
    jg      .flat_done

    mov     %rax, %rdx
    add     $2, %rdx            # cell c-1 index+3 = c+2
    imul    $7, %rdx, %rdx
    add     $4, %rdx
    lea     (%r13,%rdx,8), %r8
    movsd   (%r8), %xmm0        # p[c-1]

    mov     %rax, %rdx
    add     $4, %rdx            # cell c+1 index+3 = c+4
    imul    $7, %rdx, %rdx
    add     $4, %rdx
    lea     (%r13,%rdx,8), %r8
    movsd   (%r8), %xmm1        # p[c+1]

    movsd   %xmm0, %xmm2
    subsd   %xmm1, %xmm2
    movsd   %xmm1, %xmm3
    subsd   %xmm0, %xmm3
    maxsd   %xmm3, %xmm2
    movsd   %xmm2, %xmm4        # xmm4 = d1

    mov     %rax, %rdx
    add     $1, %rdx            # cell c-2 index+3 = c+1
    imul    $7, %rdx, %rdx
    add     $4, %rdx
    lea     (%r13,%rdx,8), %r8
    movsd   (%r8), %xmm0        # p[c-2]

    mov     %rax, %rdx
    add     $5, %rdx            # cell c+2 index+3 = c+5
    imul    $7, %rdx, %rdx
    add     $4, %rdx
    lea     (%r13,%rdx,8), %r8
    movsd   (%r8), %xmm1        # p[c+2]

    movsd   %xmm0, %xmm2
    subsd   %xmm1, %xmm2
    movsd   %xmm1, %xmm3
    subsd   %xmm0, %xmm3
    maxsd   %xmm3, %xmm2
    movsd   %xmm2, %xmm5        # xmm5 = d2

    movsd   .Lc_1e_99(%rip), %xmm6
    maxsd   %xmm6, %xmm5
    movsd   %xmm4, %xmm6
    divsd   %xmm5, %xmm6         # xmm6 = b

    mov     %rax, %rdx
    add     $3, %rdx             # cell c
    imul    $7, %rdx, %rdx
    lea     (%r13,%rdx,8), %r8
    movsd   40(%r8), %xmm7       # gamma[c]
    movsd   32(%r8), %xmm8       # p[c]
    mulsd   %xmm8, %xmm7         # gamma[c]*p[c]
    movsd   %xmm4, %xmm9
    divsd   %xmm7, %xmm9         # z = d1 / (gamma*p)

    movsd   .Lc_085(%rip), %xmm10
    subsd   %xmm6, %xmm10
    mulsd   .Lc_10(%rip), %xmm10
    xorpd   %xmm11, %xmm11
    maxsd   %xmm11, %xmm10
    movsd   .Lc_1(%rip), %xmm12
    minsd   %xmm12, %xmm10         # xmm10 = a

    mov     %rax, %rdx
    add     $3, %rdx
    imul    $7, %rdx, %rdx
    add     $1, %rdx
    lea     (%r13,%rdx,8), %r8
    movsd   (%r8), %xmm13          # u[c]

    mov     %rax, %rdx
    add     $4, %rdx
    imul    $7, %rdx, %rdx
    add     $1, %rdx
    lea     (%r13,%rdx,8), %r8
    movsd   (%r8), %xmm14          # u[c+1]

    movsd   %xmm12, %xmm15          # g = 1 default
    comisd  %xmm13, %xmm14
    jae     .flat_skip_g
    movsd   .Lc_075(%rip), %xmm1
    subsd   %xmm9, %xmm1
    mulsd   .Lc_2(%rip), %xmm1
    minsd   %xmm12, %xmm1
    maxsd   %xmm10, %xmm1
    movsd   %xmm1, %xmm15
.flat_skip_g:
    minsd   %xmm12, %xmm15

    mov     32(%rbp), %r9
    lea     1(%rax), %rdx
    lea     (%r9,%rdx,8), %r8
    movsd   %xmm15, (%r8)

    inc     %rax
    jmp     .flat_loop
.flat_done:

    #######################################################################
    # Step 2: compute left/right states for c = -1 .. n, k = 0..6
    #######################################################################
    mov     $-1, %rax           # c
.lr_cloop:
    cmp     %r12, %rax
    jg      .lr_done

    mov     32(%rbp), %r9
    lea     1(%rax), %rdx
    lea     (%r9,%rdx,8), %r8
    movsd   (%r8), %xmm15        # flat[c]

    xor     %rcx, %rcx           # k
.lr_kloop:
    cmp     $7, %rcx
    jge     .lr_kdone

    mov     %rax, %r8
    add     $1, %r8
    imul    $7, %r8, %r8
    add     %rcx, %r8
    lea     (%r13,%r8,8), %r8
    movsd   (%r8), %xmm0         # s0

    mov     %rax, %r8
    add     $2, %r8
    imul    $7, %r8, %r8
    add     %rcx, %r8
    lea     (%r13,%r8,8), %r8
    movsd   (%r8), %xmm1         # s1

    mov     %rax, %r8
    add     $3, %r8
    imul    $7, %r8, %r8
    add     %rcx, %r8
    lea     (%r13,%r8,8), %r8
    movsd   (%r8), %xmm2         # s2

    mov     %rax, %r8
    add     $4, %r8
    imul    $7, %r8, %r8
    add     %rcx, %r8
    lea     (%r13,%r8,8), %r8
    movsd   (%r8), %xmm3         # s3

    mov     %rax, %r8
    add     $5, %r8
    imul    $7, %r8, %r8
    add     %rcx, %r8
    lea     (%r13,%r8,8), %r8
    movsd   (%r8), %xmm4         # s4

    # R1 = (2*s0 -7*s1+11*s2)/6
    movsd   %xmm0, %xmm5
    mulsd   .Lc_2(%rip), %xmm5
    movsd   %xmm1, %xmm6
    mulsd   .Lc_7(%rip), %xmm6
    subsd   %xmm6, %xmm5
    movsd   %xmm2, %xmm6
    mulsd   .Lc_11(%rip), %xmm6
    addsd   %xmm6, %xmm5
    mulsd   .Lc_1_6(%rip), %xmm5      # xmm5 = R1

    # R2 = (-s1+5*s2+2*s3)/6
    movsd   %xmm1, %xmm6
    xorpd   .Lc_signmask(%rip), %xmm6
    movsd   %xmm2, %xmm7
    mulsd   .Lc_5(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm3, %xmm7
    mulsd   .Lc_2(%rip), %xmm7
    addsd   %xmm7, %xmm6
    mulsd   .Lc_1_6(%rip), %xmm6      # xmm6 = R2

    # R3 = (2*s2+5*s3-s4)/6
    movsd   %xmm2, %xmm7
    mulsd   .Lc_2(%rip), %xmm7
    movsd   %xmm3, %xmm8
    mulsd   .Lc_5(%rip), %xmm8
    addsd   %xmm8, %xmm7
    subsd   %xmm4, %xmm7
    mulsd   .Lc_1_6(%rip), %xmm7      # xmm7 = R3

    # L1 = (-s0+5*s1+2*s2)/6
    movsd   %xmm0, %xmm8
    xorpd   .Lc_signmask(%rip), %xmm8
    movsd   %xmm1, %xmm9
    mulsd   .Lc_5(%rip), %xmm9
    addsd   %xmm9, %xmm8
    movsd   %xmm2, %xmm9
    mulsd   .Lc_2(%rip), %xmm9
    addsd   %xmm9, %xmm8
    mulsd   .Lc_1_6(%rip), %xmm8      # xmm8 = L1

    # L2 = (2*s1+5*s2-s3)/6
    movsd   %xmm1, %xmm9
    mulsd   .Lc_2(%rip), %xmm9
    movsd   %xmm2, %xmm10
    mulsd   .Lc_5(%rip), %xmm10
    addsd   %xmm10, %xmm9
    subsd   %xmm3, %xmm9
    mulsd   .Lc_1_6(%rip), %xmm9      # xmm9 = L2

    # L3 = (11*s2-7*s3+2*s4)/6
    movsd   %xmm2, %xmm10
    mulsd   .Lc_11(%rip), %xmm10
    movsd   %xmm3, %xmm11
    mulsd   .Lc_7(%rip), %xmm11
    subsd   %xmm11, %xmm10
    movsd   %xmm4, %xmm11
    mulsd   .Lc_2(%rip), %xmm11
    addsd   %xmm11, %xmm10
    mulsd   .Lc_1_6(%rip), %xmm10     # xmm10 = L3

    # b1 = 13/12*(s0-2s1+s2)^2 + 0.25*(s0-4s1+3s2)^2
    movsd   %xmm0, %xmm11
    movsd   %xmm1, %xmm12
    mulsd   .Lc_2(%rip), %xmm12
    subsd   %xmm12, %xmm11
    addsd   %xmm2, %xmm11
    mulsd   %xmm11, %xmm11
    mulsd   .Lc_13_12(%rip), %xmm11

    movsd   %xmm0, %xmm12
    movsd   %xmm1, %xmm13
    mulsd   .Lc_4(%rip), %xmm13
    subsd   %xmm13, %xmm12
    movsd   %xmm2, %xmm13
    mulsd   .Lc_3(%rip), %xmm13
    addsd   %xmm13, %xmm12
    mulsd   %xmm12, %xmm12
    mulsd   .Lc_025(%rip), %xmm12
    addsd   %xmm12, %xmm11            # xmm11 = b1

    # b2 = 13/12*(s1-2s2+s3)^2 + 0.25*(s1-s3)^2
    movsd   %xmm1, %xmm12
    movsd   %xmm2, %xmm13
    mulsd   .Lc_2(%rip), %xmm13
    subsd   %xmm13, %xmm12
    addsd   %xmm3, %xmm12
    mulsd   %xmm12, %xmm12
    mulsd   .Lc_13_12(%rip), %xmm12

    movsd   %xmm1, %xmm13
    subsd   %xmm3, %xmm13
    mulsd   %xmm13, %xmm13
    mulsd   .Lc_025(%rip), %xmm13
    addsd   %xmm13, %xmm12            # xmm12 = b2

    # b3 = 13/12*(s2-2s3+s4)^2 + 0.25*(3s2-4s3+s4)^2
    movsd   %xmm2, %xmm13
    movsd   %xmm3, %xmm14
    mulsd   .Lc_2(%rip), %xmm14
    subsd   %xmm14, %xmm13
    addsd   %xmm4, %xmm13
    mulsd   %xmm13, %xmm13
    mulsd   .Lc_13_12(%rip), %xmm13

    movsd   %xmm2, %xmm14
    mulsd   .Lc_3(%rip), %xmm14
    movsd   %xmm3, %xmm0            # reuse xmm0 (s0 no longer needed)
    mulsd   .Lc_4(%rip), %xmm0
    subsd   %xmm0, %xmm14
    addsd   %xmm4, %xmm14
    mulsd   %xmm14, %xmm14
    mulsd   .Lc_025(%rip), %xmm14
    addsd   %xmm14, %xmm13            # xmm13 = b3

    # tau = |b1-b3|
    movsd   %xmm11, %xmm14
    subsd   %xmm13, %xmm14
    andpd   .Lc_absmask(%rip), %xmm14  # xmm14 = tau

    movsd   .Lc_1e_36(%rip), %xmm0
    movsd   %xmm11, %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm14, %xmm2
    divsd   %xmm1, %xmm2
    addsd   .Lc_1(%rip), %xmm2        # xmm2 = c1

    movsd   %xmm12, %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm14, %xmm3
    divsd   %xmm1, %xmm3
    addsd   .Lc_1(%rip), %xmm3        # xmm3 = c2

    movsd   %xmm13, %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm14, %xmm4
    divsd   %xmm1, %xmm4
    addsd   .Lc_1(%rip), %xmm4        # xmm4 = c3

    # right weights
    movsd   %xmm2, %xmm0
    mulsd   .Lc_01(%rip), %xmm0        # w1r
    movsd   %xmm3, %xmm1
    mulsd   .Lc_06(%rip), %xmm1        # w2r
    movsd   %xmm4, %xmm12
    mulsd   .Lc_03(%rip), %xmm12       # w3r
    movsd   %xmm0, %xmm13
    addsd   %xmm1, %xmm13
    addsd   %xmm12, %xmm13
    divsd   %xmm13, %xmm0
    divsd   %xmm13, %xmm1
    divsd   %xmm13, %xmm12
    mulsd   %xmm5, %xmm0
    mulsd   %xmm6, %xmm1
    mulsd   %xmm7, %xmm12
    addsd   %xmm1, %xmm0
    addsd   %xmm12, %xmm0                # xmm0 = r

    # left weights
    movsd   %xmm2, %xmm1
    mulsd   .Lc_03(%rip), %xmm1         # w1l
    movsd   %xmm3, %xmm12
    mulsd   .Lc_06(%rip), %xmm12        # w2l
    movsd   %xmm4, %xmm13
    mulsd   .Lc_01(%rip), %xmm13        # w3l
    movsd   %xmm1, %xmm14
    addsd   %xmm12, %xmm14
    addsd   %xmm13, %xmm14
    divsd   %xmm14, %xmm1
    divsd   %xmm14, %xmm12
    divsd   %xmm14, %xmm13
    mulsd   %xmm8, %xmm1                # L1
    mulsd   %xmm9, %xmm12               # L2
    mulsd   %xmm10, %xmm13              # L3
    addsd   %xmm12, %xmm1
    addsd   %xmm13, %xmm1                # xmm1 = l

    # reload s2
    mov     %rax, %r8
    add     $3, %r8
    imul    $7, %r8, %r8
    add     %rcx, %r8
    lea     (%r13,%r8,8), %r8
    movsd   (%r8), %xmm2               # s2 reloaded

    movsd   .Lc_1(%rip), %xmm3
    subsd   %xmm15, %xmm3               # 1-flat
    movsd   %xmm2, %xmm4
    mulsd   %xmm3, %xmm4                # (1-flat)*s2
    movsd   %xmm1, %xmm5
    mulsd   %xmm15, %xmm5
    addsd   %xmm4, %xmm5                 # l final -> xmm5

    movsd   %xmm2, %xmm6
    mulsd   %xmm3, %xmm6
    movsd   %xmm0, %xmm7
    mulsd   %xmm15, %xmm7
    addsd   %xmm6, %xmm7                  # r final -> xmm7

    movsd   %xmm7, %xmm8
    subsd   %xmm2, %xmm8                   # r-s2
    movsd   %xmm2, %xmm9
    subsd   %xmm5, %xmm9                   # s2-l
    mulsd   %xmm9, %xmm8
    xorpd   %xmm10, %xmm10
    comisd  %xmm10, %xmm8
    ja      .lr_store
    movsd   %xmm2, %xmm5
    movsd   %xmm2, %xmm7
.lr_store:
    mov     40(%rbp), %r9             # left base
    lea     1(%rax), %rdx
    imul    $7, %rdx, %rdx
    add     %rcx, %rdx
    lea     (%r9,%rdx,8), %r8
    movsd   %xmm5, (%r8)

    mov     48(%rbp), %r9             # right base
    lea     1(%rax), %rdx
    imul    $7, %rdx, %rdx
    add     %rcx, %rdx
    lea     (%r9,%rdx,8), %r8
    movsd   %xmm7, (%r8)

    inc     %rcx
    jmp     .lr_kloop
.lr_kdone:
    mov     40(%rbp), %r9
    lea     1(%rax), %rdx
    imul    $7, %rdx, %rdx
    lea     (%r9,%rdx,8), %r8
    movsd   (%r8), %xmm0
    movsd   8(%rbp), %xmm1            # smalldens
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, (%r8)
    movsd   32(%r8), %xmm0
    movsd   16(%rbp), %xmm1           # smallpres
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%r8)

    mov     48(%rbp), %r9
    lea     1(%rax), %rdx
    imul    $7, %rdx, %rdx
    lea     (%r9,%rdx,8), %r8
    movsd   (%r8), %xmm0
    movsd   8(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, (%r8)
    movsd   32(%r8), %xmm0
    movsd   16(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%r8)

    inc     %rax
    jmp     .lr_cloop
.lr_done:

    #######################################################################
    # Step 3+4: for each face f = 0 .. n
    #######################################################################
    xor     %rax, %rax             # f
.face_loop:
    cmp     %r12, %rax
    jg      .face_done

    mov     48(%rbp), %r9          # right base
    mov     %rax, %rdx
    imul    $7, %rdx, %rdx
    lea     (%r9,%rdx,8), %r10       # r10 = &L[0]  (right[f-1], index f)

    mov     40(%rbp), %r9          # left base
    lea     1(%rax), %rdx
    imul    $7, %rdx, %rdx
    lea     (%r9,%rdx,8), %r11       # r11 = &R[0]  (left[f], index f+1)

    movsd   0(%r10), %xmm0           # rho_L
    movsd   32(%r10), %xmm4          # p_L
    movsd   0(%r11), %xmm6           # rho_R
    movsd   32(%r11), %xmm10         # p_R

    movsd   %xmm0, %xmm12
    minsd   %xmm6, %xmm12
    minsd   %xmm4, %xmm12
    minsd   %xmm10, %xmm12
    movsd   0(%rbp), %xmm13          # tiny
    comisd  %xmm13, %xmm12
    jae     .not_tiny

    mov     %rax, %rdx
    imul    $40, %rdx, %rdx
    lea     (%rbx,%rdx), %r8
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, 0(%r8)
    movsd   %xmm0, 8(%r8)
    movsd   %xmm0, 16(%r8)
    movsd   %xmm0, 24(%r8)
    movsd   %xmm0, 32(%r8)
    jmp     .visc_check

.not_tiny:
    mov     -8(%rbp), %rsi           # scratch base pointer (use rsi freely, q no longer needed via rsi)

    movsd   0(%r10), %xmm0    # rho_L
    movsd   8(%r10), %xmm1    # u_L
    movsd   16(%r10), %xmm2   # v_L
    movsd   24(%r10), %xmm3   # w_L
    movsd   32(%r10), %xmm4   # p_L
    movsd   40(%r10), %xmm5   # gamma_L
    movsd   48(%r10), %xmm6   # re_L

    movsd   %xmm0, 0(%rsi)
    movsd   %xmm1, 8(%rsi)
    movsd   %xmm2, 16(%rsi)
    movsd   %xmm3, 24(%rsi)
    movsd   %xmm4, 32(%rsi)
    movsd   %xmm5, 40(%rsi)
    movsd   %xmm6, 48(%rsi)

    movsd   0(%r11), %xmm0    # rho_R
    movsd   8(%r11), %xmm1    # u_R
    movsd   16(%r11), %xmm2   # v_R
    movsd   24(%r11), %xmm3   # w_R
    movsd   32(%r11), %xmm4   # p_R
    movsd   40(%r11), %xmm5   # gamma_R
    movsd   48(%r11), %xmm6   # re_R

    movsd   %xmm0, 56(%rsi)
    movsd   %xmm1, 64(%rsi)
    movsd   %xmm2, 72(%rsi)
    movsd   %xmm3, 80(%rsi)
    movsd   %xmm4, 88(%rsi)
    movsd   %xmm5, 96(%rsi)
    movsd   %xmm6, 104(%rsi)

    # c_L, c_R
    movsd   40(%rsi), %xmm0
    mulsd   32(%rsi), %xmm0
    divsd   0(%rsi), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, 112(%rsi)        # c_L

    movsd   96(%rsi), %xmm0
    mulsd   88(%rsi), %xmm0
    divsd   56(%rsi), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, 120(%rsi)        # c_R

    # SL = min(u_L-c_L,u_R-c_R)
    movsd   8(%rsi), %xmm0
    subsd   112(%rsi), %xmm0
    movsd   64(%rsi), %xmm1
    subsd   120(%rsi), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, 128(%rsi)        # SL

    movsd   8(%rsi), %xmm0
    addsd   112(%rsi), %xmm0
    movsd   64(%rsi), %xmm1
    addsd   120(%rsi), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 136(%rsi)        # SR

    # U_L
    movsd   0(%rsi), %xmm0          # rho_L
    movsd   %xmm0, 144(%rsi)
    movsd   8(%rsi), %xmm1          # u_L
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 152(%rsi)
    movsd   16(%rsi), %xmm1         # v_L
    movsd   0(%rsi), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   %xmm1, 160(%rsi)
    movsd   24(%rsi), %xmm1         # w_L
    mulsd   %xmm2, %xmm1
    movsd   %xmm1, 168(%rsi)
    movsd   8(%rsi), %xmm1
    mulsd   %xmm1, %xmm1
    movsd   16(%rsi), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   24(%rsi), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    mulsd   0(%rsi), %xmm1
    mulsd   .Lc_05(%rip), %xmm1
    addsd   48(%rsi), %xmm1
    movsd   %xmm1, 176(%rsi)

    # F_L
    movsd   8(%rsi), %xmm0          # u_L
    movsd   144(%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 184(%rsi)
    movsd   152(%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   32(%rsi), %xmm1
    movsd   %xmm1, 192(%rsi)
    movsd   160(%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 200(%rsi)
    movsd   168(%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 208(%rsi)
    movsd   176(%rsi), %xmm1
    addsd   32(%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 216(%rsi)

    # U_R
    movsd   56(%rsi), %xmm0
    movsd   %xmm0, 224(%rsi)
    movsd   64(%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 232(%rsi)
    movsd   72(%rsi), %xmm1
    movsd   56(%rsi), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   %xmm1, 240(%rsi)
    movsd   80(%rsi), %xmm1
    mulsd   %xmm2, %xmm1
    movsd   %xmm1, 248(%rsi)
    movsd   64(%rsi), %xmm1
    mulsd   %xmm1, %xmm1
    movsd   72(%rsi), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   80(%rsi), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    mulsd   56(%rsi), %xmm1
    mulsd   .Lc_05(%rip), %xmm1
    addsd   104(%rsi), %xmm1
    movsd   %xmm1, 256(%rsi)

    movsd   64(%rsi), %xmm0
    movsd   224(%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 264(%rsi)
    movsd   232(%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   88(%rsi), %xmm1
    movsd   %xmm1, 272(%rsi)
    movsd   240(%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 280(%rsi)
    movsd   248(%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 288(%rsi)
    movsd   256(%rsi), %xmm1
    addsd   88(%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 296(%rsi)

    # Decide branch
    mov     %r15, %rcx
    test    %rcx, %rcx
    jz      .std_branch
    mov     (%r14,%rax,8), %rdx        # shock[f]   (cell f-1)
    lea     1(%rax), %rcx
    mov     (%r14,%rcx,8), %rcx        # shock[f+1] (cell f)
    or      %rdx, %rcx
    jz      .std_branch

    # HLL branch
    movsd   128(%rsi), %xmm0            # SL
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    ja      .hll_FL
    movsd   136(%rsi), %xmm0            # SR
    comisd  %xmm1, %xmm0
    jb      .hll_FR
    mov     %rax, %rdx
    imul    $40, %rdx, %rdx
    lea     (%rbx,%rdx), %r8
    mov     $0, %rcx
.hll_loop:
    movsd   184(%rsi,%rcx,8), %xmm2     # F_L[i]
    mulsd   136(%rsi), %xmm2            # SR*F_L
    movsd   264(%rsi,%rcx,8), %xmm3     # F_R[i]
    mulsd   128(%rsi), %xmm3            # SL*F_R
    subsd   %xmm3, %xmm2
    movsd   224(%rsi,%rcx,8), %xmm4     # U_R[i]
    subsd   144(%rsi,%rcx,8), %xmm4     # U_R-U_L
    movsd   136(%rsi), %xmm5
    mulsd   128(%rsi), %xmm5            # SR*SL
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm2
    movsd   136(%rsi), %xmm5
    subsd   128(%rsi), %xmm5             # SR-SL
    divsd   %xmm5, %xmm2
    movsd   %xmm2, (%r8,%rcx,8)
    inc     %rcx
    cmp     $5, %rcx
    jl      .hll_loop
    jmp     .visc_check

.hll_FL:
    mov     %rax, %rdx
    imul    $40, %rdx, %rdx
    lea     (%rbx,%rdx), %r8
    movsd   184(%rsi), %xmm0
    movsd   %xmm0, (%r8)
    movsd   192(%rsi), %xmm0
    movsd   %xmm0, 8(%r8)
    movsd   200(%rsi), %xmm0
    movsd   %xmm0, 16(%r8)
    movsd   208(%rsi), %xmm0
    movsd   %xmm0, 24(%r8)
    movsd   216(%rsi), %xmm0
    movsd   %xmm0, 32(%r8)
    jmp     .visc_check
.hll_FR:
    mov     %rax, %rdx
    imul    $40, %rdx, %rdx
    lea     (%rbx,%rdx), %r8
    movsd   264(%rsi), %xmm0
    movsd   %xmm0, (%r8)
    movsd   272(%rsi), %xmm0
    movsd   %xmm0, 8(%r8)
    movsd   280(%rsi), %xmm0
    movsd   %xmm0, 16(%r8)
    movsd   288(%rsi), %xmm0
    movsd   %xmm0, 24(%r8)
    movsd   296(%rsi), %xmm0
    movsd   %xmm0, 32(%r8)
    jmp     .visc_check

.std_branch:
    movsd   128(%rsi), %xmm0             # SL
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jae     .std_FL
    movsd   136(%rsi), %xmm0             # SR
    comisd  %xmm1, %xmm0
    jb      .std_FR

    # lm = rho_L*(SL-u_L); rm = rho_R*(SR-u_R)
    movsd   128(%rsi), %xmm0
    subsd   8(%rsi), %xmm0
    mulsd   0(%rsi), %xmm0
    movsd   %xmm0, 304(%rsi)            # lm

    movsd   136(%rsi), %xmm0
    subsd   64(%rsi), %xmm0
    mulsd   56(%rsi), %xmm0
    movsd   %xmm0, 312(%rsi)            # rm

    # qs = (rm*u_R - lm*u_L + p_L - p_R)/(rm-lm)
    movsd   312(%rsi), %xmm0
    mulsd   64(%rsi), %xmm0
    movsd   304(%rsi), %xmm1
    mulsd   8(%rsi), %xmm1
    subsd   %xmm1, %xmm0
    addsd   32(%rsi), %xmm0
    subsd   88(%rsi), %xmm0
    movsd   312(%rsi), %xmm1
    subsd   304(%rsi), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 320(%rsi)            # qs

    # ps = lm*(qs-u_L)+p_L
    movsd   320(%rsi), %xmm0
    subsd   8(%rsi), %xmm0
    mulsd   304(%rsi), %xmm0
    addsd   32(%rsi), %xmm0
    movsd   %xmm0, 328(%rsi)            # ps

    xorpd   %xmm1, %xmm1
    movsd   320(%rsi), %xmm0
    comisd  %xmm1, %xmm0
    jb      .pick_R

    movsd   0(%rsi), %xmm2     # rho_K
    movsd   8(%rsi), %xmm3     # u_K
    movsd   128(%rsi), %xmm4   # S
    movsd   32(%rsi), %xmm5    # p_K
    lea     144(%rsi), %r9     # U_K base
    lea     184(%rsi), %r10    # F_K base
    jmp     .star_compute
.pick_R:
    movsd   56(%rsi), %xmm2
    movsd   64(%rsi), %xmm3
    movsd   136(%rsi), %xmm4
    movsd   88(%rsi), %xmm5
    lea     224(%rsi), %r9
    lea     264(%rsi), %r10
.star_compute:
    movsd   %xmm4, %xmm6
    subsd   %xmm3, %xmm6               # nk
    movsd   %xmm4, %xmm7
    subsd   320(%rsi), %xmm7           # dk

    movsd   %xmm2, %xmm8
    mulsd   %xmm6, %xmm8
    divsd   %xmm7, %xmm8
    movsd   %xmm8, 336(%rsi)           # Us0
    movsd   %xmm8, %xmm9
    mulsd   320(%rsi), %xmm9
    movsd   %xmm9, 344(%rsi)
    movsd   16(%r9), %xmm9
    mulsd   %xmm6, %xmm9
    divsd   %xmm7, %xmm9
    movsd   %xmm9, 352(%rsi)
    movsd   24(%r9), %xmm9
    mulsd   %xmm6, %xmm9
    divsd   %xmm7, %xmm9
    movsd   %xmm9, 360(%rsi)
    movsd   32(%r9), %xmm9
    mulsd   %xmm6, %xmm9
    movsd   328(%rsi), %xmm10
    mulsd   320(%rsi), %xmm10
    addsd   %xmm10, %xmm9
    movsd   %xmm5, %xmm10
    mulsd   %xmm3, %xmm10
    subsd   %xmm10, %xmm9
    divsd   %xmm7, %xmm9
    movsd   %xmm9, 368(%rsi)            # Us4

    mov     %rax, %rdx
    imul    $40, %rdx, %rdx
    lea     (%rbx,%rdx), %r8
    mov     $0, %rcx
.star_loop:
    movsd   336(%rsi,%rcx,8), %xmm0      # Us[i]
    movsd   0(%r9,%rcx,8), %xmm1         # U_K[i]
    subsd   %xmm1, %xmm0
    mulsd   %xmm4, %xmm0                  # S*(Us-U_K)
    movsd   0(%r10,%rcx,8), %xmm1         # F_K[i]
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r8,%rcx,8)
    inc     %rcx
    cmp     $5, %rcx
    jl      .star_loop
    jmp     .visc_check

.std_FL:
    mov     %rax, %rdx
    imul    $40, %rdx, %rdx
    lea     (%rbx,%rdx), %r8
    movsd   184(%rsi), %xmm0
    movsd   %xmm0, (%r8)
    movsd   192(%rsi), %xmm0
    movsd   %xmm0, 8(%r8)
    movsd   200(%rsi), %xmm0
    movsd   %xmm0, 16(%r8)
    movsd   208(%rsi), %xmm0
    movsd   %xmm0, 24(%r8)
    movsd   216(%rsi), %xmm0
    movsd   %xmm0, 32(%r8)
    jmp     .visc_check
.std_FR:
    mov     %rax, %rdx
    imul    $40, %rdx, %rdx
    lea     (%rbx,%rdx), %r8
    movsd   264(%rsi), %xmm0
    movsd   %xmm0, (%r8)
    movsd   272(%rsi), %xmm0
    movsd   %xmm0, 8(%r8)
    movsd   280(%rsi), %xmm0
    movsd   %xmm0, 16(%r8)
    movsd   288(%rsi), %xmm0
    movsd   %xmm0, 24(%r8)
    movsd   296(%rsi), %xmm0
    movsd   %xmm0, 32(%r8)
    # fallthrough to visc_check

.visc_check:
    movsd   24(%rbp), %xmm0            # cvisc
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    je      .face_next

    mov     %rax, %rdx
    add     $2, %rdx
    imul    $7, %rdx, %rdx
    lea     (%r13,%rdx,8), %r9          # A base

    mov     %rax, %rdx
    add     $3, %rdx
    imul    $7, %rdx, %rdx
    lea     (%r13,%rdx,8), %r10         # B base

    movsd   8(%r9), %xmm1                # u_A
    movsd   8(%r10), %xmm2                # u_B
    movsd   %xmm1, %xmm3
    subsd   %xmm2, %xmm3
    xorpd   %xmm4, %xmm4
    maxsd   %xmm4, %xmm3                  # max(u_A-u_B,0)
    mulsd   %xmm0, %xmm3                   # nu

    mov     -8(%rbp), %rsi               # scratch base again (rsi may have been clobbered by calls above)

    movsd   0(%r9), %xmm4                 # rho_A
    movsd   %xmm4, 376(%rsi)
    movsd   %xmm1, %xmm5
    mulsd   %xmm4, %xmm5
    movsd   %xmm5, 384(%rsi)
    movsd   16(%r9), %xmm5
    mulsd   %xmm4, %xmm5
    movsd   %xmm5, 392(%rsi)
    movsd   24(%r9), %xmm5
    mulsd   %xmm4, %xmm5
    movsd   %xmm5, 400(%rsi)
    movsd   %xmm1, %xmm5
    mulsd   %xmm5, %xmm5
    movsd   16(%r9), %xmm6
    mulsd   %xmm6, %xmm6
    addsd   %xmm6, %xmm5
    movsd   24(%r9), %xmm6
    mulsd   %xmm6, %xmm6
    addsd   %xmm6, %xmm5
    mulsd   %xmm4, %xmm5
    mulsd   .Lc_05(%rip), %xmm5
    addsd   48(%r9), %xmm5
    movsd   %xmm5, 408(%rsi)             # C_A[4]

    movsd   0(%r10), %xmm4
    movsd   %xmm4, 416(%rsi)
    movsd   %xmm2, %xmm5
    mulsd   %xmm4, %xmm5
    movsd   %xmm5, 424(%rsi)
    movsd   16(%r10), %xmm5
    mulsd   %xmm4, %xmm5
    movsd   %xmm5, 432(%rsi)
    movsd   24(%r10), %xmm5
    mulsd   %xmm4, %xmm5
    movsd   %xmm5, 440(%rsi)
    movsd   %xmm2, %xmm5
    mulsd   %xmm5, %xmm5
    movsd   16(%r10), %xmm6
    mulsd   %xmm6, %xmm6
    addsd   %xmm6, %xmm5
    movsd   24(%r10), %xmm6
    mulsd   %xmm6, %xmm6
    addsd   %xmm6, %xmm5
    mulsd   %xmm4, %xmm5
    mulsd   .Lc_05(%rip), %xmm5
    addsd   48(%r10), %xmm5
    movsd   %xmm5, 448(%rsi)             # C_B[4]

    mov     %rax, %rdx
    imul    $40, %rdx, %rdx
    lea     (%rbx,%rdx), %r8
    mov     $0, %rcx
.visc_loop:
    movsd   376(%rsi,%rcx,8), %xmm4
    movsd   416(%rsi,%rcx,8), %xmm5
    subsd   %xmm5, %xmm4
    mulsd   %xmm3, %xmm4
    movsd   (%r8,%rcx,8), %xmm5
    addsd   %xmm4, %xmm5
    movsd   %xmm5, (%r8,%rcx,8)
    inc     %rcx
    cmp     $5, %rcx
    jl      .visc_loop

.face_next:
    inc     %rax
    jmp     .face_loop
.face_done:

    mov     %rbp, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size ni_faceflux, .-ni_faceflux

    .section .rodata
    .align 8
.Lc_1e_99:      .double 1e-99
.Lc_1e_36:      .double 1e-36
.Lc_085:        .double 0.85
.Lc_075:        .double 0.75
.Lc_10:         .double 10.0
.Lc_2:          .double 2.0
.Lc_1:          .double 1.0
.Lc_7:          .double 7.0
.Lc_11:         .double 11.0
.Lc_5:          .double 5.0
.Lc_4:          .double 4.0
.Lc_3:          .double 3.0
.Lc_13_12:      .double 1.0833333333333333
.Lc_025:        .double 0.25
.Lc_01:         .double 0.1
.Lc_06:         .double 0.6
.Lc_03:         .double 0.3
.Lc_05:         .double 0.5
.Lc_1_6:        .double 0.16666666666666666
    .align 16
.Lc_signmask:   .quad 0x8000000000000000, 0x0
.Lc_absmask:    .quad 0x7FFFFFFFFFFFFFFF, 0x0
