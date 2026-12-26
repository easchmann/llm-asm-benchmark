.section .rodata
.align 16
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
abs_mask:    .quad 0x7FFFFFFFFFFFFFFF

.section .text
.globl spark_weno
.type spark_weno, @function
spark_weno:
    # Prologue: save callee-saved registers
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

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

.cell_loop:
    cmp     %rbx, %r12
    jge     .cell_loop_end

    # Load flat[i] into xmm5
    movsd   (%r14,%r12,8), %xmm5

    # base_q = q + 56*i (since 7*8=56 bytes per cell)
    lea     (%rsi,%r12,8), %r13   # r13 = q + 8*i
    lea     (%r13,%r12,8), %r13   # r13 = q + 16*i? Wait, 56 = 7*8. Better: lea (%rsi,%r12,56), %r13
    # Actually: lea (%rsi,%r12,56), %r13  (since 56 = 7*8)
    # Let's do it correctly:
    lea     (%rsi,%r12,8), %r13   # r13 = q + 8*i
    sal     $3, %r13              # r13 *= 8? No, lea with scale 8 gives *8. We need *56.
    # Simpler: imul $56, %r12, %r13; add %rsi, %r13
    # But we can use lea with scale 8 and add: lea (%rsi,%r12,8), %r13 gives q+8*i. We need q+56*i = q+8*(7*i).
    # Since we have 7 variables per cell, the offset for variable v is v*8. The base for cell i is q + 56*i.
    # We'll compute base_q = q + 56*i using imul.
    imul    $56, %r12, %r13
    add     %rsi, %r13            # r13 = base_q

    xor     %r15, %r15            # v = 0 (offset = v*8)

