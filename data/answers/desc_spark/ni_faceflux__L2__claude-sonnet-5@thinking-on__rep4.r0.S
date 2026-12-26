/* ni_faceflux - x86-64 SysV, AT&T syntax, SSE2 only */

    .section .rodata
    .align 16
ABSMASK:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff

    .align 8
C_1_3:    .double 0.3333333333333333
C_7_6:    .double 1.1666666666666667
C_11_6:   .double 1.8333333333333333
C_1_6:    .double 0.16666666666666666
C_5_6:    .double 0.8333333333333334
C_13_12:  .double 1.0833333333333333
C_1_4:    .double 0.25
C_EPS36:  .double 1e-36
C_ETA:    .double 1e-99
C_HALF:   .double 0.5
C_ZERO:   .double 0.0
C_ONE:    .double 1.0
C_085:    .double 0.85
C_010:    .double 0.10
C_075:    .double 0.75
C_FOUR:   .double 4.0
C_THREE:  .double 3.0
C_GP1:    .double 0.1
C_GP2:    .double 0.6
C_GP3:    .double 0.3
C_GM1:    .double 0.3
C_GM2:    .double 0.6
C_GM3:    .double 0.1

    .text
    .globl ni_faceflux
    .type ni_faceflux,@function
ni_faceflux:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    mov %rdi, %rbx        # n
    mov %rsi, %r13        # q
    mov %rdx, %r12        # shock
    mov %rcx, %r15        # hybrid (raw)
    mov %r8,  %r14        # flux
    movapd %xmm0, %xmm12  # tiny
    movapd %xmm1, %xmm13  # smalldens
    movapd %xmm2, %xmm14  # smallpres
    movapd %xmm3, %xmm15  # cvisc

    test %r15, %r15
    setne %al
    movzbq %al, %r15      # hybrid flag normalized to 0/1

    # allocate stack scratch: 2*(n+2)*56 + 512 bytes
    lea 2(%rbx), %rax
    imul $56, %rax        # qp_size
    mov %rax, %rbp
    add %rbp, %rbp        # 2*qp_size
    add $512, %rbp
    sub %rbp, %rsp
    mov %rsp, %r10              # QP base
    lea (%r10,%rax,1), %r9      # QM base
    lea (%r9,%rax,1), %r8       # scratch base

    # ---------------- reconstruction loop ----------------
    xor %r11, %r11               # cidx = 0
nf_recon_loop:
    lea 2(%rbx), %rdx
    cmp %rdx, %r11
    jge nf_recon_done

    mov %r11, %rax
    imul $56, %rax
    add %r13, %rax               # rax = base pointer (cell C-2)

    # flattening
    movsd 200(%rax), %xmm0        # p_{C+1}
    movsd 88(%rax), %xmm1         # p_{C-1}
    subsd %xmm1, %xmm0
    andpd ABSMASK(%rip), %xmm0    # Delta p_C
    movsd 256(%rax), %xmm2        # p_{C+2}
    movsd 32(%rax), %xmm3         # p_{C-2}
    subsd %xmm3, %xmm2
    andpd ABSMASK(%rip), %xmm2
    maxsd C_ETA(%rip), %xmm2      # denom
    movsd %xmm0, %xmm4
    divsd %xmm2, %xmm4            # b_C

    movsd 152(%rax), %xmm5        # gamma0
    mulsd 144(%rax), %xmm5        # gamma0*p0
    movsd %xmm0, %xmm6
    divsd %xmm5, %xmm6            # Z_C

    movsd C_085(%rip), %xmm7
    subsd %xmm4, %xmm7
    divsd C_010(%rip), %xmm7
    maxsd C_ZERO(%rip), %xmm7
    minsd C_ONE(%rip), %xmm7      # a_C

    movsd C_075(%rip), %xmm8
    subsd %xmm6, %xmm8
    divsd C_HALF(%rip), %xmm8
    maxsd C_ZERO(%rip), %xmm8
    minsd C_ONE(%rip), %xmm8      # Zterm

    movsd 176(%rax), %xmm9        # u_{C+1}
    movsd 120(%rax), %xmm10       # u_C
    comisd %xmm10, %xmm9
    jae nf_f_is_one
    maxsd %xmm8, %xmm7
    movsd %xmm7, (%r8)
    jmp nf_f_done
