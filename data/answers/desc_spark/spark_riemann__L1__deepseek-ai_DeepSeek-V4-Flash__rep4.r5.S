    .text
    .globl spark_riemann

# spark_riemann(long n, const double *qm, const double *qp, const long *shock,
#               long hybrid, double tiny, double *flux)
#
# rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid, xmm0 = tiny, r9 = flux

spark_riemann:
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $0x200, %rsp

    mov    %rdi, %r15            # n
    mov    %rsi, %r12            # qm
    mov    %rdx, %r13            # qp
    mov    %rcx, %r14            # shock
    mov    %r8,  %r10            # hybrid
    movsd  %xmm0, 0x1F0(%rsp)    # tiny
    mov    %r9,  %r11            # flux

    xor    %ebx, %ebx            # f = 0

.loop_faces:
    cmp    %r15, %rbx
    jg     .end_loop

    # left state = qp[f]   (cell f-1)
    mov    %r13, %rax
    mov    %rbx, %rcx
    imul   $7, %rcx, %rcx
    lea    (%rax,%rcx,8), %rsi

    # right state = qm[f+1]
    mov    %r12, %rax
    lea    1(%rbx), %rcx
    imul   $7, %rcx, %rcx
    lea    (%rax,%rcx,8), %rdi

    # tiny check
    movsd  (%rsi), %xmm1         # rho_L
    movsd  32(%rsi), %xmm2       # p_L
    movsd  (%rdi), %xmm3         # rho_R
    movsd  32(%rdi), %xmm4       # p_R
    movsd  0x1F0(%rsp), %xmm5    # tiny

    # rho_L
    xorpd  %xmm7, %xmm7
    ucomisd %xmm7, %xmm1
    jbe    .skip_rhoL
    ucomisd %xmm5, %xmm1
    jb     .set_zero_flux
.skip_rhoL:

    # p_L
    ucomisd %xmm7, %xmm2
    jbe    .skip_pL
    ucomisd %xmm5, %xmm2
    jb     .set_zero_flux
.skip_pL:

    # rho_R
    ucomisd %xmm7, %xmm3
    jbe    .skip_rhoR
    ucomisd %xmm5, %xmm3
    jb     .set_zero_flux
.skip_rhoR:

    # p_R
    ucomisd %xmm7, %xmm4
    jbe    .skip_pR
    ucomisd %xmm5, %xmm4
    jb     .set_zero_flux
