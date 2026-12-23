    .text
    .globl spark_weno
    .type spark_weno, @function

spark_weno:
    push    rbp
    mov     rbp, rsp
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15
    sub     rsp, 128          # local space

    # Arguments:
    # rdi = n
    # rsi = q
    # rdx = flat
    # xmm0 = smalldens
    # xmm1 = smallpres
    # rcx = qm
    # r8  = qp

    mov     rbx, rdi          # rbx = n
    mov     r12, rsi          # r12 = q
    mov     r13, rdx          # r13 = flat
    mov     r14, rcx          # r14 = qm
    mov     r15, r8           # r15 = qp
    movsd   xmm14, xmm0       # xmm14 = smalldens
    movsd   xmm15, xmm1       # xmm15 = smallpres

    # Loop over 7 variables
    xor     eax, eax          # eax = variable index 0..6
.Lvar_loop:
    cmp     eax, 7
    jge     .Lall_vars_done

    # Loop over cells i = 0..n-1
    xor     ecx, ecx          # ecx = i
.Li_loop:
    cmp     ecx, rbx
    jge     .Li_loop_done

    # Compute base pointer for q[i-2] variable v:
    # q[7*(i+2-2) + v] = q[7*i + v] for cell i-2? 
    # Actually: value v of cell j is at q[7*(j+2) + v]
    # For cell i-2: j = i-2, offset = 7*(i-2+2) + v = 7*i + v
    # For cell i-1: j = i-1, offset = 7*(i-1+2) + v = 7*i + 7 + v
    # For cell i:   j = i,   offset = 7*(i+0+2) + v = 7*i + 14 + v
    # For cell i+1: j = i+1, offset = 7*(i+1+2) + v = 7*i + 21 + v
    # For cell i+2: j = i+2, offset = 7*(i+2+2) + v = 7*i + 28 + v

    lea     r8, [r12 + rcx*56 + rax*8]  # base for cell i-2, var rax
    movsd   xmm0, [r8]          # q_{i-2}
    movsd   xmm1, [r8+8]        # q_{i-1}
    movsd   xmm2, [r8+16]       # q_i
    movsd   xmm3, [r8+24]       # q_{i+1}
    movsd   xmm4, [r8+32]       # q_{i+2}

    # P1 = (1/3) q_{i-2} - (7/6) q_{i-1} + (11/6) q_i
    movsd   xmm5, [one_third]
    mulsd   xmm5, xmm0
    movsd   xmm6, [seven_sixth]
    mulsd   xmm6, xmm1
    subsd   xmm5, xmm6
    movsd   xmm6, [eleven_sixth]
    mulsd   xmm6, xmm2
    addsd   xmm5, xmm6
    movapd  [rbp-16], xmm5      # P1

    # P2 = -(1/6) q_{i-1} + (5/6) q_i + (1/3) q_{i+1}
    movsd   xmm5, [one_sixth]
    mulsd   xmm5, xmm1
    movsd   xmm6, [five_sixth]
    mulsd   xmm6, xmm2
    subsd   xmm6, xmm5
    movsd   xmm5, [one_third]
    mulsd   xmm5, xmm3
    addsd   xmm6, xmm5
    movapd  [rbp-32], xmm6      # P2

    # P3 = (1/3) q_i + (5/6) q_{i+1} - (1/6) q_{i+2}
    movsd   xmm5, [one_third]
    mulsd   xmm5, xmm2
    movsd   xmm6, [five_sixth]
    mulsd   xmm6, xmm3
    addsd   xmm5, xmm6
    movsd   xmm6, [one_sixth]
    mulsd   xmm6, xmm4
    subsd   xmm5, xmm6
    movapd  [rbp-48], xmm5      # P3

    # M1 = -(1/6) q_{i-2} + (5/6) q_{i-1} + (1/3) q_i
    movsd   xmm5, [one_sixth]
    mulsd   xmm5, xmm0
    movsd   xmm6, [five_sixth]
    mulsd   xmm6, xmm1
    subsd   xmm6, xmm5
    movsd   xmm5, [one_third]
    mulsd   xmm5, xmm2
    addsd   xmm6, xmm5
    movapd  [rbp-64], xmm6      # M1

    # M2 = (1/3) q_{i-1} + (5/6) q_i - (1/6) q_{i+1}
    movsd   xmm5, [one_third]
    mulsd   xmm5, xmm1
    movsd   xmm6, [five_sixth]
    mulsd   xmm6, xmm2
    addsd   xmm5, xmm6
    movsd   xmm6, [one_sixth]
    mulsd   xmm6, xmm3
    subsd   xmm5, xmm6
    movapd  [rbp-80], xmm5      # M2

    # M3 = (11/6) q_i - (7/6) q_{i+1} + (1/3) q_{i+2}
    movsd   xmm5, [eleven_sixth]
    mulsd   xmm5, xmm2
    movsd   xmm6, [seven_sixth]
    mulsd   xmm6, xmm3
    subsd   xmm5, xmm6
    movsd   xmm6, [one_third]
    mulsd   xmm6, xmm4
    addsd   xmm5, xmm6
    movapd  [rbp-96], xmm5      # M3

    # beta1 = 13/12*(q_{i-2} - 2*q_{i-1} + q_i)^2 + 1/4*(q_{i-2} - 4*q_{i-1} + 3*q_i)^2
    movsd   xmm5, [two]
    mulsd   xmm5, xmm1
    movsd   xmm6, xmm0
    subsd   xmm6, xmm5
    addsd   xmm6, xmm2
    mulsd   xmm6, xmm6
    movsd   xmm5, [thirteen_twelfth]
    mulsd   xmm5, xmm6
    movsd   xmm6, [four]
    mulsd   xmm6, xmm1
    movsd   xmm7, xmm0
    subsd   xmm7, xmm6
    movsd   xmm6, [three]
    mulsd   xmm6, xmm2
    addsd   xmm7, xmm6
    mulsd   xmm7, xmm7
    movsd   xmm6, [one_fourth]
    mulsd   xmm6, xmm7
    addsd   xmm5, xmm6
    movapd  [rbp-112], xmm5     # beta1

    # beta2 = 13/12*(q_{i-1} - 2*q_i + q_{i+1})^2 + 1/4*(q_{i-1} - q_{i+1})^2
    movsd   xmm5, [two]
    mulsd   xmm5, xmm2
    movsd   xmm6, xmm1
    subsd   xmm6, xmm5
    addsd   xmm6, xmm3
    mulsd   xmm6, xmm6
    movsd   xmm5, [thirteen_twelfth]
    mulsd   xmm5, xmm6
    movsd   xmm6, xmm1
    subsd   xmm6, xmm3
    mulsd   xmm6, xmm6
    movsd   xmm7, [one_fourth]
    mulsd   xmm7, xmm6
    addsd   xmm5, xmm7
    movapd  [rbp-128], xmm5     # beta2

    # beta3 = 13/12*(q_i - 2*q_{i+1} + q_{i+2})^2 + 1/4*(3*q_i - 4*q_{i+1} + q_{i+2})^2
    movsd   xmm5, [two]
    mulsd   xmm5, xmm3
    movsd   xmm6, xmm2
    subsd   xmm6, xmm5
    addsd   xmm6, xmm4
    mulsd   xmm6, xmm6
    movsd   xmm5, [thirteen_twelfth]
    mulsd   xmm5, xmm6
    movsd   xmm6, [three]
    mulsd   xmm6, xmm2
    movsd   xmm7, [four]
    mulsd   xmm7, xmm3
    subsd   xmm6, xmm7
    addsd   xmm6, xmm4
    mulsd   xmm6, xmm6
    movsd   xmm7, [one_fourth]
    mulsd   xmm7, xmm6
    addsd   xmm5, xmm7
    movapd  [rbp-144], xmm5     # beta3

    # tau5 = |beta1 - beta3|
    movsd   xmm5, [rbp-112]
    movsd   xmm6, [rbp-144]
    subsd   xmm5, xmm6
    andpd   xmm5, [abs_mask]
    movapd  [rbp-160], xmm5     # tau5

    # alpha^+_k = gamma^+_k * (1 + tau5 / (beta_k + eps))
    # alpha^+1
    movsd   xmm6, [rbp-112]
    addsd   xmm6, [eps_const]
    movsd   xmm7, [rbp-160]
    divsd   xmm7, xmm6
    addsd   xmm7, [one]
    movsd   xmm6, [gamma_p1]
    mulsd   xmm6, xmm7
    movapd  [rbp-176], xmm6     # alpha_p1

    # alpha^+2
    movsd   xmm6, [rbp-128]
    addsd   xmm6, [eps_const]
    movsd   xmm7, [rbp-160]
    divsd   xmm7, xmm6
    addsd   xmm7, [one]
    movsd   xmm6, [gamma_p2]
    mulsd   xmm6, xmm7
    movapd  [rbp-192], xmm6     # alpha_p2

    # alpha^+3
    movsd   xmm6, [rbp-144]
    addsd   xmm6, [eps_const]
    movsd   xmm7, [rbp-160]
    divsd   xmm7, xmm6
    addsd   xmm7, [one]
    movsd   xmm6, [gamma_p3]
    mulsd   xmm6, xmm7
    movapd  [rbp-208], xmm6     # alpha_p3

    # sum_alpha_p = alpha_p1 + alpha_p2 + alpha_p3
    movsd   xmm5, [rbp-176]
    addsd   xmm5, [rbp-192]
    addsd   xmm5, [rbp-208]

    # omega^+_k = alpha^+_k / sum_alpha_p
    movsd   xmm6, [rbp-176]
    divsd   xmm6, xmm5
    movapd  [rbp-224], xmm6     # omega_p1
    movsd   xmm6, [rbp-192]
    divsd   xmm6, xmm5
    movapd  [rbp-240], xmm6     # omega_p2
    movsd   xmm6, [rbp-208]
    divsd   xmm6, xmm5
    movapd  [rbp-256], xmm6     # omega_p3

    # alpha^-_k = gamma^-_k * (1 + tau5 / (beta_k + eps))
    # alpha^-1
    movsd   xmm6, [rbp-112]
    addsd   xmm6, [eps_const]
    movsd   xmm7, [rbp-160]
    divsd   xmm7, xmm6
    addsd   xmm7, [one]
    movsd   xmm6, [gamma_m1]
    mulsd   xmm6, xmm7
    movapd  [rbp-272], xmm6     # alpha_m1

    # alpha^-2
    movsd   xmm6, [rbp-128]
    addsd   xmm6, [eps_const]
    movsd   xmm7, [rbp-160]
    divsd   xmm7, xmm6
    addsd   xmm7, [one]
    movsd   xmm6, [gamma_m2]
    mulsd   xmm6, xmm7
    movapd  [rbp-288], xmm6     # alpha_m2

    # alpha^-3
    movsd   xmm6, [rbp-144]
    addsd   xmm6, [eps_const]
    movsd   xmm7, [rbp-160]
    divsd   xmm7, xmm6
    addsd   xmm7, [one]
    movsd   xmm6, [gamma_m3]
    mulsd   xmm6, xmm7
    movapd  [rbp-304], xmm6     # alpha_m3

    # sum_alpha_m = alpha_m1 + alpha_m2 + alpha_m3
    movsd   xmm5, [rbp-272]
    addsd   xmm5, [rbp-288]
    addsd   xmm5, [rbp-304]

    # omega^-_k = alpha^-_k / sum_alpha_m
    movsd   xmm6, [rbp-272]
    divsd   xmm6, xmm5
    movapd  [rbp-320], xmm6     # omega_m1
    movsd   xmm6, [rbp-288]
    divsd   xmm6, xmm5
    movapd  [rbp-336], xmm6     # omega_m2
    movsd   xmm6, [rbp-304]
    divsd   xmm6, xmm5
    movapd  [rbp-352], xmm6     # omega_m3

    # u+ = f * (omega_p1*P1 + omega_p2*P2 + omega_p3*P3) + (1-f)*q_i
    # f = flat[i]
    movsd   xmm5, [r13 + rcx*8]   # f
    movsd   xmm6, [rbp-224]
    movsd   xmm7, [rbp-16]
    mulsd   xmm6, xmm7
    movsd   xmm7, [rbp-240]
    movsd   xmm8, [rbp-32]
    mulsd   xmm7, xmm8
    addsd   xmm6, xmm7
    movsd   xmm7, [rbp-256]
    movsd   xmm8, [rbp-48]
    mulsd   xmm7, xmm8
    addsd   xmm6, xmm7
    mulsd   xmm6, xmm5            # f * sum
    movsd   xmm7, [one]
    subsd   xmm7, xmm5
    mulsd   xmm7, xmm2            # (1-f) * q_i
    addsd   xmm6, xmm7
    movapd  [rbp-368], xmm6       # u+

    # u- = f * (omega_m1*M1 + omega_m2*M2 + omega_m3*M3) + (1-f)*q_i
    movsd   xmm5, [r13 + rcx*8]   # f
    movsd   xmm6, [rbp-320]
    movsd   xmm7, [rbp-64]
    mulsd   xmm6, xmm7
    movsd   xmm7, [rbp-336]
    movsd   xmm8, [rbp-80]
    mulsd   xmm7, xmm8
    addsd   xmm6, xmm7
    movsd   xmm7, [rbp-352]
    movsd   xmm8, [rbp-96]
    mulsd   xmm7, xmm8
    addsd   xmm6, xmm7
    mulsd   xmm6, xmm5            # f * sum
    movsd   xmm7, [one]
    subsd   xmm7, xmm5
    mulsd   xmm7, xmm2            # (1-f) * q_i
    addsd   xmm6, xmm7
    movapd  [rbp-384], xmm6       # u-

    # Check if (u+ - q_i)*(q_i - u-) <= 0
    movsd   xmm5, [rbp-368]
    subsd   xmm5, xmm2            # u+ - q_i
    movsd   xmm6, xmm2
    movsd   xmm7, [rbp-384]
    subsd   xmm6, xmm7            # q_i - u-
    mulsd   xmm5, xmm6
    ucomisd xmm5, [zero_const]
    jae     .Lclamp_this_cell

    # Store u+ and u- to qp and qm for this variable
    lea     r8, [r15 + rcx*56 + rax*8]
    movsd   [r8], [rbp-368]       # qp[i*7 + rax] = u+
    lea     r9, [r14 + rcx*56 + rax*8]
    movsd   [r9], [rbp-384]       # qm[i*7 + rax] = u-
    jmp     .Lskip_clamp

