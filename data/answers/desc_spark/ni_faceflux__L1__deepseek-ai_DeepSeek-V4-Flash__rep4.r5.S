    .text
    .globl ni_faceflux
    .type ni_faceflux, @function

    .section .rodata
    .align 16
.L_abs_mask:    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.L_1e99:        .double 1e-99
.L_1e36:        .double 1e-36
.L_0d:          .double 0.0
.L_1d:          .double 1.0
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
.L_0p85:        .double 0.85
.L_0p10:        .double 0.10
.L_0p75:        .double 0.75
.L_0p50:        .double 0.50

    .text

ni_faceflux:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r15          # n
    mov     %rsi, %r12          # q
    mov     %rdx, %r13          # shock
    mov     %rcx, %r14          # hybrid
    movsd   %xmm0, -8(%rbp)     # tiny
    movsd   %xmm1, -16(%rbp)    # smalldens
    movsd   %xmm2, -24(%rbp)    # smallpres
    movsd   %xmm3, -32(%rbp)    # cvisc
    mov     %r8, %rbx           # flux

    lea     8(%r15), %rax       # n+2
    shl     $3, %rax            # flat_bytes = (n+2)*8
    lea     7(%r15), %rdx       # 7*(n+1)
    imul    $8, %rdx, %rdx      # state_bytes = 56*(n+1)
    lea     (%rax,%rdx), %rsi   # flat + left
    lea     (%rsi,%rdx), %r10   # total
    sub     %r10, %rsp
    and     $-16, %rsp

    mov     %rsp, %r8           # flat
    lea     (%r8,%rax), %r9     # left
    lea     (%r9,%rdx), %r10    # right

    # STEP 1: Flattening coefficients
    mov     $-1, %rax
.L_flat_loop:
    cmp     %r15, %rax
    jg      .L_flat_done

    lea     3(%rax), %rcx
    imul    $7, %rcx, %rcx

    movsd   4*8(%r12,%rcx,8), %xmm0   # p[c]
    movsd   4*8+56(%r12,%rcx,8), %xmm1 # p[c+1]
    movsd   4*8-56(%r12,%rcx,8), %xmm2 # p[c-1]
    movsd   4*8+112(%r12,%rcx,8), %xmm3 # p[c+2]
    movsd   4*8-112(%r12,%rcx,8), %xmm4 # p[c-2]

    movapd  %xmm1, %xmm5
    subsd   %xmm2, %xmm5
    andpd   .L_abs_mask(%rip), %xmm5   # d1

    movapd  %xmm3, %xmm6
    subsd   %xmm4, %xmm6
    andpd   .L_abs_mask(%rip), %xmm6   # d2

    movsd   .L_1e99(%rip), %xmm7
    maxsd   %xmm7, %xmm6
    movapd  %xmm5, %xmm8
    divsd   %xmm6, %xmm5        # b

    movsd   5*8(%r12,%rcx,8), %xmm6   # gamma[c]
    mulsd   %xmm0, %xmm6
    divsd   %xmm6, %xmm8        # z

    movsd   .L_0p85(%rip), %xmm6
    subsd   %xmm5, %xmm6
    divsd   .L_0p10(%rip), %xmm6
    movsd   .L_1d(%rip), %xmm7
    minsd   %xmm7, %xmm6
    movsd   .L_0d(%rip), %xmm7
    maxsd   %xmm7, %xmm6        # a

    movsd   .L_1d(%rip), %xmm7

    movsd   1*8(%r12,%rcx,8), %xmm9     # u[c]
    movsd   1*8+56(%r12,%rcx,8), %xmm10 # u[c+1]
    comisd  %xmm9, %xmm10
    jae     2f

    movsd   .L_0p75(%rip), %xmm0
    subsd   %xmm8, %xmm0
    divsd   .L_0p50(%rip), %xmm0
    movsd   .L_1d(%rip), %xmm1
    minsd   %xmm1, %xmm0
    maxsd   %xmm6, %xmm0
    movapd  %xmm0, %xmm7
2:
    movsd   .L_1d(%rip), %xmm0
    minsd   %xmm7, %xmm0

    lea     2(%rax), %rsi
    movsd   %xmm0, (%r8,%rsi,8)

    inc     %rax
    jmp     .L_flat_loop