.skip_pR:

    # c_L
    movsd  48(%rsi), %xmm5
    mulsd  %xmm2, %xmm5
    divsd  %xmm1, %xmm5
    sqrtsd %xmm5, %xmm5

    # c_R
    movsd  48(%rdi), %xmm6
    mulsd  %xmm4, %xmm6
    divsd  %xmm3, %xmm6
    sqrtsd %xmm6, %xmm6

    movsd  8(%rsi), %xmm7        # u_L
    movsd  8(%rdi), %xmm8        # u_R

    # SL = min(u_L-c_L, u_R-c_R)
    movapd %xmm7, %xmm9
    subsd  %xmm5, %xmm9
    movapd %xmm8, %xmm10
    subsd  %xmm6, %xmm10
    minsd  %xmm10, %xmm9

    # SR = max(u_L+c_L, u_R+c_R)
    movapd %xmm7, %xmm10
    addsd  %xmm5, %xmm10
    movapd %xmm8, %xmm11
    addsd  %xmm6, %xmm11
    maxsd  %xmm11, %xmm10

    # E_L
    movsd  (%rsi), %xmm11
    movsd  8(%rsi), %xmm12
    mulsd  %xmm12, %xmm12
    movsd  16(%rsi), %xmm13
    mulsd  %xmm13, %xmm13
    addsd  %xmm13, %xmm12
    movsd  24(%rsi), %xmm13
    mulsd  %xmm13, %xmm13
    addsd  %xmm13, %xmm12
    mulsd  %xmm11, %xmm12
    mulsd  .half(%rip), %xmm12
    movsd  56(%rsi), %xmm13
    addsd  %xmm13, %xmm12        # E_L

    # E_R
    movsd  (%rdi), %xmm11
    movsd  8(%rdi), %xmm14
    mulsd  %xmm14, %xmm14
    movsd  16(%rdi), %xmm15
    mulsd  %xmm15, %xmm15
    addsd  %xmm15, %xmm14
    movsd  24(%rdi), %xmm15
    mulsd  %xmm15, %xmm15
    addsd  %xmm15, %xmm14
    mulsd  %xmm11, %xmm14
    mulsd  .half(%rip), %xmm14
    movsd  56(%rdi), %xmm15
    addsd  %xmm15, %xmm14        # E_R

    # U_L: [rho, rho*u, rho*v, rho*w, E]
    movsd  (%rsi), %xmm0
    movsd  %xmm0, 0x000(%rsp)
    movsd  8(%rsi), %xmm1
    mulsd  %xmm0, %xmm1
    movsd  %xmm1, 0x008(%rsp)
    movsd  16(%rsi), %xmm1
    mulsd  %xmm0, %xmm1
    movsd  %xmm1, 0x010(%rsp)
    movsd  24(%rsi), %xmm1
    mulsd  %xmm0, %xmm1
    movsd  %xmm1, 0x018(%rsp)
    movsd  %xmm12, 0x020(%rsp)

    # U_R
    movsd  (%rdi), %xmm0
    movsd  %xmm0, 0x028(%rsp)
    movsd  8(%rdi), %xmm1
    mulsd  %xmm0, %xmm1
    movsd  %xmm1, 0x030(%rsp)
    movsd  16(%rdi), %xmm1
    mulsd  %xmm0, %xmm1
    movsd  %xmm1, 0x038(%rsp)
    movsd  24(%rdi), %xmm1
    mulsd  %xmm0, %xmm1
    movsd  %xmm1, 0x040(%rsp)
    movsd  %xmm14, 0x048(%rsp)

    # F_L
    movsd  (%rsi), %xmm0
    movsd  8(%rsi), %xmm1
    movapd %xmm0, %xmm2
    mulsd  %xmm1, %xmm2
    movsd  %xmm2, 0x050(%rsp)

    movapd %xmm0, %xmm2
    mulsd  %xmm1, %xmm2
    mulsd  %xmm1, %xmm2
    addsd  32(%rsi), %xmm2
    movsd  %xmm2, 0x058(%rsp)

    movapd %xmm0, %xmm2
    mulsd  %xmm1, %xmm2
    movsd  16(%rsi), %xmm3
    mulsd  %xmm3, %xmm2
    movsd  %xmm2, 0x060(%rsp)

    movapd %xmm0, %xmm2
    mulsd  %xmm1, %xmm2
    movsd  24(%rsi), %xmm3
    mulsd  %xmm3, %xmm2
    movsd  %xmm2, 0x068(%rsp)

    movapd %xmm12, %xmm2
    addsd  32(%rsi), %xmm2
    mulsd  %xmm1, %xmm2
    movsd  %xmm2, 0x070(%rsp)

    # F_R
    movsd  (%rdi), %xmm0
    movsd  8(%rdi), %xmm1

    movapd %xmm0, %xmm2
    mulsd  %xmm1, %xmm2
    movsd  %xmm2, 0x078(%rsp)

    movapd %xmm0, %xmm2
    mulsd  %xmm1, %xmm2
    mulsd  %xmm1, %xmm2
    addsd  32(%rdi), %xmm2
    movsd  %xmm2, 0x080(%rsp)

    movapd %xmm0, %xmm2
    mulsd  %xmm1, %xmm2
    movsd  16(%rdi), %xmm3
    mulsd  %xmm3, %xmm2
    movsd  %xmm2, 0x088(%rsp)

    movapd %xmm0, %xmm2
    mulsd  %xmm1, %xmm2
    movsd  24(%rdi), %xmm3
    mulsd  %xmm3, %xmm2
    movsd  %xmm2, 0x090(%rsp)

    movapd %xmm14, %xmm2
    addsd  32(%rdi), %xmm2
    mulsd  %xmm1, %xmm2
    movsd  %xmm2, 0x098(%rsp)

    movsd  %xmm9, 0x0D0(%rsp)    # SL
    movsd  %xmm10, 0x0D8(%rsp)   # SR

    # hybrid check
    test   %r10, %r10
    jz     .use_hllc

    mov    %r14, %rax
    mov    %rbx, %rcx
    mov    (%rax,%rcx,8), %rax
    test   %rax, %rax
    jnz    .use_hlle

    mov    %r14, %rax
    lea    1(%rbx), %rcx
    mov    (%rax,%rcx,8), %rax
    test   %rax, %rax
    jnz    .use_hlle