.Lclamp_this_cell:
    # u+ = u- = q_i
    lea     r8, [r15 + rcx*56 + rax*8]
    movsd   [r8], xmm2            # qp = q_i
    lea     r9, [r14 + rcx*56 + rax*8]
    movsd   [r9], xmm2            # qm = q_i

.Lskip_clamp:
    add     ecx, 1
    jmp     .Li_loop

.Li_loop_done:
    inc     eax
    jmp     .Lvar_loop

.Lall_vars_done:
    # Clamp densities and pressures in qm and qp
    xor     ecx, ecx
.Lclamp_loop:
    cmp     ecx, rbx
    jge     .Lclamp_done
    lea     r8, [r14 + rcx*56]    # qm cell
    movsd   xmm0, [r8]
    maxsd   xmm0, xmm14
    movsd   [r8], xmm0
    movsd   xmm0, [r8+32]
    maxsd   xmm0, xmm15
    movsd   [r8+32], xmm0
    lea     r8, [r15 + rcx*56]    # qp cell
    movsd   xmm0, [r8]
    maxsd   xmm0, xmm14
    movsd   [r8], xmm0
    movsd   xmm0, [r8+32]
    maxsd   xmm0, xmm15
    movsd   [r8+32], xmm0
    add     ecx, 1
    jmp     .Lclamp_loop

.Lclamp_done:
    add     rsp, 128
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    pop     rbp
    ret

    .section .rodata
    .align 8
eps_const:
    dq      1e-36
one:
    dq      1.0
two:
    dq      2.0
three:
    dq      3.0
four:
    dq      4.0
one_third:
    dq      0.33333333333333331
one_sixth:
    dq      0.16666666666666666
one_fourth:
    dq      0.25
five_sixth:
    dq      0.83333333333333337
seven_sixth:
    dq      1.1666666666666667
eleven_sixth:
    dq      1.8333333333333333
thirteen_twelfth:
    dq      1.0833333333333333
gamma_p1:
    dq      0.1
gamma_p2:
    dq      0.6
gamma_p3:
    dq      0.3
gamma_m1:
    dq      0.3
gamma_m2:
    dq      0.6
gamma_m3:
    dq      0.1
abs_mask:
    dq      0x3FFFFFFFFFFFFFFF, 0x3FFFFFFFFFFFFFFF
zero_const:
    dq      0.0

    .size spark_weno, .-spark_weno