.var_loop:
    # Load q0..q4 for variable v
    # q0 = base_q + v*8 + 0
    # q1 = base_q + v*8 + 56
    # q2 = base_q + v*8 + 112
    # q3 = base_q + v*8 + 168
    # q4 = base_q + v*8 + 224
    movsd   (%r13,%r15), %xmm0            # q0
    movsd   56(%r13,%r15), %xmm1          # q1
    movsd   112(%r13,%r15), %xmm2         # q2
    movsd   168(%r13,%r15), %xmm3         # q3
    movsd   224(%r13,%r15), %xmm4         # q4

    # ---- Compute beta1, beta2, beta3 ----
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

    # tau5 = |beta1 - beta3|
    movapd  %xmm8, %xmm11
    subsd   %xmm10, %xmm11
    movq    abs_mask(%rip), %xmm12
    andpd   %xmm12, %xmm11                # tau5 in xmm11

    # Add eps to beta1, beta2, beta3 (now in xmm8, xmm9, xmm10)
    movsd   c_eps(%rip), %xmm12
    addsd   %xmm12, %xmm8
    addsd   %xmm12, %xmm9
    addsd   %xmm12, %xmm10

    # ---- Compute alpha_plus and omega_plus ----
    # alpha_plus1 = gamma_p1 * (1 + tau5/(beta1+eps))
    movapd  %xmm11, %xmm12
    divsd   %xmm8, %xmm12
    addsd   c_one(%rip), %xmm12
    mulsd   c_gamma_p1(%rip), %xmm12      # xmm12 = alpha_plus1

    movapd  %xmm11, %xmm13
    divsd   %xmm9, %xmm13
    addsd   c_one(%rip), %xmm13
    mulsd   c_gamma_p2(%rip), %xmm13      # xmm13 = alpha_plus2

    movapd  %xmm11, %xmm14
    divsd   %xmm10, %xmm14
    addsd   c_one(%rip), %xmm14
    mulsd   c_gamma_p3(%rip), %xmm14      # xmm14 = alpha_plus3

    # sum_alpha_plus
    movapd  %xmm12, %xmm15
    addsd   %xmm13, %xmm15
    addsd   %xmm14, %xmm15                # xmm15 = sum_alpha_plus

    # omega_plus1,2,3
    divsd   %xmm15, %xmm12                # xmm12 = omega_plus1
    divsd   %xmm15, %xmm13                # xmm13 = omega_plus2
    divsd   %xmm15, %xmm14                # xmm14 = omega_plus3

    # Store omega_plus in red zone
    movsd   %xmm12, -8(%rsp)
    movsd   %xmm13, -16(%rsp)
    movsd   %xmm14, -24(%rsp)

    # ---- Compute alpha_minus and omega_minus ----
    movapd  %xmm11, %xmm12
    divsd   %xmm8, %xmm12
    addsd   c_one(%rip), %xmm12
    mulsd   c_gamma_m1(%rip), %xmm12      # alpha_minus1

    movapd  %xmm11, %xmm13
    divsd   %xmm9, %xmm13
    addsd   c_one(%rip), %xmm13
    mulsd   c_gamma_m2(%rip), %xmm13      # alpha_minus2

    movapd  %xmm11, %xmm14
    divsd   %xmm10, %xmm14
    addsd   c_one(%rip), %xmm14
    mulsd   c_gamma_m3(%rip), %xmm14      # alpha_minus3

    # sum_alpha_minus
    movapd  %xmm12, %xmm15
    addsd   %xmm13, %xmm15
    addsd   %xmm14, %xmm15                # xmm15 = sum_alpha_minus

    # omega_minus1,2,3
    divsd   %xmm15, %xmm12                # xmm12 = omega_minus1
    divsd   %xmm15, %xmm13                # xmm13 = omega_minus2
    divsd   %xmm15, %xmm14                # xmm14 = omega_minus3

    # Store omega_minus in red zone
    movsd   %xmm12, -32(%rsp)
    movsd   %xmm13, -40(%rsp)
    movsd   %xmm14, -48(%rsp)

    # ---- Compute sum_plus = sum omega_plus_k * P_k ----
    # Initialize sum_plus = 0 in red zone
    xorpd   %xmm15, %xmm15
    movsd   %xmm15, -56(%rsp)             # sum_plus at -56

    # P1 = 1/3*q0 - 7/6*q1 + 11/6*q2
    movapd  %xmm0, %xmm15
    mulsd   c1_3(%rip), %xmm15
    movapd  %xmm1, %xmm0
    mulsd   c7_6(%rip), %xmm0
    subsd   %xmm0, %xmm15
    movapd  %xmm2, %xmm0
    mulsd   c11_6(%rip), %xmm0
    addsd   %xmm0, %xmm15                 # xmm15 = P1
    mulsd   -8(%rsp), %xmm15              # * omega_plus1
    addsd   -56(%rsp), %xmm15
    movsd   %xmm15, -56(%rsp)             # update sum_plus

    # P2 = -1/6*q1 + 5/6*q2 + 1/3*q3
    movapd  %xmm1, %xmm15
    mulsd   c1_6(%rip), %xmm15
    movapd  %xmm2, %xmm0
    mulsd   c5_6(%rip), %xmm0
    subsd   %xmm15, %xmm0                 # 5/6*q2 - 1/6*q1
    movapd  %xmm3, %xmm15
    mulsd   c1_3(%rip), %xmm15
    addsd   %xmm15, %xmm0                 # xmm0 = P2
    mulsd   -16(%rsp), %xmm0              # * omega_plus2
    addsd   -56(%rsp), %xmm0
    movsd   %xmm0, -56(%rsp)

    # P3 = 1/3*q2 + 5/6*q3 - 1/6*q4
    movapd  %xmm2, %xmm15
    mulsd   c1_3(%rip), %xmm15
    movapd  %xmm3, %xmm0
    mulsd   c5_6(%rip), %xmm0
    addsd   %xmm0, %xmm15
    movapd  %xmm4, %xmm0
    mulsd   c1_6(%rip), %xmm0
    subsd   %xmm0, %xmm15                 # xmm15 = P3
    mulsd   -24(%rsp), %xmm15             # * omega_plus3
    addsd   -56(%rsp), %xmm15
    movsd   %xmm15, -56(%rsp)             # final sum_plus

    # ---- Compute sum_minus = sum omega_minus_k * M_k ----
    xorpd   %xmm15, %xmm15
    movsd   %xmm15, -64(%rsp)             # sum_minus at -64

    # M1 = -1/6*q0 + 5/6*q1 + 1/3*q2
    movapd  %xmm0, %xmm15
    mulsd   c1_6(%rip), %xmm15
    movapd  %xmm1, %xmm0
    mulsd   c5_6(%rip), %xmm0
    subsd   %xmm15, %xmm0                 # 5/6*q1 - 1/6*q0
    movapd  %xmm2, %xmm15
    mulsd   c1_3(%rip), %xmm15
    addsd   %xmm15, %xmm0                 # xmm0 = M1
    mulsd   -32(%rsp), %xmm0              # * omega_minus1
    addsd   -64(%rsp), %xmm0
    movsd   %xmm0, -64(%rsp)

    # M2 = 1/3*q1 + 5/6*q2 - 1/6*q3
    movapd  %xmm1, %xmm15
    mulsd   c1_3(%rip), %xmm15
    movapd  %xmm2, %xmm0
    mulsd   c5_6(%rip), %xmm0
    addsd   %xmm15, %xmm0
    movapd  %xmm3, %xmm15
    mulsd   c1_6(%rip), %xmm15
    subsd   %xmm15, %xmm0                 # xmm0 = M2
    mulsd   -40(%rsp), %xmm0              # * omega_minus2
    addsd   -64(%rsp), %xmm0
    movsd   %xmm0, -64(%rsp)

    # M3 = 11/6*q2 - 7/6*q3 + 1/3*q4
    movapd  %xmm2, %xmm15
    mulsd   c11_6(%rip), %xmm15
    movapd  %xmm3, %xmm0
    mulsd   c7_6(%rip), %xmm0
    subsd   %xmm0, %xmm15
    movapd  %xmm4, %xmm0
    mulsd   c1_3(%rip), %xmm0
    addsd   %xmm0, %xmm15                 # xmm15 = M3
    mulsd   -48(%rsp), %xmm15             # * omega_minus3
    addsd   -64(%rsp), %xmm15
    movsd   %xmm15, -64(%rsp)             # final sum_minus

    # ---- Compute u_plus and u_minus ----
    # u_plus = f * sum_plus + (1-f) * q2
    movsd   -56(%rsp), %xmm12             # sum_plus
    movsd   -64(%rsp), %xmm13             # sum_minus
    movapd  %xmm5, %xmm14                 # f
    mulsd   %xmm12, %xmm14                # f * sum_plus
    movsd   c_one(%rip), %xmm15
    subsd   %xmm5, %xmm15                 # 1-f
    mulsd   %xmm2, %xmm15                 # (1-f)*q2
    addsd   %xmm15, %xmm14                # xmm14 = u_plus

    # u_minus = f * sum_minus + (1-f) * q2
    mulsd   %xmm5, %xmm13                 # f * sum_minus
    movsd   c_one(%rip), %xmm15
    subsd   %xmm5, %xmm15
    mulsd   %xmm2, %xmm15
    addsd   %xmm15, %xmm13                # xmm13 = u_minus

    # Condition: (u_plus - q2)*(q2 - u_minus) <= 0
    movapd  %xmm14, %xmm15
    subsd   %xmm2, %xmm15                 # u_plus - q2
    movapd  %xmm2, %xmm0
    subsd   %xmm13, %xmm0                 # q2 - u_minus
    mulsd   %xmm0, %xmm15
    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm15
    jbe     .condition_true
    jmp     .condition_false