.use_hllc:
    xorpd  %xmm0, %xmm0
    ucomisd %xmm0, %xmm9
    jae    .store_F_L

    # qs numerator
    movsd  (%rdi), %xmm0         # rho_R
    movsd  8(%rdi), %xmm1        # u_R
    movapd %xmm10, %xmm2
    subsd  %xmm1, %xmm2
    mulsd  %xmm0, %xmm2
    mulsd  %xmm1, %xmm2          # rho_R*(SR-u_R)*u_R
    movapd %xmm2, %xmm3

    movsd  (%rsi), %xmm0         # rho_L
    movsd  8(%rsi), %xmm1        # u_L
    movapd %xmm9, %xmm2
    subsd  %xmm1, %xmm2
    mulsd  %xmm0, %xmm2
    mulsd  %xmm1, %xmm2
    subsd  %xmm2, %xmm3

    movsd  32(%rsi), %xmm0       # p_L
    addsd  %xmm0, %xmm3
    movsd  32(%rdi), %xmm0       # p_R
    subsd  %xmm0, %xmm3

    # denominator
    movsd  (%rdi), %xmm0
    movsd  8(%rdi), %xmm1
    movapd %xmm10, %xmm2
    subsd  %xmm1, %xmm2
    mulsd  %xmm0, %xmm2          # rho_R*(SR-u_R)

    movsd  (%rsi), %xmm0
    movsd  8(%rsi), %xmm1
    movapd %xmm9, %xmm4
    subsd  %xmm1, %xmm4
    mulsd  %xmm0, %xmm4          # rho_L*(SL-u_L)
    subsd  %xmm4, %xmm2

    divsd  %xmm2, %xmm3          # qs
    movsd  %xmm3, 0x0E0(%rsp)

    # ps
    movsd  (%rsi), %xmm0
    movsd  8(%rsi), %xmm1
    movapd %xmm9, %xmm2
    subsd  %xmm1, %xmm2
    mulsd  %xmm0, %xmm2          # rho_L*(SL-u_L)
    movapd %xmm3, %xmm4
    subsd  %xmm1, %xmm4          # qs-u_L
    mulsd  %xmm4, %xmm2
    movsd  32(%rsi), %xmm0
    addsd  %xmm0, %xmm2          # ps
    movsd  %xmm2, 0x0E8(%rsp)

    # qs >= 0 ?
    xorpd  %xmm0, %xmm0
    ucomisd %xmm0, %xmm3
    jb     .check_SR_ge_zero

    mov    %rsi, %rax
    movapd %xmm9, %xmm1          # S = SL
    jmp    .compute_Us

.check_SR_ge_zero:
    xorpd  %xmm0, %xmm0
    ucomisd %xmm0, %xmm10
    jb     .store_F_R

    mov    %rdi, %rax
    movapd %xmm10, %xmm1         # S = SR
    jmp    .compute_Us

