.section .rodata
.align 32
.four_ones: .double 1.0, 1.0, 1.0, 1.0
.abs_mask: .quad 0x7fffffffffffffff, 0x7fffffffffffffff, 0x7fffffffffffffff, 0x7fffffffffffffff
.one_vec: .double 1.0, 1.0, 1.0, 1.0
.zero_vec: .double 0.0, 0.0, 0.0, 0.0
.c_1e99: .double 1e-99, 1e-99, 1e-99, 1e-99
.c_0_85: .double 0.85, 0.85, 0.85, 0.85
.c_0_75: .double 0.75, 0.75, 0.75, 0.75
.c_0_1: .double 0.1, 0.1, 0.1, 0.1
.c_0_5: .double 0.5, 0.5, 0.5, 0.5

.section .text
.align 16
.globl spark_flattening
.type spark_flattening, @function
spark_flattening:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $256, %rsp            # stack space for local arrays (192 bytes) + alignment

    mov     %rdi, %rbx            # n
    mov     %rsi, %r12            # q
    mov     %rdx, %r13            # flat
    xor     %r14, %r14            # i0 = 0

.loop_i:
    cmp     %r14, %rbx
    jge     .done

    lea     4(%r14), %rax
    cmp     %rax, %rbx
    jl      .scalar_loop          # less than 4 elements left

    # ---- Vectorized loop for 4 cells ----
    # Compute base address: q + 56*i0
    mov     %r14, %rax
    imul    $56, %rax, %rax
    lea     (%r12,%rax), %r15     # %r15 = q + 56*i0

    # Load 10 pressures (indices i0-3 .. i0+6) into stack [rsp + 0 .. 79]
    # pressure address = %r15 + 32 + 56*j
    vmovsd  32(%r15), %xmm0
    vmovsd  %xmm0, 0(%rsp)
    vmovsd  88(%r15), %xmm0
    vmovsd  %xmm0, 8(%rsp)
    vmovsd  144(%r15), %xmm0
    vmovsd  %xmm0, 16(%rsp)
    vmovsd  200(%r15), %xmm0
    vmovsd  %xmm0, 24(%rsp)
    vmovsd  256(%r15), %xmm0
    vmovsd  %xmm0, 32(%rsp)
    vmovsd  312(%r15), %xmm0
    vmovsd  %xmm0, 40(%rsp)
    vmovsd  368(%r15), %xmm0
    vmovsd  %xmm0, 48(%rsp)
    vmovsd  424(%r15), %xmm0
    vmovsd  %xmm0, 56(%rsp)
    vmovsd  480(%r15), %xmm0
    vmovsd  %xmm0, 64(%rsp)
    vmovsd  536(%r15), %xmm0
    vmovsd  %xmm0, 72(%rsp)

    # Load 8 velocities (indices i0-2 .. i0+5) into stack [rsp + 80 .. 143]
    # velocity address = %r15 + 64 + 56*j
    vmovsd  64(%r15), %xmm0
    vmovsd  %xmm0, 80(%rsp)
    vmovsd  120(%r15), %xmm0
    vmovsd  %xmm0, 88(%rsp)
    vmovsd  176(%r15), %xmm0
    vmovsd  %xmm0, 96(%rsp)
    vmovsd  232(%r15), %xmm0
    vmovsd  %xmm0, 104(%rsp)
    vmovsd  288(%r15), %xmm0
    vmovsd  %xmm0, 112(%rsp)
    vmovsd  344(%r15), %xmm0
    vmovsd  %xmm0, 120(%rsp)
    vmovsd  400(%r15), %xmm0
    vmovsd  %xmm0, 128(%rsp)
    vmovsd  456(%r15), %xmm0
    vmovsd  %xmm0, 136(%rsp)

    # Load 6 gammas (indices i0-1 .. i0+4) into stack [rsp + 144 .. 191]
    # gamma address = %r15 + 152 + 56*j
    vmovsd  152(%r15), %xmm0
    vmovsd  %xmm0, 144(%rsp)
    vmovsd  208(%r15), %xmm0
    vmovsd  %xmm0, 152(%rsp)
    vmovsd  264(%r15), %xmm0
    vmovsd  %xmm0, 160(%rsp)
    vmovsd  320(%r15), %xmm0
    vmovsd  %xmm0, 168(%rsp)
    vmovsd  376(%r15), %xmm0
    vmovsd  %xmm0, 176(%rsp)
    vmovsd  432(%r15), %xmm0
    vmovsd  %xmm0, 184(%rsp)

    # Load constants into ymm registers
    vmovapd .four_ones(%rip), %ymm1     # m = 1.0
    vmovapd .c_1e99(%rip), %ymm10
    vmovapd .c_0_85(%rip), %ymm11
    vmovapd .c_0_75(%rip), %ymm12
    vmovapd .c_0_1(%rip), %ymm13
    vmovapd .c_0_5(%rip), %ymm14
    vmovapd .one_vec(%rip), %ymm15      # constant 1.0

    # --- j_offset = -1 ---
    vmovupd 0(%rsp), %ymm2              # p_jm2 = pressure[0..3]
    vmovupd 8(%rsp), %ymm3              # p_jm1 = pressure[1..4]
    vmovupd 24(%rsp), %ymm4             # p_jp1 = pressure[3..6]
    vmovupd 32(%rsp), %ymm5             # p_jp2 = pressure[4..7]
    vmovupd 144(%rsp), %ymm6            # gamma_j = gamma[0..3]
    vmovupd 16(%rsp), %ymm7             # p_j = pressure[2..5]
    vmovupd 80(%rsp), %ymm8             # u_jm1 = velocity[0..3]
    vmovupd 96(%rsp), %ymm9             # u_jp1 = velocity[2..5]
    call    compute_f_and_update_m

    # --- j_offset = 0 ---
    vmovupd 8(%rsp), %ymm2              # p_jm2 = pressure[1..4]
    vmovupd 16(%rsp), %ymm3             # p_jm1 = pressure[2..5]
    vmovupd 32(%rsp), %ymm4             # p_jp1 = pressure[4..7]
    vmovupd 40(%rsp), %ymm5             # p_jp2 = pressure[5..8]
    vmovupd 152(%rsp), %ymm6            # gamma_j = gamma[1..4]
    vmovupd 24(%rsp), %ymm7             # p_j = pressure[3..6]
    vmovupd 88(%rsp), %ymm8             # u_jm1 = velocity[1..4]
    vmovupd 104(%rsp), %ymm9            # u_jp1 = velocity[3..6]
    call    compute_f_and_update_m

    # --- j_offset = 1 ---
    vmovupd 16(%rsp), %ymm2             # p_jm2 = pressure[2..5]
    vmovupd 24(%rsp), %ymm3             # p_jm1 = pressure[3..6]
    vmovupd 40(%rsp), %ymm4             # p_jp1 = pressure[5..8]
    vmovupd 48(%rsp), %ymm5             # p_jp2 = pressure[6..9]
    vmovupd 160(%rsp), %ymm6            # gamma_j = gamma[2..5]
    vmovupd 32(%rsp), %ymm7             # p_j = pressure[4..7]
    vmovupd 96(%rsp), %ymm8             # u_jm1 = velocity[2..5]
    vmovupd 112(%rsp), %ymm9            # u_jp1 = velocity[4..7]
    call    compute_f_and_update_m

    # Store m to flat[i0..i0+3]
    vmovupd %ymm1, (%r13,%r14,8)

    add     $4, %r14
    jmp     .loop_i