nf_f_is_one:
    movsd C_ONE(%rip), %xmm7
    movsd %xmm7, (%r8)
nf_f_done:

    xor %rdi, %rdi                # var = 0
nf_var_loop:
    cmp $7, %rdi
    jge nf_var_done

    mov %rdi, %rsi
    shl $3, %rsi

    movsd 0(%rax,%rsi,1), %xmm0
    movsd 56(%rax,%rsi,1), %xmm1
    movsd 112(%rax,%rsi,1), %xmm2
    movsd 168(%rax,%rsi,1), %xmm3
    movsd 224(%rax,%rsi,1), %xmm4

    movsd %xmm0, %xmm5
    mulsd C_1_3(%rip), %xmm5
    movsd %xmm1, %xmm6
    mulsd C_7_6(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd C_11_6(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, 8(%r8)

    movsd %xmm1, %xmm6
    mulsd C_1_6(%rip), %xmm6
    movsd %xmm2, %xmm7
    mulsd C_5_6(%rip), %xmm7
    subsd %xmm6, %xmm7
    movsd %xmm3, %xmm6
    mulsd C_1_3(%rip), %xmm6
    addsd %xmm6, %xmm7
    movsd %xmm7, 16(%r8)

    movsd %xmm2, %xmm6
    mulsd C_1_3(%rip), %xmm6
    movsd %xmm3, %xmm8
    mulsd C_5_6(%rip), %xmm8
    addsd %xmm8, %xmm6
    movsd %xmm4, %xmm8
    mulsd C_1_6(%rip), %xmm8
    subsd %xmm8, %xmm6
    movsd %xmm6, 24(%r8)

    movsd %xmm0, %xmm5
    mulsd C_1_6(%rip), %xmm5
    movsd %xmm1, %xmm6
    mulsd C_5_6(%rip), %xmm6
    subsd %xmm5, %xmm6
    movsd %xmm2, %xmm5
    mulsd C_1_3(%rip), %xmm5
    addsd %xmm5, %xmm6
    movsd %xmm6, 32(%r8)

    movsd %xmm1, %xmm5
    mulsd C_1_3(%rip), %xmm5
    movsd %xmm2, %xmm7
    mulsd C_5_6(%rip), %xmm7
    addsd %xmm7, %xmm5
    movsd %xmm3, %xmm7
    mulsd C_1_6(%rip), %xmm7
    subsd %xmm7, %xmm5
    movsd %xmm5, 40(%r8)

    movsd %xmm2, %xmm7
    mulsd C_11_6(%rip), %xmm7
    movsd %xmm3, %xmm8
    mulsd C_7_6(%rip), %xmm8
    subsd %xmm8, %xmm7
    movsd %xmm4, %xmm8
    mulsd C_1_3(%rip), %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm7, 48(%r8)

    movsd %xmm0, %xmm5
    subsd %xmm1, %xmm5
    subsd %xmm1, %xmm5
    addsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5
    mulsd C_13_12(%rip), %xmm5
    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm8
    mulsd C_FOUR(%rip), %xmm8
    subsd %xmm8, %xmm6
    movsd %xmm2, %xmm8
    mulsd C_THREE(%rip), %xmm8
    addsd %xmm8, %xmm6
    mulsd %xmm6, %xmm6
    mulsd C_1_4(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, 56(%r8)

    movsd %xmm1, %xmm5
    subsd %xmm2, %xmm5
    subsd %xmm2, %xmm5
    addsd %xmm3, %xmm5
    mulsd %xmm5, %xmm5
    mulsd C_13_12(%rip), %xmm5
    movsd %xmm1, %xmm6
    subsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    mulsd C_1_4(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, 64(%r8)

    movsd %xmm2, %xmm5
    subsd %xmm3, %xmm5
    subsd %xmm3, %xmm5
    addsd %xmm4, %xmm5
    mulsd %xmm5, %xmm5
    mulsd C_13_12(%rip), %xmm5
    movsd %xmm2, %xmm6
    mulsd C_THREE(%rip), %xmm6
    movsd %xmm3, %xmm8
    mulsd C_FOUR(%rip), %xmm8
    subsd %xmm8, %xmm6
    addsd %xmm4, %xmm6
    mulsd %xmm6, %xmm6
    mulsd C_1_4(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, 72(%r8)

    movsd 56(%r8), %xmm5
    subsd 72(%r8), %xmm5
    andpd ABSMASK(%rip), %xmm5
    movsd %xmm5, 80(%r8)

    movsd 56(%r8), %xmm5
    addsd C_EPS36(%rip), %xmm5
    movsd 80(%r8), %xmm6
    divsd %xmm5, %xmm6
    addsd C_ONE(%rip), %xmm6
    movsd %xmm6, 88(%r8)

    movsd 64(%r8), %xmm5
    addsd C_EPS36(%rip), %xmm5
    movsd 80(%r8), %xmm6
    divsd %xmm5, %xmm6
    addsd C_ONE(%rip), %xmm6
    movsd %xmm6, 96(%r8)

    movsd 72(%r8), %xmm5
    addsd C_EPS36(%rip), %xmm5
    movsd 80(%r8), %xmm6
    divsd %xmm5, %xmm6
    addsd C_ONE(%rip), %xmm6
    movsd %xmm6, 104(%r8)

    movsd 88(%r8), %xmm5
    mulsd C_GP1(%rip), %xmm5
    movsd 96(%r8), %xmm6
    mulsd C_GP2(%rip), %xmm6
    movsd 104(%r8), %xmm7
    mulsd C_GP3(%rip), %xmm7
    movsd %xmm5, %xmm8
    addsd %xmm6, %xmm8
    addsd %xmm7, %xmm8
    movsd %xmm5, %xmm9
    mulsd 8(%r8), %xmm9
    movsd %xmm6, %xmm10
    mulsd 16(%r8), %xmm10
    addsd %xmm10, %xmm9
    movsd %xmm7, %xmm10
    mulsd 24(%r8), %xmm10
    addsd %xmm10, %xmm9
    divsd %xmm8, %xmm9
    movsd %xmm9, 112(%r8)

    movsd 88(%r8), %xmm5
    mulsd C_GM1(%rip), %xmm5
    movsd 96(%r8), %xmm6
    mulsd C_GM2(%rip), %xmm6
    movsd 104(%r8), %xmm7
    mulsd C_GM3(%rip), %xmm7
    movsd %xmm5, %xmm8
    addsd %xmm6, %xmm8
    addsd %xmm7, %xmm8
    movsd %xmm5, %xmm9
    mulsd 32(%r8), %xmm9
    movsd %xmm6, %xmm10
    mulsd 40(%r8), %xmm10
    addsd %xmm10, %xmm9
    movsd %xmm7, %xmm10
    mulsd 48(%r8), %xmm10
    addsd %xmm10, %xmm9
    divsd %xmm8, %xmm9
    movsd %xmm9, 120(%r8)

    movsd (%r8), %xmm5             # f_C
    movsd C_ONE(%rip), %xmm6
    subsd %xmm5, %xmm6              # 1-f_C
    movsd %xmm5, %xmm7
    mulsd 112(%r8), %xmm7
    movsd %xmm6, %xmm8
    mulsd %xmm2, %xmm8
    addsd %xmm8, %xmm7              # qp

    movsd %xmm5, %xmm9
    mulsd 120(%r8), %xmm9
    movsd %xmm6, %xmm10
    mulsd %xmm2, %xmm10
    addsd %xmm10, %xmm9             # qm

    movsd %xmm7, %xmm10
    subsd %xmm2, %xmm10
    movsd %xmm2, %xmm11
    subsd %xmm9, %xmm11
    mulsd %xmm11, %xmm10
    xorpd %xmm11, %xmm11
    comisd %xmm11, %xmm10
    ja nf_keep_values
    movsd %xmm2, %xmm7
    movsd %xmm2, %xmm9
nf_keep_values:

    mov %r11, %rcx
    imul $7, %rcx
    add %rdi, %rcx
    shl $3, %rcx
    movsd %xmm7, (%r10,%rcx,1)
    movsd %xmm9, (%r9,%rcx,1)

    inc %rdi
    jmp nf_var_loop
nf_var_done:
    inc %r11
    jmp nf_recon_loop
nf_recon_done:

    # ---------------- face loop ----------------
    xor %rsi, %rsi
nf_face_loop:
    cmp %rbx, %rsi
    jg nf_face_done

    mov %rsi, %rax
    imul $56, %rax
    add %r10, %rax                 # VLaddr

    lea 1(%rsi), %rcx
    imul $56, %rcx
    add %r9, %rcx                  # VRaddr

    movsd (%rax), %xmm0
    maxsd %xmm13, %xmm0
    movsd %xmm0, (%rax)
    movsd 32(%rax), %xmm1
    maxsd %xmm14, %xmm1
    movsd %xmm1, 32(%rax)
    movsd (%rcx), %xmm2
    maxsd %xmm13, %xmm2
    movsd %xmm2, (%rcx)
    movsd 32(%rcx), %xmm3
    maxsd %xmm14, %xmm3
    movsd %xmm3, 32(%rcx)

    comisd %xmm12, %xmm0
    jb nf_zeroflux
    comisd %xmm12, %xmm1
    jb nf_zeroflux
    comisd %xmm12, %xmm2
    jb nf_zeroflux
    comisd %xmm12, %xmm3
    jb nf_zeroflux
    jmp nf_do_riemann
nf_zeroflux:
    xorpd %xmm4, %xmm4
    .irp i,0,1,2,3,4
    movsd %xmm4, (240+\i*8)(%r8)
    .endr
    jmp nf_after_riemann

nf_do_riemann:
    movsd 40(%rax), %xmm4
    mulsd %xmm1, %xmm4
    divsd %xmm0, %xmm4
    sqrtsd %xmm4, %xmm5             # c_L

    movsd 40(%rcx), %xmm6
    mulsd %xmm3, %xmm6
    divsd %xmm2, %xmm6
    sqrtsd %xmm6, %xmm7             # c_R

    movsd 8(%rax), %xmm8            # u_L
    movsd 8(%rcx), %xmm9            # u_R

    movsd %xmm8, %xmm10
    subsd %xmm5, %xmm10
    movsd %xmm9, %xmm11
    subsd %xmm7, %xmm11
    minsd %xmm11, %xmm10
    movsd %xmm10, 280(%r8)          # S_L

    movsd %xmm8, %xmm10
    addsd %xmm5, %xmm10
    movsd %xmm9, %xmm11
    addsd %xmm7, %xmm11
    maxsd %xmm11, %xmm10
    movsd %xmm10, 288(%r8)          # S_R

    movsd %xmm8, %xmm10
    mulsd %xmm8, %xmm10
    movsd 16(%rax), %xmm11
    mulsd %xmm11, %xmm11
    addsd %xmm11, %xmm10
    movsd 24(%rax), %xmm11
    mulsd %xmm11, %xmm11
    addsd %xmm11, %xmm10
    mulsd %xmm0, %xmm10
    mulsd C_HALF(%rip), %xmm10
    addsd 48(%rax), %xmm10
    movsd %xmm10, 360(%r8)          # E_L

    movsd %xmm9, %xmm10
    mulsd %xmm9, %xmm10
    movsd 16(%rcx), %xmm11
    mulsd %xmm11, %xmm11
    addsd %xmm11, %xmm10
    movsd 24(%rcx), %xmm11
    mulsd %xmm11, %xmm11
    addsd %xmm11, %xmm10
    mulsd %xmm2, %xmm10
    mulsd C_HALF(%rip), %xmm10
    addsd 48(%rcx), %xmm10
    movsd %xmm10, 368(%r8)          # E_R

    movsd %xmm0, 80(%r8)
    movsd %xmm0, %xmm10
    mulsd %xmm8, %xmm10
    movsd %xmm10, 88(%r8)
    movsd %xmm0, %xmm10
    mulsd 16(%rax), %xmm10
    movsd %xmm10, 96(%r8)
    movsd %xmm0, %xmm10
    mulsd 24(%rax), %xmm10
    movsd %xmm10, 104(%r8)
    movsd 360(%r8), %xmm10
    movsd %xmm10, 112(%r8)

    movsd %xmm2, 120(%r8)
    movsd %xmm2, %xmm10
    mulsd %xmm9, %xmm10
    movsd %xmm10, 128(%r8)
    movsd %xmm2, %xmm10
    mulsd 16(%rcx), %xmm10
    movsd %xmm10, 136(%r8)
    movsd %xmm2, %xmm10
    mulsd 24(%rcx), %xmm10
    movsd %xmm10, 144(%r8)
    movsd 368(%r8), %xmm10
    movsd %xmm10, 152(%r8)

    movsd 88(%r8), %xmm10
    movsd %xmm10, 0(%r8)
    movsd %xmm10, %xmm11
    mulsd %xmm8, %xmm11
    addsd %xmm1, %xmm11
    movsd %xmm11, 8(%r8)
    movsd %xmm10, %xmm11
    mulsd 16(%rax), %xmm11
    movsd %xmm11, 16(%r8)
    movsd %xmm10, %xmm11
    mulsd 24(%rax), %xmm11
    movsd %xmm11, 24(%r8)
    movsd 360(%r8), %xmm11
    addsd %xmm1, %xmm11
    mulsd %xmm8, %xmm11
    movsd %xmm11, 32(%r8)

    movsd 128(%r8), %xmm10
    movsd %xmm10, 40(%r8)
    movsd %xmm10, %xmm11
    mulsd %xmm9, %xmm11
    addsd %xmm3, %xmm11
    movsd %xmm11, 48(%r8)
    movsd %xmm10, %xmm11
    mulsd 16(%rcx), %xmm11
    movsd %xmm11, 56(%r8)
    movsd %xmm10, %xmm11
    mulsd 24(%rcx), %xmm11
    movsd %xmm11, 64(%r8)
    movsd 368(%r8), %xmm11
    addsd %xmm3, %xmm11
    mulsd %xmm9, %xmm11
    movsd %xmm11, 72(%r8)

    movsd 288(%r8), %xmm10
    subsd %xmm9, %xmm10
    movsd %xmm10, 320(%r8)          # N_R
    movsd 280(%r8), %xmm11
    subsd %xmm8, %xmm11
    movsd %xmm11, 312(%r8)          # N_L

    movsd %xmm2, %xmm4
    mulsd %xmm9, %xmm4
    mulsd %xmm10, %xmm4
    movsd %xmm0, %xmm5
    mulsd %xmm8, %xmm5
    mulsd %xmm11, %xmm5
    subsd %xmm5, %xmm4
    addsd %xmm1, %xmm4
    subsd %xmm3, %xmm4              # numerator

    movsd %xmm2, %xmm6
    mulsd %xmm10, %xmm6
    movsd %xmm0, %xmm7
    mulsd %xmm11, %xmm7
    subsd %xmm7, %xmm6              # denom

    divsd %xmm6, %xmm4
    movsd %xmm4, 296(%r8)           # qstar

    movsd 280(%r8), %xmm5
    subsd %xmm4, %xmm5
    movsd %xmm5, 328(%r8)           # D_L

    movsd 288(%r8), %xmm6
    subsd %xmm4, %xmm6
    movsd %xmm6, 336(%r8)           # D_R

    movsd %xmm4, %xmm7
    subsd %xmm8, %xmm7
    mulsd %xmm11, %xmm7
    mulsd %xmm0, %xmm7
    addsd %xmm1, %xmm7
    movsd %xmm7, 304(%r8)           # pstar

    movsd %xmm0, %xmm4
    mulsd %xmm11, %xmm4
    movsd 328(%r8), %xmm5
    divsd %xmm5, %xmm4
    movsd %xmm4, 160(%r8)
    movsd %xmm4, %xmm6
    mulsd 296(%r8), %xmm6
    movsd %xmm6, 168(%r8)
    movsd %xmm4, %xmm6
    mulsd 16(%rax), %xmm6
    movsd %xmm6, 176(%r8)
    movsd %xmm4, %xmm6
    mulsd 24(%rax), %xmm6
    movsd %xmm6, 184(%r8)
    movsd 360(%r8), %xmm6
    mulsd %xmm11, %xmm6
    movsd 304(%r8), %xmm7
    mulsd 296(%r8), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm1, %xmm7
    mulsd %xmm8, %xmm7
    subsd %xmm7, %xmm6
    divsd %xmm5, %xmm6
    movsd %xmm6, 192(%r8)

    movsd %xmm2, %xmm4
    mulsd %xmm10, %xmm4
    movsd 336(%r8), %xmm5
    divsd %xmm5, %xmm4
    movsd %xmm4, 200(%r8)
    movsd %xmm4, %xmm6
    mulsd 296(%r8), %xmm6
    movsd %xmm6, 208(%r8)
    movsd %xmm4, %xmm6
    mulsd 16(%rcx), %xmm6
    movsd %xmm6, 216(%r8)
    movsd %xmm4, %xmm6
    mulsd 24(%rcx), %xmm6
    movsd %xmm6, 224(%r8)
    movsd 368(%r8), %xmm6
    mulsd %xmm10, %xmm6
    movsd 304(%r8), %xmm7
    mulsd 296(%r8), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm3, %xmm7
    mulsd %xmm9, %xmm7
    subsd %xmm7, %xmm6
    divsd %xmm5, %xmm6
    movsd %xmm6, 232(%r8)

    movq (%r12,%rsi,8), %rdx
    movq 8(%r12,%rsi,8), %r11
    or %r11, %rdx
    test %r15, %r15
    jz nf_not_hll
    test %rdx, %rdx
    jz nf_not_hll
    jmp nf_hll_branch
nf_not_hll:
    jmp nf_nonhll_branch

nf_hll_branch:
    movsd 280(%r8), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jbe nf_hll_check_sr
    .irp i,0,1,2,3,4
    movsd (\i*8)(%r8), %xmm2
    movsd %xmm2, (240+\i*8)(%r8)
    .endr
    jmp nf_after_riemann
nf_hll_check_sr:
    movsd 288(%r8), %xmm0
    comisd %xmm1, %xmm0
    jae nf_hll_mid
    .irp i,0,1,2,3,4
    movsd (40+\i*8)(%r8), %xmm2
    movsd %xmm2, (240+\i*8)(%r8)
    .endr
    jmp nf_after_riemann
nf_hll_mid:
    movsd 288(%r8), %xmm3
    movsd 280(%r8), %xmm4
    movsd %xmm3, %xmm5
    subsd %xmm4, %xmm5
    movsd %xmm3, %xmm6
    mulsd %xmm4, %xmm6
    .irp i,0,1,2,3,4
    movsd (\i*8)(%r8), %xmm0
    mulsd %xmm3, %xmm0
    movsd (40+\i*8)(%r8), %xmm7
    mulsd %xmm4, %xmm7
    subsd %xmm7, %xmm0
    movsd (120+\i*8)(%r8), %xmm2
    subsd (80+\i*8)(%r8), %xmm2
    mulsd %xmm6, %xmm2
    addsd %xmm2, %xmm0
    divsd %xmm5, %xmm0
    movsd %xmm0, (240+\i*8)(%r8)
    .endr
    jmp nf_after_riemann

nf_nonhll_branch:
    movsd 280(%r8), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb nf_nb_slneg
    .irp i,0,1,2,3,4
    movsd (\i*8)(%r8), %xmm2
    movsd %xmm2, (240+\i*8)(%r8)
    .endr
    jmp nf_after_riemann
nf_nb_slneg:
    movsd 296(%r8), %xmm0
    comisd %xmm1, %xmm0
    jb nf_nb_qstarneg
    movsd 280(%r8), %xmm4
    .irp i,0,1,2,3,4
    movsd (160+\i*8)(%r8), %xmm0
    subsd (80+\i*8)(%r8), %xmm0
    mulsd %xmm4, %xmm0
    addsd (\i*8)(%r8), %xmm0
    movsd %xmm0, (240+\i*8)(%r8)
    .endr
    jmp nf_after_riemann
nf_nb_qstarneg:
    movsd 288(%r8), %xmm0
    comisd %xmm1, %xmm0
    jb nf_nb_srneg
    movsd 288(%r8), %xmm4
    .irp i,0,1,2,3,4
    movsd (200+\i*8)(%r8), %xmm0
    subsd (120+\i*8)(%r8), %xmm0
    mulsd %xmm4, %xmm0
    addsd (40+\i*8)(%r8), %xmm0
    movsd %xmm0, (240+\i*8)(%r8)
    .endr
    jmp nf_after_riemann
nf_nb_srneg:
    .irp i,0,1,2,3,4
    movsd (40+\i*8)(%r8), %xmm2
    movsd %xmm2, (240+\i*8)(%r8)
    .endr

nf_after_riemann:
    mov %rsi, %rax
    add $2, %rax
    imul $56, %rax
    add %r13, %rax               # qA

    mov %rsi, %rdx
    add $3, %rdx
    imul $56, %rdx
    add %r13, %rdx                # qB

    movsd 8(%rax), %xmm0
    movsd 8(%rdx), %xmm1
    subsd %xmm1, %xmm0
    xorpd %xmm2, %xmm2
    maxsd %xmm2, %xmm0
    mulsd %xmm15, %xmm0            # nu

    movsd 8(%rax), %xmm3
    mulsd %xmm3, %xmm3
    movsd 16(%rax), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm3
    movsd 24(%rax), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm3
    mulsd (%rax), %xmm3
    mulsd C_HALF(%rip), %xmm3
    addsd 48(%rax), %xmm3           # EvA

    movsd 8(%rdx), %xmm4
    mulsd %xmm4, %xmm4
    movsd 16(%rdx), %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm4
    movsd 24(%rdx), %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm4
    mulsd (%rdx), %xmm4
    mulsd C_HALF(%rip), %xmm4
    addsd 48(%rdx), %xmm4            # EvB

    mov %rsi, %rdi
    imul $40, %rdi
    add %r14, %rdi                   # flux_addr

    movsd (%rax), %xmm5
    subsd (%rdx), %xmm5
    mulsd %xmm0, %xmm5
    addsd 240(%r8), %xmm5
    movsd %xmm5, (%rdi)

    movsd (%rax), %xmm5
    mulsd 8(%rax), %xmm5
    movsd (%rdx), %xmm6
    mulsd 8(%rdx), %xmm6
    subsd %xmm6, %xmm5
    mulsd %xmm0, %xmm5
    addsd 248(%r8), %xmm5
    movsd %xmm5, 8(%rdi)

    movsd (%rax), %xmm5
    mulsd 16(%rax), %xmm5
    movsd (%rdx), %xmm6
    mulsd 16(%rdx), %xmm6
    subsd %xmm6, %xmm5
    mulsd %xmm0, %xmm5
    addsd 256(%r8), %xmm5
    movsd %xmm5, 16(%rdi)

    movsd (%rax), %xmm5
    mulsd 24(%rax), %xmm5
    movsd (%rdx), %xmm6
    mulsd 24(%rdx), %xmm6
    subsd %xmm6, %xmm5
    mulsd %xmm0, %xmm5
    addsd 264(%r8), %xmm5
    movsd %xmm5, 24(%rdi)

    movsd %xmm3, %xmm5
    subsd %xmm4, %xmm5
    mulsd %xmm0, %xmm5
    addsd 272(%r8), %xmm5
    movsd %xmm5, 32(%rdi)

    inc %rsi
    jmp nf_face_loop
nf_face_done:

    add %rbp, %rsp
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size ni_faceflux, .-ni_faceflux