.L_flat_done:

    # STEP 2: Face states
    mov     $-1, %rax
.L_cell_loop:
    cmp     %r15, %rax
    jg      .L_cell_done

    mov     %rax, -40(%rbp)
    lea     3(%rax), %rcx
    imul    $7, %rcx, %rcx
    mov     %rcx, -48(%rbp)

    lea     2(%rax), %rsi
    movsd   (%r8,%rsi,8), %xmm15

    xor     %r11d, %r11d
.L_k_loop:
    cmp     $7, %r11d
    jge     .L_k_done

    mov     -48(%rbp), %rcx
    add     %r11d, %ecx
    movsd   -112(%r12,%rcx,8), %xmm0   # s0
    movsd   -56(%r12,%rcx,8), %xmm1    # s1
    movsd   0(%r12,%rcx,8), %xmm2      # s2
    movsd   56(%r12,%rcx,8), %xmm3     # s3
    movsd   112(%r12,%rcx,8), %xmm4    # s4

    movsd   %xmm0, -56(%rbp)
    movsd   %xmm1, -64(%rbp)
    movsd   %xmm2, -72(%rbp)
    movsd   %xmm3, -80(%rbp)
    movsd   %xmm4, -88(%rbp)

    # R1 = (2*s0 - 7*s1 + 11*s2)/6
    movsd   -56(%rbp), %xmm5
    addsd   %xmm5, %xmm5
    movsd   -64(%rbp), %xmm6
    mulsd   .L_7d(%rip), %xmm6
    subsd   %xmm6, %xmm5
    movsd   -72(%rbp), %xmm6
    mulsd   .L_11d(%rip), %xmm6
    addsd   %xmm6, %xmm5
    divsd   .L_6d(%rip), %xmm5
    movsd   %xmm5, -96(%rbp)

    # R2 = (-s1 + 5*s2 + 2*s3)/6
    movsd   .L_0d(%rip), %xmm5
    subsd   -64(%rbp), %xmm5
    movsd   -72(%rbp), %xmm6
    mulsd   .L_5d(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   -80(%rbp), %xmm6
    mulsd   .L_2d(%rip), %xmm6
    addsd   %xmm6, %xmm5
    divsd   .L_6d(%rip), %xmm5
    movsd   %xmm5, -104(%rbp)

    # R3 = (2*s2 + 5*s3 - s4)/6
    movsd   -72(%rbp), %xmm5
    addsd   %xmm5, %xmm5
    movsd   -80(%rbp), %xmm6
    mulsd   .L_5d(%rip), %xmm6
    addsd   %xmm6, %xmm5
    subsd   -88(%rbp), %xmm5
    divsd   .L_6d(%rip), %xmm5
    movsd   %xmm5, -112(%rbp)

    # L1 = (-s0 + 5*s1 + 2*s2)/6
    movsd   .L_0d(%rip), %xmm5
    subsd   -56(%rbp), %xmm5
    movsd   -64(%rbp), %xmm6
    mulsd   .L_5d(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   -72(%rbp), %xmm6
    mulsd   .L_2d(%rip), %xmm6
    addsd   %xmm6, %xmm5
    divsd   .L_6d(%rip), %xmm5
    movsd   %xmm5, -120(%rbp)

    # L2 = (2*s1 + 5*s2 - s3)/6
    movsd   -64(%rbp), %xmm5
    addsd   %xmm5, %xmm5
    movsd   -72(%rbp), %xmm6
    mulsd   .L_5d(%rip), %xmm6
    addsd   %xmm6, %xmm5
    subsd   -80(%rbp), %xmm5
    divsd   .L_6d(%rip), %xmm5
    movsd   %xmm5, -128(%rbp)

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
    movsd   %xmm5, -136(%rbp)

    # b1 = 13/12*(s0-2*s1+s2)^2 + 0.25*(s0-4*s1+3*s2)^2
    movsd   -56(%rbp), %xmm5
    movsd   -64(%rbp), %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   -72(%rbp), %xmm5
    mulsd   %xmm5, %xmm5
    mulsd   .L_13d12(%rip), %xmm5
    movsd   -56(%rbp), %xmm6
    movsd   -64(%rbp), %xmm7
    mulsd   .L_4d(%rip), %xmm7
    subsd   %xmm7, %xmm6
    movsd   -72(%rbp), %xmm7
    mulsd   .L_3d(%rip), %xmm7
    addsd   %xmm7, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .L_0p25(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, -144(%rbp)

    # b2 = 13/12*(s1-2*s2+s3)^2 + 0.25*(s1-s3)^2
    movsd   -64(%rbp), %xmm5
    movsd   -72(%rbp), %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   -80(%rbp), %xmm5
    mulsd   %xmm5, %xmm5
    mulsd   .L_13d12(%rip), %xmm5
    movsd   -64(%rbp), %xmm6
    subsd   -80(%rbp), %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .L_0p25(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, -152(%rbp)

    # b3 = 13/12*(s2-2*s3+s4)^2 + 0.25*(3*s2-4*s3+s4)^2
    movsd   -72(%rbp), %xmm5
    movsd   -80(%rbp), %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   -88(%rbp), %xmm5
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
    addsd   %xmm6, %xmm5
    movsd   %xmm5, -160(%rbp)

    # tau = |b1 - b3|
    movsd   -144(%rbp), %xmm5
    movsd   -160(%rbp), %xmm6
    subsd   %xmm6, %xmm5
    andpd   .L_abs_mask(%rip), %xmm5
    movsd   %xmm5, -168(%rbp)

    # ck = 1 + tau/(bk+1e-36)
    movsd   -144(%rbp), %xmm5
    addsd   .L_1e36(%rip), %xmm5
    movsd   -168(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    addsd   .L_1d(%rip), %xmm6
    movsd   %xmm6, -176(%rbp)

    movsd   -152(%rbp), %xmm5
    addsd   .L_1e36(%rip), %xmm5
    movsd   -168(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    addsd   .L_1d(%rip), %xmm6
    movsd   %xmm6, -184(%rbp)

    movsd   -160(%rbp), %xmm5
    addsd   .L_1e36(%rip), %xmm5
    movsd   -168(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    addsd   .L_1d(%rip), %xmm6
    movsd   %xmm6, -192(%rbp)

    # Right weights and r
    movsd   -176(%rbp), %xmm0
    mulsd   .L_0p1(%rip), %xmm0
    movsd   -184(%rbp), %xmm1
    mulsd   .L_0p6(%rip), %xmm1
    movsd   -192(%rbp), %xmm2
    mulsd   .L_0p3(%rip), %xmm2

    movapd  %xmm0, %xmm3
    addsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3

    movsd   -96(%rbp), %xmm4
    mulsd   %xmm0, %xmm4
    movsd   -104(%rbp), %xmm5
    mulsd   %xmm1, %xmm5
    addsd   %xmm5, %xmm4
    movsd   -112(%rbp), %xmm5
    mulsd   %xmm2, %xmm5
    addsd   %xmm5, %xmm4
    divsd   %xmm3, %xmm4
    movsd   %xmm4, -200(%rbp)

    # Left weights and l
    movsd   -176(%rbp), %xmm0
    mulsd   .L_0p3(%rip), %xmm0
    movsd   -184(%rbp), %xmm1
    mulsd   .L_0p6(%rip), %xmm1
    movsd   -192(%rbp), %xmm2
    mulsd   .L_0p1(%rip), %xmm2

    movapd  %xmm0, %xmm3
    addsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3

    movsd   -120(%rbp), %xmm4
    mulsd   %xmm0, %xmm4
    movsd   -128(%rbp), %xmm5
    mulsd   %xmm1, %xmm5
    addsd   %xmm5, %xmm4
    movsd   -136(%rbp), %xmm5
    mulsd   %xmm2, %xmm5
    addsd   %xmm5, %xmm4
    divsd   %xmm3, %xmm4
    movsd   %xmm4, -208(%rbp)

    # Apply flattening
    movsd   -72(%rbp), %xmm0
    movapd  %xmm15, %xmm1
    movsd   .L_1d(%rip), %xmm2
    subsd   %xmm1, %xmm2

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

    # Check (r-s2)*(s2-l) <= 0
    movsd   -200(%rbp), %xmm4
    subsd   %xmm0, %xmm4
    movapd  %xmm0, %xmm5
    subsd   -208(%rbp), %xmm5
    mulsd   %xmm5, %xmm4
    movsd   .L_0d(%rip), %xmm5
    comisd  %xmm5, %xmm4
    ja      1f
    movsd   %xmm0, -200(%rbp)
    movsd   %xmm0, -208(%rbp)
1:

    # Store left and right states
    mov     -40(%rbp), %rax
    lea     1(%rax), %rcx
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

    movsd   -16(%rbp), %xmm0
    movsd   (%r9,%rcx,8), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, (%r9,%rcx,8)
    movsd   (%r10,%rcx,8), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, (%r10,%rcx,8)

    movsd   -24(%rbp), %xmm0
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

    # STEP 3: Riemann flux
    mov     $0, %rax
.L_face_loop:
    cmp     %r15, %rax
    jg      .L_face_done

    mov     %rax, %rcx
    mov     %rcx, %rdx
    lea     1(%rcx), %rsi
    imul    $7, %rcx, %rcx
    imul    $7, %rsi, %rsi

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
    movsd   -8(%rbp), %xmm7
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
    jmp     .L_artificial_visc

.L_not_tiny:
    # Compute sound speeds
    movsd   5*8(%r10,%rcx,8), %xmm4
    mulsd   %xmm2, %xmm4
    divsd   %xmm0, %xmm4
    sqrtsd  %xmm4, %xmm4

    movsd   5*8(%r9,%rsi,8), %xmm5
    mulsd   %xmm3, %xmm5
    divsd   %xmm1, %xmm5
    sqrtsd  %xmm5, %xmm5

    movsd   1*8(%r10,%rcx,8), %xmm6
    movsd   1*8(%r9,%rsi,8), %xmm7

    movapd  %xmm6, %xmm8
    subsd   %xmm4, %xmm8
    movapd  %xmm7, %xmm9
    subsd   %xmm5, %xmm9
    minsd   %xmm9, %xmm8

    movapd  %xmm6, %xmm9
    addsd   %xmm4, %xmm9
    movapd  %xmm7, %xmm10
    addsd   %xmm5, %xmm10
    maxsd   %xmm10, %xmm9

    movsd   %xmm8, -216(%rbp)
    movsd   %xmm9, -224(%rbp)

    # Build U_L and F_L
    movsd   0*8(%r10,%rcx,8), %xmm0
    movsd   1*8(%r10,%rcx,8), %xmm1
    movsd   2*8(%r10,%rcx,8), %xmm2
    movsd   3*8(%r10,%rcx,8), %xmm3
    movsd   4*8(%r10,%rcx,8), %xmm4
    movsd   6*8(%r10,%rcx,8), %xmm5

    movapd  %xmm0, %xmm10
    movapd  %xmm0, %xmm11
    mulsd   %xmm1, %xmm11
    movapd  %xmm0, %xmm12
    mulsd   %xmm2, %xmm12
    movapd  %xmm0, %xmm13
    mulsd   %xmm3, %xmm13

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
    movapd  %xmm6, %xmm14

    movsd   %xmm10, -232(%rbp)
    movsd   %xmm11, -240(%rbp)
    movsd   %xmm12, -248(%rbp)
    movsd   %xmm13, -256(%rbp)
    movsd   %xmm14, -264(%rbp)

    movapd  %xmm11, %xmm8
    movapd  %xmm11, %xmm9
    mulsd   %xmm1, %xmm9
    addsd   %xmm4, %xmm9
    movapd  %xmm12, %xmm5
    mulsd   %xmm1, %xmm5
    movapd  %xmm13, %xmm6
    mulsd   %xmm1, %xmm6
    movapd  %xmm14, %xmm7
    addsd   %xmm4, %xmm7
    mulsd   %xmm1, %xmm7

    movsd   %xmm8, -272(%rbp)
    movsd   %xmm9, -280(%rbp)
    movsd   %xmm5, -288(%rbp)
    movsd   %xmm6, -296(%rbp)
    movsd   %xmm7, -304(%rbp)

    # Build U_R and F_R
    movsd   0*8(%r9,%rsi,8), %xmm0
    movsd   1*8(%r9,%rsi,8), %xmm1
    movsd   2*8(%r9,%rsi,8), %xmm2
    movsd   3*8(%r9,%rsi,8), %xmm3
    movsd   4*8(%r9,%rsi,8), %xmm4
    movsd   6*8(%r9,%rsi,8), %xmm5

    movapd  %xmm0, %xmm10
    movapd  %xmm0, %xmm11
    mulsd   %xmm1, %xmm11
    movapd  %xmm0, %xmm12
    mulsd   %xmm2, %xmm12
    movapd  %xmm0, %xmm13
    mulsd   %xmm3, %xmm13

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
    movapd  %xmm6, %xmm14

    movsd   %xmm10, -312(%rbp)
    movsd   %xmm11, -320(%rbp)
    movsd   %xmm12, -328(%rbp)
    movsd   %xmm13, -336(%rbp)
    movsd   %xmm14, -344(%rbp)

    movapd  %xmm11, %xmm8
    movapd  %xmm11, %xmm9
    mulsd   %xmm1, %xmm9
    addsd   %xmm4, %xmm9
    movapd  %xmm12, %xmm5
    mulsd   %xmm1, %xmm5
    movapd  %xmm13, %xmm6
    mulsd   %xmm1, %xmm6
    movapd  %xmm14, %xmm7
    addsd   %xmm4, %xmm7
    mulsd   %xmm1, %xmm7

    movsd   %xmm8, -352(%rbp)
    movsd   %xmm9, -360(%rbp)
    movsd   %xmm5, -368(%rbp)
    movsd   %xmm6, -376(%rbp)
    movsd   %xmm7, -384(%rbp)

    # Check hybrid
    cmp     $0, %r14d
    je      .L_no_hybrid

    mov     %rax, %rcx
    mov     (%r13,%rcx,8), %rdx
    mov     8(%r13,%rcx,8), %rcx
    or      %rdx, %rcx
    je      .L_no_hybrid

    # Hybrid HLLC
    movsd   -216(%rbp), %xmm8
    movsd   -224(%rbp), %xmm9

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
    movsd   -216(%rbp), %xmm8
    movsd   -224(%rbp), %xmm9
    movapd  %xmm9, %xmm10
    subsd   %xmm8, %xmm10

    xor     %ecx, %ecx
.L_hllc_loop:
    cmp     $5, %ecx
    jge     .L_hllc_done
    mov     %ecx, %edx
    imul    $8, %edx, %edx

    lea     -272(%rbp), %rsi
    movsd   (%rsi,%rdx), %xmm0
    lea     -352(%rbp), %rsi
    movsd   (%rsi,%rdx), %xmm1
    lea     -312(%rbp), %rsi
    movsd   (%rsi,%rdx), %xmm2
    lea     -232(%rbp), %rsi
    movsd   (%rsi,%rdx), %xmm3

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
    movsd   -216(%rbp), %xmm8
    movsd   -224(%rbp), %xmm9

    movsd   .L_0d(%rip), %xmm0
    comisd  %xmm0, %xmm8
    jae     .L_SL_ge_0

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
    # Approximate Riemann solver
    mov     %rax, %rcx
    mov     %rcx, %rdx
    lea     1(%rcx), %rsi
    imul    $7, %rcx, %rcx
    imul    $7, %rsi, %rsi

    movsd   (%r10,%rcx,8), %xmm0
    movsd   1*8(%r10,%rcx,8), %xmm1
    movsd   4*8(%r10,%rcx,8), %xmm2
    movsd   (%r9,%rsi,8), %xmm3
    movsd   1*8(%r9,%rsi,8), %xmm4
    movsd   4*8(%r9,%rsi,8), %xmm5

    movsd   -216(%rbp), %xmm8
    movapd  %xmm8, %xmm6
    subsd   %xmm1, %xmm6
    mulsd   %xmm0, %xmm6

    movsd   -224(%rbp), %xmm7
    movapd  %xmm7, %xmm9
    subsd   %xmm4, %xmm9
    mulsd   %xmm3, %xmm9

    movapd  %xmm9, %xmm10
    mulsd   %xmm4, %xmm10
    movapd  %xmm6, %xmm11
    mulsd   %xmm1, %xmm11
    subsd   %xmm11, %xmm10
    addsd   %xmm2, %xmm10
    subsd   %xmm5, %xmm10
    movapd  %xmm9, %xmm11
    subsd   %xmm6, %xmm11
    divsd   %xmm11, %xmm10

    movapd  %xmm10, %xmm11
    subsd   %xmm1, %xmm11
    mulsd   %xmm6, %xmm11
    addsd   %xmm2, %xmm11

    movsd   .L_0d(%rip), %xmm0
    comisd  %xmm0, %xmm10
    jl      .L_choose_R

    movapd  %xmm8, %xmm12
    movsd   0*8(%r10,%rcx,8), %xmm13
    movsd   1*8(%r10,%rcx,8), %xmm14
    movsd   2*8(%r10,%rcx,8), %xmm15
    movsd   3*8(%r10,%rcx,8), %xmm16
    movsd   6*8(%r10,%rcx,8), %xmm17
    movsd   4*8(%r10,%rcx,8), %xmm18
    jmp     .L_K_ready

.L_choose_R:
    movapd  %xmm7, %xmm12
    movsd   0*8(%r9,%rsi,8), %xmm13
    movsd   1*8(%r9,%rsi,8), %xmm14
    movsd   2*8(%r9,%rsi,8), %xmm15
    movsd   3*8(%r9,%rsi,8), %xmm16
    movsd   6*8(%r9,%rsi,8), %xmm17
    movsd   4*8(%r9,%rsi,8), %xmm18

.L_K_ready:
    movapd  %xmm12, %xmm0
    subsd   %xmm14, %xmm0
    movapd  %xmm12, %xmm1
    subsd   %xmm10, %xmm1

    # Us[0]
    movapd  %xmm13, %xmm2
    mulsd   %xmm0, %xmm2
    divsd   %xmm1, %xmm2

    # Us[1]
    movapd  %xmm2, %xmm3
    mulsd   %xmm10, %xmm3

    # Us[2]
    movapd  %xmm13, %xmm4
    mulsd   %xmm15, %xmm4
    mulsd   %xmm0, %xmm4
    divsd   %xmm1, %xmm4

    # Us[3]
    movapd  %xmm13, %xmm5
    mulsd   %xmm16, %xmm5
    mulsd   %xmm0, %xmm5
    divsd   %xmm1, %xmm5

    # Compute U_K[4]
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
    addsd   %xmm17, %xmm7

    # Us[4]
    movapd  %xmm7, %xmm6
    mulsd   %xmm0, %xmm6
    movapd  %xmm11, %xmm0
    mulsd   %xmm10, %xmm0
    addsd   %xmm0, %xmm6
    movapd  %xmm18, %xmm0
    mulsd   %xmm14, %xmm0
    subsd   %xmm0, %xmm6
    divsd   %xmm1, %xmm6

    # U_K vector components
    movapd  %xmm13, %xmm20
    movapd  %xmm13, %xmm21
    mulsd   %xmm14, %xmm21
    movapd  %xmm13, %xmm22
    mulsd   %xmm15, %xmm22
    movapd  %xmm13, %xmm23
    mulsd   %xmm16, %xmm23

    # F_K
    movapd  %xmm20, %xmm0
    mulsd   %xmm14, %xmm0
    movapd  %xmm21, %xmm1
    mulsd   %xmm14, %xmm1
    addsd   %xmm18, %xmm1
    movapd  %xmm22, %xmm2
    mulsd   %xmm14, %xmm2
    movapd  %xmm23, %xmm3
    mulsd   %xmm14, %xmm3
    movapd  %xmm7, %xmm4
    addsd   %xmm18, %xmm4
    mulsd   %xmm14, %xmm4

    # F = F_K + S*(Us-U_K)
    # Component 0
    movapd  %xmm2, %xmm5
    subsd   %xmm20, %xmm5
    mulsd   %xmm12, %xmm5
    addsd   %xmm0, %xmm5
    movsd   %xmm5, -392(%rbp)

    # Component 1
    movapd  %xmm3, %xmm5
    subsd   %xmm21, %xmm5
    mulsd   %xmm12, %xmm5
    addsd   %xmm1, %xmm5
    movsd   %xmm5, -400(%rbp)

    # Component 2
    movapd  %xmm4, %xmm5
    subsd   %xmm22, %xmm5
    mulsd   %xmm12, %xmm5
    addsd   %xmm2, %xmm5
    movsd   %xmm5, -408(%rbp)

    # Component 3
    movapd  %xmm6, %xmm5
    subsd   %xmm23, %xmm5
    mulsd   %xmm12, %xmm5
    addsd   %xmm3, %xmm5
    movsd   %xmm5, -416(%rbp)

    # Component 4: F_K4 + S*(Us[4]-U_K[4])
    movapd  %xmm6, %xmm5
    subsd   %xmm7, %xmm5
    mulsd   %xmm12, %xmm5
    addsd   %xmm4, %xmm5
    movsd   %xmm5, -424(%rbp)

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

.L_artificial_visc:
    # Check cvisc
    movsd   -32(%rbp), %xmm0
    movsd   .L_0d(%rip), %xmm1
    comisd  %xmm1, %xmm0
    je      .L_face_loop_inc

    # A = cell f-1, B = cell f
    mov     %rax, %rcx
    lea     2(%rcx), %rsi
    lea     3(%rcx), %rdi
    imul    $7, %rsi, %rsi
    imul    $7, %rdi, %rdi

    movsd   1*8(%r12,%rsi,8), %xmm2
    movsd   1*8(%r12,%rdi,8), %xmm3
    movapd  %xmm2, %xmm4
    subsd   %xmm3, %xmm4
    movsd   .L_0d(%rip), %xmm5
    maxsd   %xmm5, %xmm4
    mulsd   %xmm0, %xmm4

    # C_A
    movsd   0*8(%r12,%rsi,8), %xmm5
    movsd   1*8(%r12,%rsi,8), %xmm6
    movsd   2*8(%r12,%rsi,8), %xmm7
    movsd   3*8(%r12,%rsi,8), %xmm8
    movsd   6*8(%r12,%rsi,8), %xmm9

    movapd  %xmm5, %xmm10
    movapd  %xmm5, %xmm11
    mulsd   %xmm6, %xmm11
    movapd  %xmm5, %xmm12
    mulsd   %xmm7, %xmm12
    movapd  %xmm5, %xmm13
    mulsd   %xmm8, %xmm13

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
    addsd   %xmm9, %xmm15

    # C_B
    movsd   0*8(%r12,%rdi,8), %xmm5
    movsd   1*8(%r12,%rdi,8), %xmm6
    movsd   2*8(%r12,%rdi,8), %xmm7
    movsd   3*8(%r12,%rdi,8), %xmm8
    movsd   6*8(%r12,%rdi,8), %xmm9

    movapd  %xmm5, %xmm16
    movapd  %xmm5, %xmm17
    mulsd   %xmm6, %xmm17
    movapd  %xmm5, %xmm18
    mulsd   %xmm7, %xmm18
    movapd  %xmm5, %xmm19
    mulsd   %xmm8, %xmm19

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
    addsd   %xmm9, %xmm15

    # F += nu*(C_A - C_B)
    mov     %rax, %rcx
    imul    $5, %rcx, %rcx

    movapd  %xmm10, %xmm0
    subsd   %xmm16, %xmm0
    mulsd   %xmm4, %xmm0
    addsd   (%rbx,%rcx,8), %xmm0
    movsd   %xmm0, (%rbx,%rcx,8)

    movapd  %xmm11, %xmm0
    subsd   %xmm17, %xmm0
    mulsd   %xmm4, %xmm0
    addsd   8(%rbx,%rcx,8), %xmm0
    movsd   %xmm0, 8(%rbx,%rcx,8)

    movapd  %xmm12, %xmm0
    subsd   %xmm18, %xmm0
    mulsd   %xmm4, %xmm0
    addsd   16(%rbx,%rcx,8), %xmm0
    movsd   %xmm0, 16(%rbx,%rcx,8)

    movapd  %xmm13, %xmm0
    subsd   %xmm19, %xmm0
    mulsd   %xmm4, %xmm0
    addsd   24(%rbx,%rcx,8), %xmm0
    movsd   %xmm0, 24(%rbx,%rcx,8)

    movapd  %xmm15, %xmm0
    subsd   %xmm15, %xmm0
    mulsd   %xmm4, %xmm0
    addsd   32(%rbx,%rcx,8), %xmm0
    movsd   %xmm0, 32(%rbx,%rcx,8)

.L_face_loop_inc:
    inc     %rax
    jmp     .L_face_loop
.L_face_done:

    mov     %rbp, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size ni_faceflux, .-ni_faceflux
