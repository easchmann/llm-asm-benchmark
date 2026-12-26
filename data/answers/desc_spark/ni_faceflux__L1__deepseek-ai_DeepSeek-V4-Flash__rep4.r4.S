    .text
    .globl ni_faceflux
    .type ni_faceflux, @function

# Constants in .rodata
    .section .rodata
    .align 16
.L_abs_mask:    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.L_1e99:        .double 1e-99
.L_1e36:        .double 1e-36
.L_1d:          .double 1.0
.L_0d:          .double 0.0
.L_0p85:        .double 0.85
.L_0p10:        .double 0.10
.L_0p75:        .double 0.75
.L_0p50:        .double 0.50
.L_2d:          .double 2.0
.L_3d:          .double 3.0
.L_4d:          .double 4.0
.L_5d:          .double 5.0
.L_6d:          .double 6.0
.L_7d:          .double 7.0
.L_11d:         .double 11.0
.L_13d12:       .double 1.0833333333333333
.L_0p25:        .double 0.25
.L_0p1:         .double 0.1
.L_0p3:         .double 0.3
.L_0p6:         .double 0.6
.L_0p5:         .double 0.5
.L_1p0:         .double 1.0

    .text

ni_faceflux:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Save arguments
    mov     %rdi, %r15          # n
    mov     %rsi, %r12          # q
    mov     %rdx, %r13          # shock
    mov     %rcx, %r14          # hybrid
    # xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc (passed in regs)
    movsd   %xmm0, -8(%rbp)     # tiny
    movsd   %xmm1, -16(%rbp)    # smalldens
    movsd   %xmm2, -24(%rbp)    # smallpres
    movsd   %xmm3, -32(%rbp)    # cvisc
    mov     %r8, %rbx           # flux pointer (6th arg in r8)

    # Validate: n >= 1, but we don't check.

    # Allocate arrays:
    #   flat:   (n+2) doubles
    #   left:   7*(n+1) doubles
    #   right:  7*(n+1) doubles
    lea     8(%r15), %rax       # n+2
    shl     $3, %rax            # (n+2)*8 = flat_bytes
    mov     %rax, %rcx
    lea     7(%r15), %rdx       # 7*(n+1)
    imul    $8, %rdx, %rdx      # 56*(n+1) = one state array bytes
    lea     (%rax,%rdx), %rsi   # flat + left
    lea     (%rsi,%rdx), %r10   # total = flat + 2*state
    mov     %rsp, %rdi
    sub     %r10, %rsp
    and     $-16, %rsp

    # Pointers
    mov     %rsp, %r8           # flat
    lea     (%r8,%rax), %r9     # left
    lea     (%r9,%rdx), %r10    # right

    # ============ STEP 1: Flattening coefficients ============
    # c = -1 .. n, store flat[c+2]
    mov     $-1, %rax
.L_flat_loop:
    cmp     %r15, %rax
    jg      .L_flat_done

    lea     3(%rax), %rcx       # q_idx = c+3
    imul    $7, %rcx, %rcx      # 7*q_idx

    # Load p values
    movsd   4*8(%r12,%rcx,8), %xmm0   # p[c]
    movsd   4*8+56(%r12,%rcx,8), %xmm1 # p[c+1]
    movsd   4*8-56(%r12,%rcx,8), %xmm2 # p[c-1]
    movsd   4*8+112(%r12,%rcx,8), %xmm3 # p[c+2]
    movsd   4*8-112(%r12,%rcx,8), %xmm4 # p[c-2]

    # d1 = |p[c+1] - p[c-1]|
    movapd  %xmm1, %xmm5
    subsd   %xmm2, %xmm5
    andpd   .L_abs_mask(%rip), %xmm5

    # d2 = |p[c+2] - p[c-2]|
    movapd  %xmm3, %xmm6
    subsd   %xmm4, %xmm6
    andpd   .L_abs_mask(%rip), %xmm6

    # b = d1 / max(d2, 1e-99)
    movsd   .L_1e99(%rip), %xmm7
    maxsd   %xmm7, %xmm6
    movapd  %xmm5, %xmm8        # save d1
    divsd   %xmm6, %xmm5        # b

    # z = d1 / (gamma[c] * p[c])
    movsd   5*8(%r12,%rcx,8), %xmm6   # gamma[c]
    mulsd   %xmm0, %xmm6
    divsd   %xmm6, %xmm8        # z = d1/(gamma*p)

    # a = max(0, min(1, (0.85-b)/0.10))
    movsd   .L_0p85(%rip), %xmm6
    subsd   %xmm5, %xmm6
    divsd   .L_0p10(%rip), %xmm6
    movsd   .L_1d(%rip), %xmm7
    minsd   %xmm7, %xmm6
    movsd   .L_0d(%rip), %xmm7
    maxsd   %xmm7, %xmm6        # a

    # g = 1
    movsd   .L_1d(%rip), %xmm7

    # check u[c+1] < u[c]
    movsd   1*8(%r12,%rcx,8), %xmm9     # u[c]
    movsd   1*8+56(%r12,%rcx,8), %xmm10 # u[c+1]
    comisd  %xmm9, %xmm10
    jae     2f

    # g = max(a, min(1, (0.75-z)/0.50))
    movsd   .L_0p75(%rip), %xmm0
    subsd   %xmm8, %xmm0
    divsd   .L_0p50(%rip), %xmm0
    movsd   .L_1d(%rip), %xmm1
    minsd   %xmm1, %xmm0
    maxsd   %xmm6, %xmm0
    movapd  %xmm0, %xmm7
2:
    # flat[c] = min(1, g)
    movsd   .L_1d(%rip), %xmm0
    minsd   %xmm7, %xmm0

    lea     2(%rax), %rsi
    movsd   %xmm0, (%r8,%rsi,8)

    inc     %rax
    jmp     .L_flat_loop
.L_flat_done:

    # ============ STEP 2: Face states ============
    mov     $-1, %rax