.condition_true:
    movapd  %xmm2, %xmm14
    movapd  %xmm2, %xmm13

.condition_false:
    # Apply max for density (v=0) and pressure (v=4)
    # v is in %r15 (0,8,16,24,32,40,48) -> we can compare %r15 with 0 and 32
    # Density: v=0 -> %r15 == 0
    # Pressure: v=4 -> %r15 == 32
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
    # Store to qp and qm
    # qp[7*i + v] = u_plus, qm[7*i + v] = u_minus
    # Base pointers: qp = %r10, qm = %r9
    # Index = 7*i + v = (i*7 + v/8) but v is offset in bytes (v*8). So variable index = %r15/8.
    # We can compute address = base + (i*7 + v/8)*8 = base + 56*i + %r15
    # Since %r13 = q + 56*i, we can use %r13 as base for qm/qp? But qm/qp have 7*n elements, same layout.
    # So qm + 56*i + %r15, qp + 56*i + %r15.
    movsd   %xmm14, (%r10,%r13,%rsi?)  # Wait, %r13 is base_q = q + 56*i. But qm and qp are separate arrays.
    # We need qm + 56*i + %r15. We have i in %r12. We can compute offset = 56*i + %r15.
    # We can use lea to compute address.
    lea     (%r9,%r12,8), %rax          # qm + 8*i
    lea     (%rax,%r12,8), %rax         # qm + 16*i? Not 56.
    # Better: imul $56, %r12, %rax; add %r9, %rax; add %r15, %rax
    imul    $56, %r12, %rax
    add     %r9, %rax
    add     %r15, %rax
    movsd   %xmm13, (%rax)              # qm
    imul    $56, %r12, %rax
    add     %r10, %rax
    add     %r15, %rax
    movsd   %xmm14, (%rax)              # qp

.next_var:
    add     $8, %r15
    cmp     $56, %r15                   # 7 variables * 8 = 56
    jne     .var_loop

    inc     %r12
    jmp     .cell_loop

.cell_loop_end:
    # Epilogue
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.size spark_weno, .-spark_weno