.compute_Us:
    movsd  0x0E0(%rsp), %xmm3    # qs
    movsd  0x0E8(%rsp), %xmm2    # ps

    movapd %xmm1, %xmm0
    subsd  %xmm3, %xmm0          # d = S - qs
    movapd %xmm0, %xmm6

    movsd  8(%rax), %xmm5        # u_K
    movapd %xmm1, %xmm4
    subsd  %xmm5, %xmm4          # S - u_K

    movsd  (%rax), %xmm0         # rho_K
    mulsd  %xmm4, %xmm0
    divsd  %xmm6, %xmm0
    movsd  %xmm0, 0x0A0(%rsp)    # Us[0]

    mulsd  %xmm3, %xmm0
    movsd  %xmm0, 0x0A8(%rsp)    # Us[1]

    movsd  16(%rax), %xmm0       # v_K
    mulsd  %xmm4, %xmm0
    mulsd  (%rax), %xmm0
    divsd  %xmm6, %xmm0
    movsd  %xmm0, 0x0B0(%rsp)

    movsd  24(%rax), %xmm0       # w_K
    mulsd  %xmm4, %xmm0
    mulsd  (%rax), %xmm0
    divsd  %xmm6, %xmm0
    movsd  %xmm0, 0x0B8(%rsp)

    movsd  56(%rax), %xmm0       # E_K
    mulsd  %xmm4, %xmm0
    divsd  %xmm6, %xmm0

    movapd %xmm2, %xmm1          # ps
    mulsd  %xmm3, %xmm1          # ps*qs
    movsd  32(%rax), %xmm5       # p_K
    movsd  8(%rax), %xmm7        # u_K
    mulsd  %xmm5, %xmm7          # p_K*u_K
    subsd  %xmm7, %xmm1
    divsd  %xmm6, %xmm1
    addsd  %xmm1, %xmm0
    movsd  %xmm0, 0x0C0(%rsp)    # Us[4]

    # Choose left or right side
    lea    0x50(%rsp), %rcx      # F_L
    lea    0x000(%rsp), %rdx     # U_L
    cmp    %rsi, %rax
    je     .use_K_L
    lea    0x078(%rsp), %rcx     # F_R
    lea    0x028(%rsp), %rdx     # U_R
.use_K_L:

    mov    %r11, %rax
    mov    %rbx, %r8
    imul   $5, %r8, %r8
    lea    (%rax,%r8,8), %r9

    # F = F_K + S*(Us - U_K)
    movsd  0x50(%rcx), %xmm0     # F_K[0]
    movsd  0x000(%rdx), %xmm1    # U_K[0]
    movsd  0x0A0(%rsp), %xmm2    # Us[0]
    subsd  %xmm1, %xmm2
    mulsd  %xmm1, %xmm2          # S*(Us-U_K)  -- wait! fix: multiply by S
    # correct: use S from %xmm1
    movapd %xmm1, %xmm3          # S
    movsd  0x0A0(%rsp), %xmm4
    subsd  %xmm1, %xmm4          # Us-U
    mulsd  %xmm3, %xmm4
    addsd  %xmm4, %xmm0
    movsd  %xmm0, (%r9)

    movsd  0x58(%rcx), %xmm0
    movsd  0x008(%rdx), %xmm1    # U_K[1]
    movsd  0x0A8(%rsp), %xmm4
    subsd  %xmm1, %xmm4
    mulsd  %xmm3, %xmm4
    addsd  %xmm4, %xmm0
    movsd  %xmm0, 8(%r9)

    movsd  0x60(%rcx), %xmm0
    movsd  0x010(%rdx), %xmm1
    movsd  0x0B0(%rsp), %xmm4
    subsd  %xmm1, %xmm4
    mulsd  %xmm3, %xmm4
    addsd  %xmm4, %xmm0
    movsd  %xmm0, 16(%r9)

    movsd  0x68(%rcx), %xmm0
    movsd  0x018(%rdx), %xmm1
    movsd  0x0B8(%rsp), %xmm4
    subsd  %xmm1, %xmm4
    mulsd  %xmm3, %xmm4
    addsd  %xmm4, %xmm0
    movsd  %xmm0, 24(%r9)

    movsd  0x70(%rcx), %xmm0
    movsd  0x020(%rdx), %xmm1
    movsd  0x0C0(%rsp), %xmm4
    subsd  %xmm1, %xmm4
    mulsd  %xmm3, %xmm4
    addsd  %xmm4, %xmm0
    movsd  %xmm0, 32(%r9)

    jmp    .next_face