# Subroutine: compute f for current j_offset and update m = min(m, f)
# Inputs: ymm2=p_jm2, ymm3=p_jm1, ymm4=p_jp1, ymm5=p_jp2,
#         ymm6=gamma_j, ymm7=p_j, ymm8=u_jm1, ymm9=u_jp1,
#         ymm1=m, ymm10=1e-99, ymm11=0.85, ymm12=0.75, ymm13=0.1, ymm14=0.5, ymm15=1.0
# Output: ymm1 updated
.align 16
compute_f_and_update_m:
    # d1 = |p_jp1 - p_jm1|
    vmovapd %ymm4, %ymm0
    vsubpd  %ymm3, %ymm0, %ymm0
    vandpd  .abs_mask(%rip), %ymm0, %ymm0      # ymm0 = d1

    # d2 = |p_jp2 - p_jm2|
    vsubpd  %ymm2, %ymm5, %ymm2
    vandpd  .abs_mask(%rip), %ymm2, %ymm2      # ymm2 = d2

    # beta = d1 / max(d2, 1e-99)
    vmaxpd  %ymm10, %ymm2, %ymm2
    vdivpd  %ymm2, %ymm0, %ymm3                # ymm3 = beta

    # z = d1 / (gamma_j * p_j)
    vmulpd  %ymm6, %ymm7, %ymm5                # ymm5 = gamma_j * p_j
    vdivpd  %ymm5, %ymm0, %ymm4                # ymm4 = z

    # f = (0.85 - beta) / 0.1
    vsubpd  %ymm3, %ymm11, %ymm3
    vdivpd  %ymm13, %ymm3, %ymm3
    vmaxpd  .zero_vec(%rip), %ymm3, %ymm3
    vminpd  %ymm15, %ymm3, %ymm3               # ymm3 = f (clamped to [0,1])

    # Condition: u_jp1 < u_jm1
    vcmpltpd %ymm8, %ymm9, %ymm0               # ymm0 = mask (true if u_jp1 < u_jm1)

    # f2 = (0.75 - z) / 0.5
    vsubpd  %ymm4, %ymm12, %ymm4
    vdivpd  %ymm14, %ymm4, %ymm4
    vmaxpd  .zero_vec(%rip), %ymm4, %ymm4
    vminpd  %ymm15, %ymm4, %ymm4               # ymm4 = f2 (clamped to [0,1])

    # f = max(f, f2) where condition true, else f = 1
    vmaxpd  %ymm4, %ymm3, %ymm5                # ymm5 = max(f, f2)
    vblendvpd %ymm0, %ymm5, %ymm15, %ymm3      # ymm3 = condition ? ymm5 : 1.0

    # m = min(m, f)
    vminpd  %ymm3, %ymm1, %ymm1
    ret

