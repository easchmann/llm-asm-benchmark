    .text
    .globl spark_shockdetect
spark_shockdetect:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    movsd   %xmm0, %xmm14          # tau

    mov     %rdi, %r8              # n
    mov     %rsi, %r9              # q
    mov     %rdx, %r10             # shock

    xor     %eax, %eax             # i = 0

.Lloop:
    cmp     %r8, %rax
    jge     .Ldone

    # left index: max(0, i-1)
    mov     %rax, %r11
    test    %rax, %rax
    jz      .Lleft0
    dec     %r11
    jmp     .Lleft_done
.Lleft0:
    xor     %r11d, %r11d
.Lleft_done:

    # right index: min(n-1, i+1)
    mov     %rax, %r12
    inc     %r12
    cmp     %r8, %r12
    jl      .Lright_done
    mov     %r8, %r12
    dec     %r12
.Lright_done:

    # Load left cell values
    mov     %r11, %rcx
    imul    $7, %rcx, %rcx
    movsd   (%r9,%rcx,8), %xmm0    # rho_l
    movsd   8(%r9,%rcx,8), %xmm1   # u_l
    movsd   32(%r9,%rcx,8), %xmm2  # p_l
    movsd   40(%r9,%rcx,8), %xmm3  # gamma_l

    # Load current cell values
    mov     %rax, %rcx
    imul    $7, %rcx, %rcx
    movsd   (%r9,%rcx,8), %xmm4    # rho_i
    movsd   8(%r9,%rcx,8), %xmm5   # u_i (not needed but loaded)
    movsd   32(%r9,%rcx,8), %xmm6  # p_i
    movsd   40(%r9,%rcx,8), %xmm7  # gamma_i

    # Load right cell values
    mov     %r12, %rcx
    imul    $7, %rcx, %rcx
    movsd   (%r9,%rcx,8), %xmm8    # rho_r
    movsd   8(%r9,%rcx,8), %xmm9   # u_r
    movsd   32(%r9,%rcx,8), %xmm10 # p_r
    movsd   40(%r9,%rcx,8), %xmm11 # gamma_r

    # p_min
    movsd   %xmm2, %xmm13
    minsd   %xmm6, %xmm13
    minsd   %xmm10, %xmm13         # p_min in xmm13 - SAVE THIS

    # c_l
    movsd   %xmm0, %xmm12
    maxsd   %xmm14, %xmm12
    movsd   %xmm3, %xmm15
    mulsd   %xmm2, %xmm15
    divsd   %xmm12, %xmm15
    sqrtsd  %xmm15, %xmm15         # c_l

    # c_i
    movsd   %xmm4, %xmm12
    maxsd   %xmm14, %xmm12
    movsd   %xmm7, %xmm0
    mulsd   %xmm6, %xmm0
    divsd   %xmm12, %xmm0
    sqrtsd  %xmm0, %xmm0           # c_i

    # c_r
    movsd   %xmm8, %xmm12
    maxsd   %xmm14, %xmm12
    movsd   %xmm11, %xmm1
    mulsd   %xmm10, %xmm1
    divsd   %xmm12, %xmm1
    sqrtsd  %xmm1, %xmm1           # c_r

    # c_min
    movsd   %xmm15, %xmm2
    minsd   %xmm0, %xmm2
    minsd   %xmm1, %xmm2           # c_min in xmm2 - SAVE THIS

    # Now compute D_i and G_i
    # D_i = 0.5 * (u_r - u_l)
    # u_l is in xmm1 still? No, xmm1 is c_r now
    # Reload u_l from memory
    mov     %r11, %rcx
    imul    $7, %rcx, %rcx
    movsd   8(%r9,%rcx,8), %xmm3   # u_l
    movsd   %xmm9, %xmm4
    subsd   %xmm3, %xmm4           # u_r - u_l
    movsd   .Lhalf(%rip), %xmm5
    mulsd   %xmm5, %xmm4           # D_i in xmm4

    # G_i = |0.5 * (p_r - p_l)|
    mov     %r11, %rcx
    imul    $7, %rcx, %rcx
    movsd   32(%r9,%rcx,8), %xmm3  # p_l
    movsd   %xmm10, %xmm6
    subsd   %xmm3, %xmm6           # p_r - p_l
    mulsd   %xmm5, %xmm6           # * 0.5
    movsd   .Labsmask(%rip), %xmm7
    andpd   %xmm7, %xmm6           # G_i in xmm6

    # Check G_i >= 0.5 * p_min
    movsd   %xmm13, %xmm8          # p_min
    mulsd   %xmm5, %xmm8           # 0.5 * p_min
    comisd  %xmm8, %xmm6           # compare G_i vs 0.5*p_min
    jb      .Lnot_shock            # G_i < 0.5*p_min -> no shock

    # Check D_i <= -0.1 * c_min
    movsd   .Lminus01(%rip), %xmm8
    mulsd   %xmm2, %xmm8           # -0.1 * c_min
    comisd  %xmm8, %xmm4           # compare D_i vs -0.1*c_min
    ja      .Lnot_shock            # D_i > -0.1*c_min -> no shock

    # It's a shock
    movq    $1, (%r10,%rax,8)
    jmp     .Lnext
.Lnot_shock:
    movq    $0, (%r10,%rax,8)
.Lnext:
    inc     %rax
    jmp     .Lloop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.section .rodata
    .align 8
.Lhalf:      .double 0.5
.Lminus01:   .double -0.1
.Labsmask:   .quad 0x7FFFFFFFFFFFFFFF