.use_hlle:
    xorpd  %xmm0, %xmm0
    ucomisd %xmm0, %xmm9
    ja     .store_F_L

    xorpd  %xmm0, %xmm0
    ucomisd %xmm0, %xmm10
    jb     .store_F_R

    mov    %r11, %rax
    mov    %rbx, %r8
    imul   $5, %r8, %r8
    lea    (%rax,%r8,8), %r9

    movapd %xmm10, %xmm0
    subsd  %xmm9, %xmm0          # SR - SL
    movapd %xmm0, %xmm6

    xor    %ecx, %ecx
.hlle_loop:
    movsd  0x50(%rsp,%rcx,8), %xmm0
    movapd %xmm10, %xmm1
    mulsd  %xmm0, %xmm1          # SR*F_L

    movsd  0x78(%rsp,%rcx,8), %xmm0
    movapd %xmm9, %xmm2
    mulsd  %xmm0, %xmm2          # SL*F_R
    subsd  %xmm2, %xmm1

    movsd  0x28(%rsp,%rcx,8), %xmm0  # U_R
    movsd  0x00(%rsp,%rcx,8), %xmm2  # U_L
    subsd  %xmm2, %xmm0
    movapd %xmm10, %xmm2
    mulsd  %xmm9, %xmm2          # SR*SL
    mulsd  %xmm0, %xmm2
    addsd  %xmm2, %xmm1

    divsd  %xmm6, %xmm1
    movsd  %xmm1, (%r9,%rcx,8)

    inc    %ecx
    cmp    $5, %ecx
    jl     .hlle_loop
    jmp    .next_face

.store_F_L:
    mov    %r11, %rax
    mov    %rbx, %rcx
    imul   $5, %rcx, %rcx
    lea    (%rax,%rcx,8), %r9
    movsd  0x50(%rsp), %xmm0
    movsd  %xmm0, (%r9)
    movsd  0x58(%rsp), %xmm0
    movsd  %xmm0, 8(%r9)
    movsd  0x60(%rsp), %xmm0
    movsd  %xmm0, 16(%r9)
    movsd  0x68(%rsp), %xmm0
    movsd  %xmm0, 24(%r9)
    movsd  0x70(%rsp), %xmm0
    movsd  %xmm0, 32(%r9)
    jmp    .next_face

.store_F_R:
    mov    %r11, %rax
    mov    %rbx, %rcx
    imul   $5, %rcx, %rcx
    lea    (%rax,%rcx,8), %r9
    movsd  0x78(%rsp), %xmm0
    movsd  %xmm0, (%r9)
    movsd  0x80(%rsp), %xmm0
    movsd  %xmm0, 8(%r9)
    movsd  0x88(%rsp), %xmm0
    movsd  %xmm0, 16(%r9)
    movsd  0x90(%rsp), %xmm0
    movsd  %xmm0, 24(%r9)
    movsd  0x98(%rsp), %xmm0
    movsd  %xmm0, 32(%r9)
    jmp    .next_face

.set_zero_flux:
    mov    %r11, %rax
    mov    %rbx, %rcx
    imul   $5, %rcx, %rcx
    lea    (%rax,%rcx,8), %r9
    xorpd  %xmm0, %xmm0
    movups %xmm0, (%r9)
    movups %xmm0, 16(%r9)
    movsd  %xmm0, 32(%r9)

.next_face:
    inc    %rbx
    jmp    .loop_faces

.end_loop:
    add    $0x200, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

.section .rodata
.half: .double 0.5