.L_cell_loop:
    cmp     %r15, %rax
    jg      .L_cell_done

    # Save c
    mov     %rax, -40(%rbp)
    lea     3(%rax), %rcx       # q_idx
    imul    $7, %rcx, %rcx
    mov     %rcx, -48(%rbp)     # q offset = 7*q_idx

    # flat[c] in xmm15
    lea     2(%rax), %rsi
    movsd   (%r8,%rsi,8), %xmm15

    # Loop k = 0..6
    xor     %r11d, %r11d
.L_k_loop:
    cmp     $7, %r11d
    jge     .L_k_done

    # Load s0..s4
    mov     -48(%rbp), %rcx
    add     %r11d, %ecx
    movsd   -112(%r12,%rcx,8), %xmm0   # s0
    movsd   -56(%r12,%rcx,8), %xmm1    # s1
    movsd   0(%r12,%rcx,8), %xmm2      # s2
    movsd   56(%r12,%rcx,8), %xmm3     # s3
    movsd   112(%r12,%rcx,8), %xmm4    # s4

    # Save to stack
    movsd   %xmm0, -56(%rbp)
    movsd   %xmm1, -64(%rbp)
    movsd   %xmm2, -72(%rbp)
    movsd   %xmm3, -80(%rbp)
    movsd   %xmm4, -88(%rbp)

    # Compute R1 = (2*s0 - 7*s1 + 11*s2)/6
    movsd   -56(%rbp), %xmm5
    addsd   %xmm5, %xmm5        # 2*s0
    movsd   -64(%rbp), %xmm6
    mulsd   .L_7d(%rip), %xmm6
    subsd   %xmm6, %xmm5
    movsd   -72(%rbp), %xmm6
    mulsd   .L_11d(%rip), %xmm6
    addsd   %xmm6, %xmm5
    divsd   .L_6d(%rip), %xmm5
    movsd   %xmm5, -96(%rbp)    # R1

    # R2 = (-s1 + 5*s2 + 2*s3)/6
    movsd   .L_0d(%rip), %xmm5
    subsd   -64(%rbp), %xmm5    # -s1
    movsd   -72(%rbp), %xmm6
    mulsd   .L_5d(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   -80(%rbp), %xmm6
    mulsd   .L_2d(%rip), %xmm6
    addsd   %xmm6, %xmm5
    divsd   .L_6d(%rip), %xmm5
    movsd   %xmm5, -104(%rbp)   # R2

    # R3 = (2*s2 + 5*s3 - s4)/6
    movsd   -72(%rbp), %xmm5
    addsd   %xmm5, %xmm5        # 2*s2
    movsd   -80(%rbp), %xmm6
    mulsd   .L_5d(%rip), %xmm6
    addsd   %xmm6, %xmm5
    subsd   -88(%rbp), %xmm5    # -s4
    divsd   .L_6d(%rip), %xmm5
    movsd   %xmm5, -112(%rbp)   # R3

    # L1 = (-s0 + 5*s1 + 2*s2)/6
    movsd   .L_0d(%rip), %xmm5
    subsd   -56(%rbp), %xmm5    # -s0
    movsd   -64(%rbp), %xmm6
    mulsd   .L_5d(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   -72(%rbp), %xmm6
    mulsd   .L_2d(%rip), %xmm6
    addsd   %xmm6, %xmm5
    divsd   .L_6d(%rip), %xmm5
    movsd   %xmm5, -120(%rbp)   # L1

    # L2 = (2*s1 + 5*s2 - s3)/6
    movsd   -64(%rbp), %xmm5
    addsd   %xmm5, %xmm5        # 2*s1
    movsd   -72(%rbp), %xmm6
    mulsd   .L_5d(%rip), %xmm6
    addsd   %xmm6, %xmm5
    subsd   -80(%rbp), %xmm5    # -s3
    divsd   .L_6d(%rip), %xmm5
    movsd   %xmm5, -128(%rbp)   # L2

    # L3 = (11*s2 - 7*s3 + 2*s4)/6
    movsd   -72(%rbp), %xmm5
    mulsd   .L_11d(%rip), %xmm5
    movsd   -80(%rbp), %xmm6
    mulsd   .L_7d(%rip), %xmm6
    subsd   %xmm6, %xmm5
    movsd   -88(%rbp), %xmm6
    mulsd   .L_2d(%rip), %xmm6
    addsd   %xmm6, %xmm5
    divsd   .L_6d(%rip), %xmm5
    movsd   %xmm5, -136(%rbp)   # L3

    # Compute b1,b2,b3
    # b1 = 13/12*(s0-2*s1+s2)^2 + 0.25*(s0-4*s1+3*s2)^2
    movsd   -56(%rbp), %xmm5
    movsd   -64(%rbp), %xmm6
    addsd   %xmm6, %xmm6        # 2*s1
    subsd   %xmm6, %xmm5
    addsd   -72(%rbp), %xmm5    # s0-2*s1+s2
    mulsd   %xmm5, %xmm5
    mulsd   .L_13d12(%rip), %xmm5
    movsd   -56(%rbp), %xmm6
    movsd   -64(%rbp), %xmm7
    mulsd   .L_4d(%rip), %xmm7
    subsd   %xmm7, %xmm6
    movsd   -72(%rbp), %xmm7
    mulsd   .L_3d(%rip), %xmm7
    addsd   %xmm7, %xmm6        # s0-4*s1+3*s2
    mulsd   %xmm6, %xmm6
    mulsd   .L_0p25(%rip), %xmm6
    addsd   %xmm6, %xmm5        # b1
    movsd   %xmm5, -144(%rbp)

    # b2 = 13/12*(s1-2*s2+s3)^2 + 0.25*(s1-s3)^2
    movsd   -64(%rbp), %xmm5
    movsd   -72(%rbp), %xmm6
    addsd   %xmm6, %xmm6        # 2*s2
    subsd   %xmm6, %xmm5
    addsd   -80(%rbp), %xmm5    # s1-2*s2+s3
    mulsd   %xmm5, %xmm5
    mulsd   .L_13d12(%rip), %xmm5
    movsd   -64(%rbp), %xmm6
    subsd   -80(%rbp), %xmm6    # s1-s3
    mulsd   %xmm6, %xmm6
    mulsd   .L_0p25(%rip), %xmm6
    addsd   %xmm6, %xmm5        # b2
    movsd   %xmm5, -152(%rbp)

    # b3 = 13/12*(s2-2*s3+s4)^2 + 0.25*(3*s2-4*s3+s4)^2
    movsd   -72(%rbp), %xmm5
    movsd   -80(%rbp), %xmm6
    addsd   %xmm6, %xmm6        # 2*s3
    subsd   %xmm6, %xmm5
    addsd   -88(%rbp), %xmm5    # s2-2*s3+s4
    mulsd   %xmm5, %xmm5
    mulsd   .L_13d12(%rip), %xmm5
    movsd   -72(%rbp), %xmm6
    mulsd   .L_3d(%rip), %xmm6
    movsd   -80(%rbp), %xmm7
    mulsd   .L_4d(%rip), %xmm7
    subsd   %xmm7, %xmm6
    addsd   -88(%rbp), %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .L_0p25(%rip), %xmm6
    addsd   %xmm6, %xmm5        # b3
    movsd   %xmm5, -160(%rbp)

    # tau = |b1 - b3|
    movsd   -144(%rbp), %xmm5
    movsd   -160(%rbp), %xmm6
    subsd   %xmm6, %xmm5
    andpd   .L_abs_mask(%rip), %xmm5
    movsd   %xmm5, -168(%rbp)

    # ck = 1 + tau/(bk+1e-36) for k=1,2,3
    movsd   -144(%rbp), %xmm5
    addsd   .L_1e36(%rip), %xmm5
    movsd   -168(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    addsd   .L_1d(%rip), %xmm6
    movsd   %xmm6, -176(%rbp)   # c1

    movsd   -152(%rbp), %xmm5
    addsd   .L_1e36(%rip), %xmm5
    movsd   -168(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    addsd   .L_1d(%rip), %xmm6
    movsd   %xmm6, -184(%rbp)   # c2

    movsd   -160(%rbp), %xmm5
    addsd   .L_1e36(%rip), %xmm5
    movsd   -168(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    addsd   .L_1d(%rip), %xmm6
    movsd   %xmm6, -192(%rbp)   # c3

    # Right weights: w1r=0.1*c1, w2r=0.6*c2, w3r=0.3*c3
    movsd   -176(%rbp), %xmm0
    mulsd   .L_0p1(%rip), %xmm0 # w1r
    movsd   -184(%rbp), %xmm1
    mulsd   .L_0p6(%rip), %xmm1 # w2r
    movsd   -192(%rbp), %xmm2
    mulsd   .L_0p3(%rip), %xmm2 # w3r

    # sum_r
    movapd  %xmm0, %xmm3
    addsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3

    # r = (w1r*R1 + w2r*R2 + w3r*R3)/sum_r
    movsd   -96(%rbp), %xmm4    # R1
    mulsd   %xmm0, %xmm4
    movsd   -104(%rbp), %xmm5   # R2
    mulsd   %xmm1, %xmm5
    addsd   %xmm5, %xmm4
    movsd   -112(%rbp), %xmm5   # R3
    mulsd   %xmm2, %xmm5
    addsd   %xmm5, %xmm4
    divsd   %xmm3, %xmm4
    movsd   %xmm4, -200(%rbp)   # r

    # Left weights: w1l=0.3*c1, w2l=0.6*c2, w3l=0.1*c3
    movsd   -176(%rbp), %xmm0
    mulsd   .L_0p3(%rip), %xmm0
    movsd   -184(%rbp), %xmm1
    mulsd   .L_0p6(%rip), %xmm1
    movsd   -192(%rbp), %xmm2
    mulsd   .L_0p1(%rip), %xmm2

    movapd  %xmm0, %xmm3
    addsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3

    # l = (w1l*L1 + w2l*L2 + w3l*L3)/sum_l
    movsd   -120(%rbp), %xmm4   # L1
    mulsd   %xmm0, %xmm4
    movsd   -128(%rbp), %xmm5   # L2
    mulsd   %xmm1, %xmm5
    addsd   %xmm5, %xmm4
    movsd   -136(%rbp), %xmm5   # L3
    mulsd   %xmm2, %xmm5
    addsd   %xmm5, %xmm4
    divsd   %xmm3, %xmm4
    movsd   %xmm4, -208(%rbp)   # l

    # l = flat*l + (1-flat)*s2 ; r = flat*r + (1-flat)*s2
    movsd   -72(%rbp), %xmm0    # s2
    movapd  %xmm15, %xmm1       # flat
    movsd   .L_1d(%rip), %xmm2
    subsd   %xmm1, %xmm2        # 1-flat

    movsd   -208(%rbp), %xmm3
    mulsd   %xmm1, %xmm3
    movapd  %xmm0, %xmm4
    mulsd   %xmm2, %xmm4
    addsd   %xmm4, %xmm3
    movsd   %xmm3, -208(%rbp)

    movsd   -200(%rbp), %xmm3
    mulsd   %xmm1, %xmm3
    movapd  %xmm0, %xmm4
    mulsd   %xmm2, %xmm4
    addsd   %xmm4, %xmm3
    movsd   %xmm3, -200(%rbp)

    # if (r-s2)*(s2-l) <= 0: l=s2, r=s2
    movsd   -200(%rbp), %xmm4
    subsd   %xmm0, %xmm4        # r-s2
    movapd  %xmm0, %xmm5
    subsd   -208(%rbp), %xmm5   # s2-l
    mulsd   %xmm5, %xmm4
    movsd   .L_0d(%rip), %xmm5
    comisd  %xmm5, %xmm4
    ja      1f
    movsd   %xmm0, -200(%rbp)
    movsd   %xmm0, -208(%rbp)
1:

    # Store to left[c][k] and right[c][k]
    mov     -40(%rbp), %rax
    lea     1(%rax), %rcx       # c+1
    imul    $7, %rcx, %rcx
    add     %r11d, %ecx
    movsd   -208(%rbp), %xmm0
    movsd   %xmm0, (%r9,%rcx,8)
    movsd   -200(%rbp), %xmm0
    movsd   %xmm0, (%r10,%rcx,8)

    inc     %r11d
    jmp     .L_k_loop
.L_k_done:

    # Apply density/pressure clamps
    mov     -40(%rbp), %rax
    lea     1(%rax), %rcx
    imul    $7, %rcx, %rcx

    movsd   -16(%rbp), %xmm0    # smalldens
    movsd   (%r9,%rcx,8), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, (%r9,%rcx,8)
    movsd   (%r10,%rcx,8), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, (%r10,%rcx,8)

    movsd   -24(%rbp), %xmm0    # smallpres
    lea     4(%rcx), %rdx
    movsd   (%r9,%rdx,8), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, (%r9,%rdx,8)
    movsd   (%r10,%rdx,8), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, (%r10,%rdx,8)

    mov     -40(%rbp), %rax
    inc     %rax
    jmp     .L_cell_loop
.L_cell_done:

    # ============ STEP 3: Riemann flux ============
    mov     $0, %rax            # f
.L_face_loop:
    cmp     %r15, %rax
    jg      .L_face_done

    # L = right[f-1] => right array index = (f-1)+1 = f
    # R = left[f]    => left array index = f+1
    mov     %rax, %rcx          # f
    mov     %rcx, %rdx          # L_index = f
    lea     1(%rcx), %rsi       # R_index = f+1
    imul    $7, %rcx, %rcx      # L_offset
    imul    $7, %rsi, %rsi      # R_offset

    # Check tiny condition
    movsd   (%r10,%rcx,8), %xmm0    # L rho
    movsd   (%r9,%rsi,8), %xmm1     # R rho
    movsd   4*8(%r10,%rcx,8), %xmm2 # L p
    movsd   4*8(%r9,%rsi,8), %xmm3  # R p

    movapd  %xmm0, %xmm4
    minsd   %xmm1, %xmm4
    movapd  %xmm2, %xmm5
    minsd   %xmm3, %xmm5
    movapd  %xmm4, %xmm6
    minsd   %xmm5, %xmm6
    movsd   -8(%rbp), %xmm7    # tiny
    comisd  %xmm7, %xmm6
    jae     .L_not_tiny

    # Zero flux
    mov     %rax, %rcx
    imul    $5, %rcx, %rcx
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%rbx,%rcx,8)
    movsd   %xmm0, 8(%rbx,%rcx,8)
    movsd   %xmm0, 16(%rbx,%rcx,8)
    movsd   %xmm0, 24(%rbx,%rcx,8)
    movsd   %xmm0, 32(%rbx,%rcx,8)
    jmp     .L_face_loop_inc

.L_not_tiny:
    # Compute sound speeds
    movsd   5*8(%r10,%rcx,8), %xmm4   # gamma_L
    mulsd   %xmm2, %xmm4
    divsd   %xmm0, %xmm4
    sqrtsd  %xmm4, %xmm4        # c_L

    movsd   5*8(%r9,%rsi,8), %xmm5    # gamma_R
    mulsd   %xmm3, %xmm5
    divsd   %xmm1, %xmm5
    sqrtsd  %xmm5, %xmm5        # c_R

    movsd   1*8(%r10,%rcx,8), %xmm6   # u_L
    movsd   1*8(%r9,%rsi,8), %xmm7    # u_R

    # SL = min(u_L-c_L, u_R-c_R)
    movapd  %xmm6, %xmm8
    subsd   %xmm4, %xmm8
    movapd  %xmm7, %xmm9
    subsd   %xmm5, %xmm9
    minsd   %xmm9, %xmm8

    # SR = max(u_L+c_L, u_R+c_R)
    movapd  %xmm6, %xmm9
    addsd   %xmm4, %xmm9
    movapd  %xmm7, %xmm10
    addsd   %xmm5, %xmm10
    maxsd   %xmm10, %xmm9

    # Save SL, SR
    movsd   %xmm8, -216(%rbp)
    movsd   %xmm9, -224(%rbp)

    # Construct U_L, F_L
    movsd   0*8(%r10,%rcx,8), %xmm0   # rho_L
    movsd   1*8(%r10,%rcx,8), %xmm1   # u_L
    movsd   2*8(%r10,%rcx,8), %xmm2   # v_L
    movsd   3*8(%r10,%rcx,8), %xmm3   # w_L
    movsd   4*8(%r10,%rcx,8), %xmm4   # p_L
    movsd   6*8(%r10,%rcx,8), %xmm5   # re_L

    # U_L[0] = rho
    movapd  %xmm0, %xmm10
    # U_L[1] = rho*u
    movapd  %xmm0, %xmm11
    mulsd   %xmm1, %xmm11
    # U_L[2] = rho*v
    movapd  %xmm0, %xmm12
    mulsd   %xmm2, %xmm12
    # U_L[3] = rho*w
    movapd  %xmm0, %xmm13
    mulsd   %xmm3, %xmm13
    # U_L[4] = 0.5*rho*(u^2+v^2+w^2)+re
    movapd  %xmm1, %xmm14
    mulsd   %xmm1, %xmm14
    movapd  %xmm2, %xmm15
    mulsd   %xmm2, %xmm15
    addsd   %xmm15, %xmm14
    movapd  %xmm3, %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm14
    movapd  %xmm0, %xmm6
    mulsd   %xmm14, %xmm6
    mulsd   .L_0p5(%rip), %xmm6
    addsd   %xmm5, %xmm6
    movapd  %xmm6, %xmm14       # U_L[4]

    # Save U_L
    movsd   %xmm10, -232(%rbp)
    movsd   %xmm11, -240(%rbp)
    movsd   %xmm12, -248(%rbp)
    movsd   %xmm13, -256(%rbp)
    movsd   %xmm14, -264(%rbp)

    # F_L
    movapd  %xmm11, %xmm8       # F[0]=rho*u
    movapd  %xmm11, %xmm9
    mulsd   %xmm1, %xmm9
    addsd   %xmm4, %xmm9        # F[1]
    movapd  %xmm12, %xmm5
    mulsd   %xmm1, %xmm5        # F[2]
    movapd  %xmm13, %xmm6
    mulsd   %xmm1, %xmm6        # F[3]
    movapd  %xmm14, %xmm7
    addsd   %xmm4, %xmm7
    mulsd   %xmm1, %xmm7        # F[4]

    movsd   %xmm8, -272(%rbp)
    movsd   %xmm9, -280(%rbp)
    movsd   %xmm5, -288(%rbp)
    movsd   %xmm6, -296(%rbp)
    movsd   %xmm7, -304(%rbp)

    # Construct U_R, F_R
    movsd   0*8(%r9,%rsi,8), %xmm0    # rho_R
    movsd   1*8(%r9,%rsi,8), %xmm1    # u_R
    movsd   2*8(%r9,%rsi,8), %xmm2    # v_R
    movsd   3*8(%r9,%rsi,8), %xmm3    # w_R
    movsd   4*8(%r9,%rsi,8), %xmm4    # p_R
    movsd   6*8(%r9,%rsi,8), %xmm5    # re_R

    movapd  %xmm0, %xmm10       # U_R[0]
    movapd  %xmm0, %xmm11
    mulsd   %xmm1, %xmm11       # U_R[1]
    movapd  %xmm0, %xmm12
    mulsd   %xmm2, %xmm12       # U_R[2]
    movapd  %xmm0, %xmm13
    mulsd   %xmm3, %xmm13       # U_R[3]
    movapd  %xmm1, %xmm14
    mulsd   %xmm1, %xmm14
    movapd  %xmm2, %xmm15
    mulsd   %xmm2, %xmm15
    addsd   %xmm15, %xmm14
    movapd  %xmm3, %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm14
    movapd  %xmm0, %xmm6
    mulsd   %xmm14, %xmm6
    mulsd   .L_0p5(%rip), %xmm6
    addsd   %xmm5, %xmm6
    movapd  %xmm6, %xmm14       # U_R[4]

    movsd   %xmm10, -312(%rbp)
    movsd   %xmm11, -320(%rbp)
    movsd   %xmm12, -328(%rbp)
    movsd   %xmm13, -336(%rbp)
    movsd   %xmm14, -344(%rbp)

    # F_R
    movapd  %xmm11, %xmm8       # F[0]
    movapd  %xmm11, %xmm9
    mulsd   %xmm1, %xmm9
    addsd   %xmm4, %xmm9        # F[1]
    movapd  %xmm12, %xmm5
    mulsd   %xmm1, %xmm5        # F[2]
    movapd  %xmm13, %xmm6
    mulsd   %xmm1, %xmm6        # F[3]
    movapd  %xmm14, %xmm7
    addsd   %xmm4, %xmm7
    mulsd   %xmm1, %xmm7        # F[4]

    movsd   %xmm8, -352(%rbp)
    movsd   %xmm9, -360(%rbp)
    movsd   %xmm5, -368(%rbp)
    movsd   %xmm6, -376(%rbp)
    movsd   %xmm7, -384(%rbp)

    # Check hybrid
    cmp     $0, %r14d
    je      .L_no_hybrid

    # Check shock[f] and shock[f+1] (cells f-1 and f)
    mov     %rax, %rcx          # f
    mov     (%r13,%rcx,8), %rdx
    mov     8(%r13,%rcx,8), %rcx
    or      %rdx, %rcx
    je      .L_no_hybrid

    # Hybrid HLLC
    movsd   -216(%rbp), %xmm8   # SL
    movsd   -224(%rbp), %xmm9   # SR

    movsd   .L_0d(%rip), %xmm0
    comisd  %xmm0, %xmm8
    jbe     .L_not_SL_pos
    # SL > 0: F = F_L
    mov     %rax, %rcx
    imul    $5, %rcx, %rcx
    movsd   -272(%rbp), %xmm0
    movsd   %xmm0, (%rbx,%rcx,8)
    movsd   -280(%rbp), %xmm0
    movsd   %xmm0, 8(%rbx,%rcx,8)
    movsd   -288(%rbp), %xmm0
    movsd   %xmm0, 16(%rbx,%rcx,8)
    movsd   -296(%rbp), %xmm0
    movsd   %xmm0, 24(%rbx,%rcx,8)
    movsd   -304(%rbp), %xmm0
    movsd   %xmm0, 32(%rbx,%rcx,8)
    jmp     .L_artificial_visc

.L_not_SL_pos:
    movsd   .L_0d(%rip), %xmm0
    comisd  %xmm9, %xmm0
    jbe     .L_not_SR_neg
    # SR < 0: F = F_R
    mov     %rax, %rcx
    imul    $5, %rcx, %rcx
    movsd   -352(%rbp), %xmm0
    movsd   %xmm0, (%rbx,%rcx,8)
    movsd   -360(%rbp), %xmm0
    movsd   %xmm0, 8(%rbx,%rcx,8)
    movsd   -368(%rbp), %xmm0
    movsd   %xmm0, 16(%rbx,%rcx,8)
    movsd   -376(%rbp), %xmm0
    movsd   %xmm0, 24(%rbx,%rcx,8)
    movsd   -384(%rbp), %xmm0
    movsd   %xmm0, 32(%rbx,%rcx,8)
    jmp     .L_artificial_visc

.L_not_SR_neg:
    # HLLC formula
    # F = (SR*F_L - SL*F_R + SR*SL*(U_R-U_L)) / (SR-SL)
    movsd   -216(%rbp), %xmm8   # SL
    movsd   -224(%rbp), %xmm9   # SR
    movapd  %xmm9, %xmm10
    subsd   %xmm8, %xmm10       # SR-SL

    xor     %ecx, %ecx
.L_hllc_loop:
    cmp     $5, %ecx
    jge     .L_hllc_done
    mov     %ecx, %edx
    imul    $8, %edx, %edx
    # FL = stack offset -272+edx
    lea    -272(%rbp), %rsi
    movsd   (%rsi,%rdx), %xmm0  # F_L
    lea    -352(%rbp), %rsi
    movsd   (%rsi,%rdx), %xmm1  # F_R
    lea    -312(%rbp), %rsi
    movsd   (%rsi,%rdx), %xmm2  # U_R
    lea    -232(%rbp), %rsi
    movsd   (%rsi,%rdx), %xmm3  # U_L
    # term = SR*F_L - SL*F_R + SR*SL*(U_R-U_L)
    movapd  %xmm9, %xmm4
    mulsd   %xmm0, %xmm4
    movapd  %xmm8, %xmm5
    mulsd   %xmm1, %xmm5
    subsd   %xmm5, %xmm4
    movapd  %xmm9, %xmm5
    mulsd   %xmm8, %xmm5
    movapd  %xmm2, %xmm6
    subsd   %xmm3, %xmm6
    mulsd   %xmm5, %xmm6
    addsd   %xmm6, %xmm4
    divsd   %xmm10, %xmm4
    mov     %rax, %rsi
    imul    $5, %rsi, %rsi
    add     %ecx, %esi
    movsd   %xmm4, (%rbx,%rsi,8)
    inc     %ecx
    jmp     .L_hllc_loop
.L_hllc_done:
    jmp     .L_artificial_visc

.L_no_hybrid:
    # Non-hybrid HLL
    movsd   -216(%rbp), %xmm8   # SL
    movsd   -224(%rbp), %xmm9   # SR

    movsd   .L_0d(%rip), %xmm0
    comisd  %xmm0, %xmm8
    jae     .L_SL_ge_0
    # SL < 0
    movsd   .L_0d(%rip), %xmm0
    comisd  %xmm9, %xmm0
    jae     .L_no_SR_neg
    # SR < 0: F = F_R
    mov     %rax, %rcx
    imul    $5, %rcx, %rcx
    movsd   -352(%rbp), %xmm0
    movsd   %xmm0, (%rbx,%rcx,8)
    movsd   -360(%rbp), %xmm0
    movsd   %xmm0, 8(%rbx,%rcx,8)
    movsd   -368(%rbp), %xmm0
    movsd   %xmm0, 16(%rbx,%rcx,8)
    movsd   -376(%rbp), %xmm0
    movsd   %xmm0, 24(%rbx,%rcx,8)
    movsd   -384(%rbp), %xmm0
    movsd   %xmm0, 32(%rbx,%rcx,8)
    jmp     .L_artificial_visc

.L_no_SR_neg:
    # SL <= 0 <= SR: use approximate Riemann solver
    # Need L and R states (we already have indices)
    mov     %rax, %rcx          # f
    mov     %rcx, %rdx          # L_idx = f
    lea     1(%rcx), %rsi       # R_idx = f+1
    imul    $7, %rcx, %rcx
    imul    $7, %rsi, %rsi

    movsd   (%r10,%rcx,8), %xmm0    # rho_L
    movsd   1*8(%r10,%rcx,8), %xmm1 # u_L
    movsd   4*8(%r10,%rcx,8), %xmm2 # p_L
    movsd   (%r9,%rsi,8), %xmm3     # rho_R
    movsd   1*8(%r9,%rsi,8), %xmm4  # u_R
    movsd   4*8(%r9,%rsi,8), %xmm5  # p_R

    # lm = rho_L*(SL-u_L)
    movsd   -216(%rbp), %xmm8   # SL
    movapd  %xmm8, %xmm6
    subsd   %xmm1, %xmm6
    mulsd   %xmm0, %xmm6        # lm

    # rm = rho_R*(SR-u_R)
    movsd   -224(%rbp), %xmm7   # SR
    movapd  %xmm7, %xmm9
    subsd   %xmm4, %xmm9
    mulsd   %xmm3, %xmm9        # rm

    # qs = (rm*u_R - lm*u_L + p_L - p_R) / (rm-lm)
    movapd  %xmm9, %xmm10
    mulsd   %xmm4, %xmm10
    movapd  %xmm6, %xmm11
    mulsd   %xmm1, %xmm11
    subsd   %xmm11, %xmm10
    addsd   %xmm2, %xmm10
    subsd   %xmm5, %xmm10
    movapd  %xmm9, %xmm11
    subsd   %xmm6, %xmm11       # rm-lm
    divsd   %xmm11, %xmm10      # qs

    # ps = lm*(qs-u_L)+p_L
    movapd  %xmm10, %xmm11
    subsd   %xmm1, %xmm11
    mulsd   %xmm6, %xmm11
    addsd   %xmm2, %xmm11       # ps

    # Determine K side
    movsd   .L_0d(%rip), %xmm0
    comisd  %xmm0, %xmm10
    jl      .L_choose_R
    # K=L, S=SL
    movapd  %xmm8, %xmm12       # S
    movsd   0*8(%r10,%rcx,8), %xmm13  # rho_K
    movsd   1*8(%r10,%rcx,8), %xmm14  # u_K
    movsd   2*8(%r10,%rcx,8), %xmm15  # v_K
    movsd   3*8(%r10,%rcx,8), %xmm16  # w_K
    movsd   6*8(%r10,%rcx,8), %xmm17  # re_K
    movsd   4*8(%r10,%rcx,8), %xmm18  # p_K
    jmp     .L_K_ready

.L_choose_R:
    movapd  %xmm7, %xmm12       # S=SR
    movsd   0*8(%r9,%rsi,8), %xmm13   # rho_K
    movsd   1*8(%r9,%rsi,8), %xmm14   # u_K
    movsd   2*8(%r9,%rsi,8), %xmm15   # v_K
    movsd   3*8(%r9,%rsi,8), %xmm16   # w_K
    movsd   6*8(%r9,%rsi,8), %xmm17   # re_K
    movsd   4*8(%r9,%rsi,8), %xmm18   # p_K

.L_K_ready:
    # nk = S-u_K ; dk = S-qs
    movapd  %xmm12, %xmm0
    subsd   %xmm14, %xmm0       # nk
    movapd  %xmm12, %xmm1
    subsd   %xmm10, %xmm1       # dk

    # Us[0] = rho_K*nk/dk
    movapd  %xmm13, %xmm2
    mulsd   %xmm0, %xmm2
    divsd   %xmm1, %xmm2        # Us0

    # Us[1] = rho_K*nk/dk*qs
    mulsd   %xmm10, %xmm2
    movapd  %xmm2, %xmm3        # Us1

    # Us[2] = U_K[2]*nk/dk  where U_K[2]=rho_K*v_K
    movapd  %xmm13, %xmm4
    mulsd   %xmm15, %xmm4       # rho*v
    mulsd   %xmm0, %xmm4
    divsd   %xmm1, %xmm4        # Us2

    # Us[3] = U_K[3]*nk/dk
    movapd  %xmm13, %xmm5
    mulsd   %xmm16, %xmm5
    mulsd   %xmm0, %xmm5
    divsd   %xmm1, %xmm5        # Us3

    # Us[4] = (U_K[4]*nk + ps*qs - p_K*u_K)/dk
    movapd  %xmm14, %xmm6
    mulsd   %xmm14, %xmm6
    movapd  %xmm15, %xmm7
    mulsd   %xmm15, %xmm7
    addsd   %xmm7, %xmm6
    movapd  %xmm16, %xmm7
    mulsd   %xmm16, %xmm7
    addsd   %xmm7, %xmm6
    movapd  %xmm13, %xmm7
    mulsd   %xmm6, %xmm7
    mulsd   .L_0p5(%rip), %xmm7
    addsd   %xmm17, %xmm7       # U_K[4]
    mulsd   %xmm0, %xmm7
    movapd  %xmm11, %xmm6
    mulsd   %xmm10, %xmm6       # ps*qs
    addsd   %xmm6, %xmm7
    movapd  %xmm18, %xmm6
    mulsd   %xmm14, %xmm6       # p_K*u_K
    subsd   %xmm6, %xmm7
    divsd   %xmm1, %xmm7        # Us4

    # Need U_K vector
    # U_K[0]=rho_K, U_K[1]=rho_K*u_K, U_K[2]=rho_K*v_K, U_K[3]=rho_K*w_K, U_K[4]=...
    movapd  %xmm13, %xmm20
    movapd  %xmm13, %xmm21
    mulsd   %xmm14, %xmm21
    movapd  %xmm13, %xmm22
    mulsd   %xmm15, %xmm22
    movapd  %xmm13, %xmm23
    mulsd   %xmm16, %xmm23

    # F = F_K + S*(Us - U_K)
    # Need F_K (U_K*u_K with p addition)
    # Component 0: U_K0*u_K
    movapd  %xmm20, %xmm0
    mulsd   %xmm14, %xmm0
    movapd  %xmm0, %xmm1        # F_K0
    # Component 1: U_K1*u_K + p_K
    movapd  %xmm21, %xmm0
    mulsd   %xmm14, %xmm0
    addsd   %xmm18, %xmm0       # F_K1
    # Component 2: U_K2*u_K
    movapd  %xmm22, %xmm0
    mulsd   %xmm14, %xmm0       # F_K2
    # Component 3: U_K3*u_K
    movapd  %xmm23, %xmm0
    mulsd   %xmm14, %xmm0       # F_K3
    # Component 4: (U_K4+p_K)*u_K
    movapd  %xmm7, %xmm0        # U_K4 (reuse)
    addsd   %xmm18, %xmm0
    mulsd   %xmm14, %xmm0       # F_K4

    # Now compute F = F_K + S*(Us-U_K) for each component
    # Component 0
    movapd  %xmm2, %xmm6
    subsd   %xmm20, %xmm6
    mulsd   %xmm12, %xmm6
    addsd   %xmm1, %xmm6
    movapd  %xmm6, -392(%rbp)
    # Component 1
    movapd  %xmm3, %xmm6
    subsd   %xmm21, %xmm6
    mulsd   %xmm12, %xmm6
    addsd   %xmm0, %xmm6
    movapd  %xmm6, -400(%rbp)
    # Component 2
    movapd  %xmm4, %xmm6
    subsd   %xmm22, %xmm6
    mulsd   %xmm12, %xmm6
    addsd   %xmm0, %xmm6
    movapd  %xmm6, -408(%rbp)
    # Component 3
    movapd  %xmm5, %xmm6
    subsd   %xmm23, %xmm6
    mulsd   %xmm12, %xmm6
    addsd   %xmm0, %xmm6
    movapd  %xmm6, -416(%rbp)
    # Component 4
    movapd  %xmm7, %xmm6
    subsd   %xmm14, %xmm6       # U_K4 - U_K4? Actually need U_K4 - something.
    # This needs U_K4 stored; let's just use the formula with saved values
    # We have U_K4 in xmm7, but we overwrote it. Let's simplify by recomputing:
    movapd  %xmm14, %xmm6
    mulsd   %xmm14, %xmm6
    movapd  %xmm15, %xmm2
    mulsd   %xmm15, %xmm2
    addsd   %xmm2, %xmm6
    movapd  %xmm16, %xmm2
    mulsd   %xmm16, %xmm2
    addsd   %xmm2, %xmm6
    movapd  %xmm13, %xmm2
    mulsd   %xmm6, %xmm2
    mulsd   .L_0p5(%rip), %xmm2
    addsd   %xmm17, %xmm2       # U_K4
    movapd  %xmm2, %xmm6
    subsd   %xmm2, %xmm6        # zero - wrong
    # We need Us4 - U_K4
    movapd  %xmm2, %xmm6
    movapd  %xmm7, %xmm0        # Us4
    subsd   %xmm2, %xmm0
    mulsd   %xmm12, %xmm0
    addsd   %xmm0, %xmm6
    movapd  %xmm6, -424(%rbp)

    # Store flux
    mov     %rax, %rcx
    imul    $5, %rcx, %rcx
    movsd   -392(%rbp), %xmm0
    movsd   %xmm0, (%rbx,%rcx,8)
    movsd   -400(%rbp), %xmm0
    movsd   %xmm0, 8(%rbx,%rcx,8)
    movsd   -408(%rbp), %xmm0
    movsd   %xmm0, 16(%rbx,%rcx,8)
    movsd   -416(%rbp), %xmm0
    movsd   %xmm0, 24(%rbx,%rcx,8)
    movsd   -424(%rbp), %xmm0
    movsd   %xmm0, 32(%rbx,%rcx,8)
    jmp     .L_artificial_visc

.L_SL_ge_0:
    # SL >= 0: F = F_L
    mov     %rax, %rcx
    imul    $5, %rcx, %rcx
    movsd   -272(%rbp), %xmm0
    movsd   %xmm0, (%rbx,%rcx,8)
    movsd   -280(%rbp), %xmm0
    movsd   %xmm0, 8(%rbx,%rcx,8)
    movsd   -288(%rbp), %xmm0
    movsd   %xmm0, 16(%rbx,%rcx,8)
    movsd   -296(%rbp), %xmm0
    movsd   %xmm0, 24(%rbx,%rcx,8)
    movsd   -304(%rbp), %xmm0
    movsd   %xmm0, 32(%rbx,%rcx,8)
    jmp     .L_artificial_visc

.L_no_hybrid_done:
    jmp     .L_artificial_visc

.L_artificial_visc:
    # cvisc check
    movsd   -32(%rbp), %xmm0
    movsd   .L_0d(%rip), %xmm1
    comisd  %xmm1, %xmm0
    je      .L_face_loop_inc

    # A = cell f-1, B = cell f (indices in q)
    mov     %rax, %rcx          # f
    lea     3(%rcx), %rdx       # q offset for cell f-1 = (f-1)+3 = f+2? Wait:
    # cell index: f-1 -> q index = (f-1)+3 = f+2
    # cell index: f   -> q index = f+3
    lea     2(%rcx), %rsi       # q_idx_A = f+2 (f-1+3)
    lea     3(%rcx), %rdi       # q_idx_B = f+3
    imul    $7, %rsi, %rsi
    imul    $7, %rdi, %rdi

    # nu = cvisc * max(u_A - u_B, 0)
    movsd   1*8(%r12,%rsi,8), %xmm2   # u_A
    movsd   1*8(%r12,%rdi,8), %xmm3   # u_B
    movapd  %xmm2, %xmm4
    subsd   %xmm3, %xmm4
    movsd   .L_0d(%rip), %xmm5
    maxsd   %xmm5, %xmm4        # max(u_A-u_B,0)
    mulsd   %xmm0, %xmm4        # nu

    # Compute C_A and C_B
    # C_X = (rho, rho*u, rho*v, rho*w, 0.5*rho*(u^2+v^2+w^2)+re)
    movsd   0*8(%r12,%rsi,8), %xmm5   # rho_A
    movsd   1*8(%r12,%rsi,8), %xmm6   # u_A
    movsd   2*8(%r12,%rsi,8), %xmm7   # v_A
    movsd   3*8(%r12,%rsi,8), %xmm8   # w_A
    movsd   6*8(%r12,%rsi,8), %xmm9   # re_A

    movapd  %xmm5, %xmm10       # C_A0
    movapd  %xmm5, %xmm11
    mulsd   %xmm6, %xmm11       # C_A1
    movapd  %xmm5, %xmm12
    mulsd   %xmm7, %xmm12       # C_A2
    movapd  %xmm5, %xmm13
    mulsd   %xmm8, %xmm13       # C_A3
    movapd  %xmm6, %xmm14
    mulsd   %xmm6, %xmm14
    movapd  %xmm7, %xmm15
    mulsd   %xmm7, %xmm15
    addsd   %xmm15, %xmm14
    movapd  %xmm8, %xmm15
    mulsd   %xmm8, %xmm15
    addsd   %xmm15, %xmm14
    movapd  %xmm5, %xmm15
    mulsd   %xmm14, %xmm15
    mulsd   .L_0p5(%rip), %xmm15
    addsd   %xmm9, %xmm15       # C_A4

    movsd   0*8(%r12,%rdi,8), %xmm5   # rho_B
    movsd   1*8(%r12,%rdi,8), %xmm6   # u_B
    movsd   2*8(%r12,%rdi,8), %xmm7   # v_B
    movsd   3*8(%r12,%rdi,8), %xmm8   # w_B
    movsd   6*8(%r12,%rdi,8), %xmm9   # re_B

    movapd  %xmm5, %xmm16       # C_B0
    movapd  %xmm5, %xmm17
    mulsd   %xmm6, %xmm17       # C_B1
    movapd  %xmm5, %xmm18
    mulsd   %xmm7, %xmm18       # C_B2
    movapd  %xmm5, %xmm19
    mulsd   %xmm8, %xmm19       # C_B3
    movapd  %xmm6, %xmm14
    mulsd   %xmm6, %xmm14
    movapd  %xmm7, %xmm15
    mulsd   %xmm7, %xmm15
    addsd   %xmm15, %xmm14
    movapd  %xmm8, %xmm15
    mulsd   %xmm8, %xmm15
    addsd   %xmm15, %xmm14
    movapd  %xmm5, %xmm15
    mulsd   %xmm14, %xmm15
    mulsd   .L_0p5(%rip), %xmm15
    addsd   %xmm9, %xmm15       # C_B4

    # F = F + nu*(C_A - C_B) for each component
    mov     %rax, %rcx
    imul    $5, %rcx, %rcx
    # comp 0
    movapd  %xmm10, %xmm0
    subsd   %xmm16, %xmm0
    mulsd   %xmm4, %xmm0
    addsd   (%rbx,%rcx,8), %xmm0
    movsd   %xmm0, (%rbx,%rcx,8)
    # comp 1
    movapd  %xmm11, %xmm0
    subsd   %xmm17, %xmm0
    mulsd   %xmm4, %xmm0
    addsd   8(%rbx,%rcx,8), %xmm0
    movsd   %xmm0, 8(%rbx,%rcx,8)
    # comp 2
    movapd  %xmm12, %xmm0
    subsd   %xmm18, %xmm0
    mulsd   %xmm4, %xmm0
    addsd   16(%rbx,%rcx,8), %xmm0
    movsd   %xmm0, 16(%rbx,%rcx,8)
    # comp 3
    movapd  %xmm13, %xmm0
    subsd   %xmm19, %xmm0
    mulsd   %xmm4, %xmm0
    addsd   24(%rbx,%rcx,8), %xmm0
    movsd   %xmm0, 24(%rbx,%rcx,8)
    # comp 4
    movapd  %xmm15, %xmm0
    subsd   %xmm15, %xmm0       # C_A4-C_B4
    mulsd   %xmm4, %xmm0
    addsd   32(%rbx,%rcx,8), %xmm0
    movsd   %xmm0, 32(%rbx,%rcx,8)

.L_face_loop_inc:
    inc     %rax
    jmp     .L_face_loop
.L_face_done:

    # Restore stack
    mov     %rbp, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size ni_faceflux, .-ni_faceflux
