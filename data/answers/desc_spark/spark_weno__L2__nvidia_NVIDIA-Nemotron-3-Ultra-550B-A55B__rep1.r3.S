.section .rodata
.align 32
c1_3:        .double 0.33333333333333331483      # 1/3
c7_6:        .double 1.1666666666666667407       # 7/6
c11_6:       .double 1.8333333333333332593       # 11/6
c1_6:        .double 0.16666666666666665741      # 1/6
c5_6:        .double 0.83333333333333337034      # 5/6
c13_12:      .double 1.0833333333333332593       # 13/12
c1_4:        .double 0.25                        # 1/4
c_gamma_p1:  .double 0.1
c_gamma_p2:  .double 0.6
c_gamma_p3:  .double 0.3
c_gamma_m1:  .double 0.3
c_gamma_m2:  .double 0.6
c_gamma_m3:  .double 0.1
c_one:       .double 1.0
c_eps:       .double 1e-36
abs_mask:    .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF

.section .text
.globl spark_weno
.type spark_weno, @function
spark_weno:
    # Prologue
    push    %rbp
    mov     %rsp, %rbp
    # Save callee-saved GPRs
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    # Allocate stack space for saved XMMs (10*16=160) + temporaries (~20*8=160) = 320 bytes. Align to 32.
    sub     $320, %rsp

    # Save callee-saved XMM registers (XMM6-XMM15) at [rbp-320 ... rbp-160]
    movaps  %xmm6, -320(%rbp)
    movaps  %xmm7, -304(%rbp)
    movaps  %xmm8, -288(%rbp)
    movaps  %xmm9, -272(%rbp)
    movaps  %xmm10, -256(%rbp)
    movaps  %xmm11, -240(%rbp)
    movaps  %xmm12, -224(%rbp)
    movaps  %xmm13, -208(%rbp)
    movaps  %xmm14, -192(%rbp)
    movaps  %xmm15, -176(%rbp)

    # Arguments (System V AMD64 ABI):
    # rdi = n (long)
    # rsi = q (const double*)
    # rdx = flat (const double*)
    # xmm0 = smalldens (double)
    # xmm1 = smallpres (double)
    # rcx = qm (double*)
    # r8  = qp (double*)

    mov     %rdi, %rbx            # n
    mov     %rcx, %r9             # qm
    mov     %r8,  %r10            # qp
    mov     %rdx, %r14            # flat
    movapd  %xmm0, %xmm6          # smalldens (keep in xmm6)
    movapd  %xmm1, %xmm7          # smallpres (keep in xmm7)
    xor     %r12, %r12            # i = 0

    # Stack slot offsets (relative to %rbp, negative)
    # Temporaries start at -160(%rbp) downwards
    .equ S_BETA1,   -160
    .equ S_BETA2,   -168
    .equ S_BETA3,   -176
    .equ S_TAU5,    -184
    .equ S_ALPHA_P1,-192
    .equ S_ALPHA_P2,-200
    .equ S_ALPHA_P3,-208
    .equ S_SUM_ALPHA_P, -216
    .equ S_OMEGA_P1,-224
    .equ S_OMEGA_P2,-232
    .equ S_OMEGA_P3,-240
    .equ S_ALPHA_M1,-248
    .equ S_ALPHA_M2,-256
    .equ S_ALPHA_M3,-264
    .equ S_SUM_ALPHA_M, -272
    .equ S_OMEGA_M1,-280
    .equ S_OMEGA_M2,-288
    .equ S_OMEGA_M3,-296
    .equ S_SUM_P,   -304
    .equ S_SUM_M,   -312

.cell_loop:
    cmp     %rbx, %r12
    jge     .cell_loop_end

    # Load flat[i] into xmm5
    movsd   (%r14,%r12,8), %xmm5

    # Compute 56*i (bytes per cell = 7*8 = 56)
    imul    $56, %r12, %r11
    # base_q = q + 56*i
    lea     (%rsi, %r11), %r13

    xor     %r15, %r15            # v_offset = 0