# Scalar loop for remainder (1-3 elements)
.align 16
.scalar_loop:
    mov     %r14, %rax            # i = i0
.scalar_loop_body:
    cmp     %rax, %rbx
    jge     .done

    # Load constants into xmm registers
    vmovsd  .c_1e99(%rip), %xmm10
    vmovsd  .c_0_85(%rip), %xmm11
    vmovsd  .c_0_75(%rip), %xmm12
    vmovsd  .c_0_1(%rip), %xmm13
    vmovsd  .c_0_5(%rip), %xmm14
    vmovsd  .one_vec(%rip), %xmm15

    vmovsd  .one_vec(%rip), %xmm1     # m = 1.0

    # Loop j = i-1, i, i+1 (3 iterations)
    mov     $3, %r8           # loop counter
    lea     -1(%rax), %rcx    # j = i-1
.scalar_j_loop:
    # Compute base address for cell j: q + 56*(j+3) = r12 + 56*j + 168
    # pressure offset 32 -> r12 + 56*j + 200
    # velocity offset 8  -> r12 + 56*j + 176
    # gamma offset 40    -> r12 + 56*j + 208
    mov     %rcx, %r9
    imul    $56, %r9, %r9
    add     %r12, %r9         # %r9 = q + 56*j

    # Load p_jm2 (j-2)
    vmovsd  200-112(%r9), %xmm2
    # Load p_jm1 (j-1)
    vmovsd  200-56(%r9), %xmm3
    # Load p_jp1 (j+1)
    vmovsd  200+56(%r9), %xmm4
    # Load p_jp2 (j+2)
    vmovsd  200+112(%r9), %xmm5
    # Load p_j
    vmovsd  200(%r9), %xmm6
    # Load gamma_j
    vmovsd  208(%r9), %xmm7
    # Load u_jm1 (j-1)
    vmovsd  176-56(%r9), %xmm8
    # Load u_jp1 (j+1)
    vmovsd  176+56(%r9), %xmm9

    # d1 = |p_jp1 - p_jm1|
    vsubsd  %xmm3, %xmm4, %xmm0
    vandpd  .abs_mask(%rip), %xmm0, %xmm0
    # d2 = |p_jp2 - p_jm2|
    vsubsd  %xmm2, %xmm5, %xmm2
    vandpd  .abs_mask(%rip), %xmm2, %xmm2
    # beta = d1 / max(d2, 1e-99)
    vmaxsd  %xmm10, %xmm2, %xmm2
    vdivsd  %xmm2, %xmm0, %xmm3        # beta
    # z = d1 / (gamma_j * p_j)
    vmulsd  %xmm6, %xmm7, %xmm5
    vdivsd  %xmm5, %xmm0, %xmm4        # z
    # f = (0.85 - beta) / 0.1
    vsubsd  %xmm3, %xmm11, %xmm3       # xmm3 = 0.85 - beta
    vdivsd  %xmm13, %xmm3, %xmm3       # xmm3 = (0.85 - beta)/0.1
    vmaxsd  .zero_vec(%rip), %xmm3, %xmm3
    vminsd  %xmm15, %xmm3, %xmm3       # f clamped to [0,1]
    # condition: u_jp1 < u_jm1
    vcmpltsd %xmm8, %xmm9, %xmm0       # mask in xmm0
    # f2 = (0.75 - z) / 0.5
    vsubsd  %xmm4, %xmm12, %xmm4       # xmm4 = 0.75 - z
    vdivsd  %xmm14, %xmm4, %xmm4       # xmm4 = (0.75 - z)/0.5
    vmaxsd  .zero_vec(%rip), %xmm4, %xmm4
    vminsd  %xmm15, %xmm4, %xmm4       # f2 clamped to [0,1]
    # f = max(f, f2) if condition else 1
    vmaxsd  %xmm4, %xmm3, %xmm5        # xmm5 = max(f, f2)
    vblendvpd %xmm15, %xmm5, %xmm3     # xmm3 = condition ? xmm5 : 1.0
    # m = min(m, f)
    vminsd  %xmm3, %xmm1, %xmm1

    inc     %rcx
    dec     %r8
    jnz     .scalar_j_loop

    # Store m to flat[i]
    vmovsd  %xmm1, (%r13,%rax,8)

    inc     %rax
    jmp     .scalar_loop_body

.done:
    add     $256, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.size spark_flattening, .-spark_flattening