.var_loop:
    # Load q0..q4 for variable v (offsets: 0, 56, 112, 168, 224)
    movsd   (%r13,%r15), %xmm0            # q0 (q_{i-2})
    movsd   56(%r13,%r15), %xmm1          # q1 (q_{i-1})
    movsd   112(%r13,%r15), %xmm2         # q2 (q_i)
    movsd   168(%r13,%r15), %xmm3         # q3 (q_{i+1})
    movsd   224(%r13,%r15), %xmm4         # q4 (q_{i+2})

    # ---- Compute beta1 ----
    # beta1 = 13/12*(q0 - 2*q1 + q2)^2 + 1/4*(q0 - 4*q1 + 3*q2)^2
    movapd  %xmm1, %xmm8
    addsd   %xmm1, %xmm8                  # 2*q1
    movapd  %xmm0, %xmm9
    addsd   %xmm2, %xmm9                  # q0+q2
    subsd   %xmm8, %xmm9                  # t1 = q0 - 2*q1 + q2
    mulsd   %xmm9, %xmm9                  # t1^2
    movsd   c13_12(%rip), %xmm8
    mulsd   %xmm9, %xmm8                  # 13/12 * t1^2

    movapd  %xmm1, %xmm9
    addsd   %xmm9, %xmm9                  # 2*q1
    addsd   %xmm9, %xmm9                  # 4*q1
    movapd  %xmm0, %xmm10
    movapd  %xmm2, %xmm11
    addsd   %xmm11, %xmm11                # 2*q2
    addsd   %xmm2, %xmm11                 # 3*q2
    addsd   %xmm11, %xmm10                # q0 + 3*q2
    subsd   %xmm9, %xmm10                 # t2 = q0 - 4*q1 + 3*q2
    mulsd   %xmm10, %xmm10                # t2^2
    movsd   c1_4(%rip), %xmm9
    mulsd   %xmm10, %xmm9                 # 1/4 * t2^2
    addsd   %xmm9, %xmm8                  # beta1 in xmm8
    movsd   %xmm8, S_BETA1(%rbp)

    # beta2 = 13/12*(q1 - 2*q2 + q3)^2 + 1/4*(q1 - q3)^2
    movapd  %xmm2, %xmm9
    addsd   %xmm2, %xmm9                  # 2*q2
    movapd  %xmm1, %xmm10
    addsd   %xmm3, %xmm10                 # q1+q3
    subsd   %xmm9, %xmm10                 # t3 = q1 - 2*q2 + q3
    mulsd   %xmm10, %xmm10                # t3^2
    movsd   c13_12(%rip), %xmm9
    mulsd   %xmm10, %xmm9                 # 13/12 * t3^2

    movapd  %xmm1, %xmm10
    subsd   %xmm3, %xmm10                 # t4 = q1 - q3
    mulsd   %xmm10, %xmm10                # t4^2
    movsd   c1_4(%rip), %xmm11
    mulsd   %xmm10, %xmm11                # 1/4 * t4^2
    addsd   %xmm11, %xmm9                 # beta2 in xmm9
    movsd   %xmm9, S_BETA2(%rbp)

    # beta3 = 13/12*(q2 - 2*q3 + q4)^2 + 1/4*(3*q2 - 4*q3 + q4)^2
    movapd  %xmm3, %xmm10
    addsd   %xmm3, %xmm10                 # 2*q3
    movapd  %xmm2, %xmm11
    addsd   %xmm4, %xmm11                 # q2+q4
    subsd   %xmm10, %xmm11                # t5 = q2 - 2*q3 + q4
    mulsd   %xmm11, %xmm11                # t5^2
    movsd   c13_12(%rip), %xmm10
    mulsd   %xmm11, %xmm10                # 13/12 * t5^2

    movapd  %xmm2, %xmm11
    addsd   %xmm11, %xmm11                # 2*q2
    addsd   %xmm2, %xmm11                 # 3*q2
    movapd  %xmm3, %xmm12
    addsd   %xmm12, %xmm12                # 2*q3
    addsd   %xmm12, %xmm12                # 4*q3
    movapd  %xmm4, %xmm13
    addsd   %xmm13, %xmm11                # 3*q2 + q4
    subsd   %xmm12, %xmm11                # t6 = 3*q2 - 4*q3 + q4
    mulsd   %xmm11, %xmm11                # t6^2
    movsd   c1_4(%rip), %xmm12
    mulsd   %xmm11, %xmm12                # 1/4 * t6^2
    addsd   %xmm12, %xmm10                # beta3 in xmm10
    movsd   %xmm10, S_BETA3(%rbp)

    # tau5 = |beta1 - beta3|
    movapd  %xmm8, %xmm11
    subsd   %xmm10, %xmm11
    movapd  abs_mask(%rip), %xmm12
    andpd   %xmm12, %xmm11                # tau5 in xmm11
    movsd   %xmm11, S_TAU5(%rbp)

    # Add eps to beta1, beta2, beta3
    movsd   c_eps(%rip), %xmm11
    movsd   S_BETA1(%rbp), %xmm12
    addsd   %xmm11, %xmm12
    movsd   %xmm12, S_BETA1(%rbp)
    movsd   S_BETA2(%rbp), %xmm12
    addsd   %xmm11, %xmm12
    movsd   %xmm12, S_BETA2(%rbp)
    movsd   S_BETA3(%rbp), %xmm12
    addsd   %xmm11, %xmm12
    movsd   %xmm12, S_BETA3(%rbp)

    # ---- Compute alpha_plus and omega_plus ----
    # alpha_plus1 = gamma_p1 * (1 + tau5/(beta1+eps))
    movsd   S_TAU5(%rbp), %xmm11
    divsd   S_BETA1(%rbp), %xmm11
    addsd   c_one(%rip), %xmm11
    mulsd   c_gamma_p1(%rip), %xmm11
    movsd   %xmm11, S_ALPHA_P1(%rbp)

    movsd   S_TAU5(%rbp), %xmm11
    divsd   S_BETA2(%rbp), %xmm11
    addsd   c_one(%rip), %xmm11
    mulsd   c_gamma_p2(%rip), %xmm11
    movsd   %xmm11, S_ALPHA_P2(%rbp)

    movsd   S_TAU5(%rbp), %xmm11
    divsd   S_BETA3(%rbp), %xmm11
    addsd   c_one(%rip), %xmm11
    mulsd   c_gamma_p3(%rip), %xmm11
    movsd   %xmm11, S_ALPHA_P3(%rbp)

    # sum_alpha_plus
    movsd   S_ALPHA_P1(%rbp), %xmm11
    addsd   S_ALPHA_P2(%rbp), %xmm11
    addsd   S_ALPHA_P3(%rbp), %xmm11
    movsd   %xmm11, S_SUM_ALPHA_P(%rbp)

    # omega_plus1,2,3
    movsd   S_ALPHA_P1(%rbp), %xmm11
    divsd   S_SUM_ALPHA_P(%rbp), %xmm11
    movsd   %xmm11, S_OMEGA_P1(%rbp)

    movsd   S_ALPHA_P2(%rbp), %xmm11
    divsd   S_SUM_ALPHA_P(%rbp), %xmm11
    movsd   %xmm11, S_OMEGA_P2(%rbp)

    movsd   S_ALPHA_P3(%rbp), %xmm11
    divsd   S_SUM_ALPHA_P(%rbp), %xmm11
    movsd   %xmm11, S_OMEGA_P3(%rbp)

    # ---- Compute alpha_minus and omega_minus ----
    movsd   S_TAU5(%rbp), %xmm11
    divsd   S_BETA1(%rbp), %xmm11
    addsd   c_one(%rip), %xmm11
    mulsd   c_gamma_m1(%rip), %xmm11
    movsd   %xmm11, S_ALPHA_M1(%rbp)

    movsd   S_TAU5(%rbp), %xmm11
    divsd   S_BETA2(%rbp), %xmm11
    addsd   c_one(%rip), %xmm11
    mulsd   c_gamma_m2(%rip), %xmm11
    movsd   %xmm11, S_ALPHA_M2(%rbp)

    movsd   S_TAU5(%rbp), %xmm11
    divsd   S_BETA3(%rbp), %xmm11
    addsd   c_one(%rip), %xmm11
    mulsd   c_gamma_m3(%rip), %xmm11
    movsd   %xmm11, S_ALPHA_M3(%rbp)

    # sum_alpha_minus
    movsd   S_ALPHA_M1(%rbp), %xmm11
    addsd   S_ALPHA_M2(%rbp), %xmm11
    addsd   S_ALPHA_M3(%rbp), %xmm11
    movsd   %xmm11, S_SUM_ALPHA_M(%rbp)

    # omega_minus1,2,3
    movsd   S_ALPHA_M1(%rbp), %xmm11
    divsd   S_SUM_ALPHA_M(%rbp), %xmm11
    movsd   %xmm11, S_OMEGA_M1(%rbp)

    movsd   S_ALPHA_M2(%rbp), %xmm11
    divsd   S_SUM_ALPHA_M(%rbp), %xmm11
    movsd   %xmm11, S_OMEGA_M2(%rbp)

    movsd   S_ALPHA_M3(%rbp), %xmm11
    divsd   S_SUM_ALPHA_M(%rbp), %xmm11
    movsd   %xmm11, S_OMEGA_M3(%rbp)

    # ---- Compute sum_plus = sum omega_plus_k * P_k ----
    xorpd   %xmm11, %xmm11
    movsd   %xmm11, S_SUM_P(%rbp)

    # P1 = 1/3*q0 - 7/6*q1 + 11/6*q2
    movapd  %xmm0, %xmm12
    mulsd   c1_3(%rip), %xmm12
    movapd  %xmm1, %xmm13
    mulsd   c7_6(%rip), %xmm13
    subsd   %xmm13, %xmm12
    movapd  %xmm2, %xmm13
    mulsd   c11_6(%rip), %xmm13
    addsd   %xmm13, %xmm12                # xmm12 = P1
    mulsd   S_OMEGA_P1(%rbp), %xmm12
    addsd   S_SUM_P(%rbp), %xmm12
    movsd   %xmm12, S_SUM_P(%rbp)

    # P2 = -1/6*q1 + 5/6*q2 + 1/3*q3
    movapd  %xmm1, %xmm12
    mulsd   c1_6(%rip), %xmm12
    movapd  %xmm2, %xmm13
    mulsd   c5_6(%rip), %xmm13
    subsd   %xmm12, %xmm13                # 5/6*q2 - 1/6*q1
    movapd  %xmm3, %xmm12
    mulsd   c1_3(%rip), %xmm12
    addsd   %xmm12, %xmm13                # xmm13 = P2
    mulsd   S_OMEGA_P2(%rbp), %xmm13
    addsd   S_SUM_P(%rbp), %xmm13
    movsd   %xmm13, S_SUM_P(%rbp)

    # P3 = 1/3*q2 + 5/6*q3 - 1/6*q4
    movapd  %xmm2, %xmm12
    mulsd   c1_3(%rip), %xmm12
    movapd  %xmm3, %xmm13
    mulsd   c5_6(%rip), %xmm13
    addsd   %xmm13, %xmm12
    movapd  %xmm4, %xmm13
    mulsd   c1_6(%rip), %xmm13
    subsd   %xmm13, %xmm12                # xmm12 = P3
    mulsd   S_OMEGA_P3(%rbp), %xmm12
    addsd   S_SUM_P(%rbp), %xmm12
    movsd   %xmm12, S_SUM_P(%rbp)

    # ---- Compute sum_minus = sum omega_minus_k * M_k ----
    xorpd   %xmm11, %xmm11
    movsd   %xmm11, S_SUM_M(%rbp)

    # M1 = -1/6*q0 + 5/6*q1 + 1/3*q2
    movapd  %xmm0, %xmm12
    mulsd   c1_6(%rip), %xmm12
    movapd  %xmm1, %xmm13
    mulsd   c5_6(%rip), %xmm13
    subsd   %xmm12, %xmm13                # 5/6*q1 - 1/6*q0
    movapd  %xmm2, %xmm12
    mulsd   c1_3(%rip), %xmm12
    addsd   %xmm12, %xmm13                # xmm13 = M1
    mulsd   S_OMEGA_M1(%rbp), %xmm13
    addsd   S_SUM_M(%rbp), %xmm13
    movsd   %xmm13, S_SUM_M(%rbp)

    # M2 = 1/3*q1 + 5/6*q2 - 1/6*q3
    movapd  %xmm1, %xmm12
    mulsd   c1_3(%rip), %xmm12
    movapd  %xmm2, %xmm13
    mulsd   c5_6(%rip), %xmm13
    addsd   %xmm12, %xmm13
    movapd  %xmm3, %xmm12
    mulsd   c1_6(%rip), %xmm12
    subsd   %xmm12, %xmm13                # xmm13 = M2
    mulsd   S_OMEGA_M2(%rbp), %xmm13
    addsd   S_SUM_M(%rbp), %xmm13
    movsd   %xmm13, S_SUM_M(%rbp)

    # M3 = 11/6*q2 - 7/6*q3 + 1/3*q4
    movapd  %xmm2, %xmm12
    mulsd   c11_6(%rip), %xmm12
    movapd  %xmm3, %xmm13
    mulsd   c7_6(%rip), %xmm13
    subsd   %xmm13, %xmm12
    movapd  %xmm4, %xmm13
    mulsd   c1_3(%rip), %xmm13
    addsd   %xmm13, %xmm12                # xmm12 = M3
    mulsd   S_OMEGA_M3(%rbp), %xmm12
    addsd   S_SUM_M(%rbp), %xmm12
    movsd   %xmm12, S_SUM_M(%rbp)

    # ---- Compute u_plus and u_minus ----
    movsd   S_SUM_P(%rbp), %xmm12         # sum_plus
    movsd   S_SUM_M(%rbp), %xmm13         # sum_minus
    movapd  %xmm5, %xmm14                 # f
    mulsd   %xmm12, %xmm14                # f * sum_plus
    movsd   c_one(%rip), %xmm15
    subsd   %xmm5, %xmm15                 # 1-f
    mulsd   %xmm2, %xmm15                 # (1-f)*q2
    addsd   %xmm15, %xmm14                # xmm14 = u_plus

    mulsd   %xmm5, %xmm13                 # f * sum_minus
    movsd   c_one(%rip), %xmm15
    subsd   %xmm5, %xmm15
    mulsd   %xmm2, %xmm15
    addsd   %xmm15, %xmm13                # xmm13 = u_minus

    # Condition: (u_plus - q2)*(q2 - u_minus) <= 0
    movapd  %xmm14, %xmm15
    subsd   %xmm2, %xmm15                 # u_plus - q2
    movapd  %xmm2, %xmm12
    subsd   %xmm13, %xmm12                # q2 - u_minus
    mulsd   %xmm12, %xmm15
    xorpd   %xmm12, %xmm12
    ucomisd %xmm12, %xmm15
    jbe     .condition_true
    jmp     .condition_false

.condition_true:
    movapd  %xmm2, %xmm14
    movapd  %xmm2, %xmm13

.condition_false:
    # Apply max for density (v=0) and pressure (v=4)
    # v_offset in %r15: 0 for density, 32 for pressure
    cmp     $0, %r15
    je      .apply_density
    cmp     $32, %r15
    je      .apply_pressure
    jmp     .store_values

.apply_density:
    maxsd   %xmm6, %xmm14                 # u_plus = max(u_plus, smalldens)
    maxsd   %xmm6, %xmm13                 # u_minus = max(u_minus, smalldens)
    jmp     .store_values

.apply_pressure:
    maxsd   %xmm7, %xmm14                 # u_plus = max(u_plus, smallpres)
    maxsd   %xmm7, %xmm13                 # u_minus = max(u_minus, smallpres)

.store_values:
    # Store to qp and qm: base + 56*i + v_offset
    lea     (%r9, %r11), %rax             # qm + 56*i
    add     %r15, %rax
    movsd   %xmm13, (%rax)                # qm
    lea     (%r10, %r11), %rax            # qp + 56*i
    add     %r15, %rax
    movsd   %xmm14, (%rax)                # qp

.next_var:
    add     $8, %r15
    cmp     $56, %r15
    jne     .var_loop

    inc     %r12
    jmp     .cell_loop

.cell_loop_end:
    # Restore XMM registers
    movaps  -320(%rbp), %xmm6
    movaps  -304(%rbp), %xmm7
    movaps  -288(%rbp), %xmm8
    movaps  -272(%rbp), %xmm9
    movaps  -256(%rbp), %xmm10
    movaps  -240(%rbp), %xmm11
    movaps  -224(%rbp), %xmm12
    movaps  -208(%rbp), %xmm13
    movaps  -192(%rbp), %xmm14
    movaps  -176(%rbp), %xmm15

    # Deallocate stack
    add     $320, %rsp

    # Restore GPRs
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.size spark_weno, .-spark_weno
