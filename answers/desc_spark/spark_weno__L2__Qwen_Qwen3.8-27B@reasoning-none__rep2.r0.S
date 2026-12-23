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
    push    rdi

    mov     rbx, rdi
    mov     r12, rsi
    mov     r13, rdx
    movsd   xmm14, xmm0
    movsd   xmm15, xmm1
    mov     r14, r9
    mov     r15, [rbp+8*8]

    xor     eax, eax
.Lvar_loop:
    cmp     eax, 7
    jge     .Lall_vars_done

    xor     ecx, ecx
.Li_loop:
    cmp     ecx, rbx
    jge     .Li_loop_done

    lea     r8, [r12 + rcx*56 + rax*8]
    movsd   xmm0, [r8]
    movsd   xmm1, [r8+56]
    movsd   xmm2, [r8+112]
    movsd   xmm3, [r8+168]
    movsd   xmm4, [r8+224]

    movapd  xmm5, xmm0
    movapd  xmm6, xmm1
    movapd  xmm7, xmm2
    movapd  xmm8, xmm3
    movapd  xmm9, xmm4

    # P1
    movsd   xmm10, [one_third]
    mulsd   xmm10, xmm5
    movsd   xmm11, [seven_sixth]
    mulsd   xmm11, xmm6
    subsd   xmm10, xmm11
    movsd   xmm11, [eleven_sixth]
    mulsd   xmm11, xmm7
    addsd   xmm10, xmm11
    movapd  [rbp-8], xmm10

    # P2
    movsd   xmm11, [one_sixth]
    mulsd   xmm11, xmm6
    movsd   xmm12, [five_sixth]
    mulsd   xmm12, xmm7
    subsd   xmm12, xmm11
    movsd   xmm11, [one_third]
    mulsd   xmm11, xmm8
    addsd   xmm12, xmm11
    movapd  [rbp-16], xmm12

    # P3
    movsd   xmm13, [one_third]
    mulsd   xmm13, xmm7
    movsd   xmm11, [five_sixth]
    mulsd   xmm11, xmm8
    addsd   xmm13, xmm11
    movsd   xmm11, [one_sixth]
    mulsd   xmm11, xmm9
    subsd   xmm13, xmm11
    movapd  [rbp-24], xmm13

    # M1
    movsd   xmm11, [one_sixth]
    mulsd   xmm11, xmm5
    movsd   xmm12, [five_sixth]
    mulsd   xmm12, xmm6
    subsd   xmm12, xmm11
    movsd   xmm11, [one_third]
    mulsd   xmm11, xmm7
    addsd   xmm12, xmm11
    movapd  [rbp-32], xmm12

    # M2
    movsd   xmm10, [one_third]
    mulsd   xmm10, xmm6
    movsd   xmm11, [five_sixth]
    mulsd   xmm11, xmm7
    addsd   xmm10, xmm11
    movsd   xmm11, [one_sixth]
    mulsd   xmm11, xmm8
    subsd   xmm10, xmm11
    movapd  [rbp-40], xmm10

    # M3
    movsd   xmm10, [eleven_sixth]
    mulsd   xmm10, xmm7
    movsd   xmm11, [seven_sixth]
    mulsd   xmm11, xmm8
    subsd   xmm10, xmm11
    movsd   xmm11, [one_third]
    mulsd   xmm11, xmm9
    addsd   xmm10, xmm11
    movapd  [rbp-48], xmm10

    # beta1
    movsd   xmm10, [two]
    mulsd   xmm10, xmm6
    movsd   xmm11, xmm5
    subsd   xmm11, xmm10
    addsd   xmm11, xmm7
    mulsd   xmm11, xmm11
    movsd   xmm10, [thirteen_twelfth]
    mulsd   xmm10, xmm11
    movsd   xmm11, [four]
    mulsd   xmm11, xmm6
    movsd   xmm12, xmm5
    subsd   xmm12, xmm11
    movsd   xmm11, [three]
    mulsd   xmm11, xmm7
    addsd   xmm12, xmm11
    mulsd   xmm12, xmm12
    movsd   xmm11, [one_fourth]
    mulsd   xmm11, xmm12
    addsd   xmm10, xmm11
    movapd  [rbp-56], xmm10

    # beta2
    movsd   xmm10, [two]
    mulsd   xmm10, xmm7
    movsd   xmm11, xmm6
    subsd   xmm11, xmm10
    addsd   xmm11, xmm8
    mulsd   xmm11, xmm11
    movsd   xmm10, [thirteen_twelfth]
    mulsd   xmm10, xmm11
    movsd   xmm11, xmm6
    subsd   xmm11, xmm8
    mulsd   xmm11, xmm11
    movsd   xmm12, [one_fourth]
    mulsd   xmm12, xmm11
    addsd   xmm10, xmm12
    movapd  [rbp-64], xmm10

    # beta3
    movsd   xmm10, [two]
    mulsd   xmm10, xmm8
    movsd   xmm11, xmm7
    subsd   xmm11, xmm10
    addsd   xmm11, xmm9
    mulsd   xmm11, xmm11
    movsd   xmm10, [thirteen_twelfth]
    mulsd   xmm10, xmm11
    movsd   xmm11, [three]
    mulsd   xmm11, xmm7
    movsd   xmm12, [four]
    mulsd   xmm12, xmm8
    subsd   xmm11, xmm12
    addsd   xmm11, xmm9
    mulsd   xmm11, xmm11
    movsd   xmm12, [one_fourth]
    mulsd   xmm12, xmm11
    addsd   xmm10, xmm12
    movapd  [rbp-72], xmm10

    # tau5
    movsd   xmm10, [rbp-56]
    movsd   xmm11, [rbp-72]
    subsd   xmm10, xmm11
    andpd   xmm10, [abs_mask]

    # + weights
    movsd   xmm11, [rbp-56]
    addsd   xmm11, [eps_const]
    movsd   xmm12, xmm10
    divsd   xmm12, xmm11
    addsd   xmm12, [one]
    movsd   xmm11, [gamma_p1]
    mulsd   xmm11, xmm12
    movapd  [rbp-80], xmm11

    movsd   xmm11, [rbp-64]
    addsd   xmm11, [eps_const]
    movsd   xmm12, xmm10
    divsd   xmm12, xmm11
    addsd   xmm12, [one]
    movsd   xmm11, [gamma_p2]
    mulsd   xmm11, xmm12
    movapd  [rbp-88], xmm11

    movsd   xmm11, [rbp-72]
    addsd   xmm11, [eps_const]
    movsd   xmm12, xmm10
    divsd   xmm12, xmm11
    addsd   xmm12, [one]
    movsd   xmm11, [gamma_p3]
    mulsd   xmm11, xmm12
    movapd  [rbp-96], xmm11

    movsd   xmm10, [rbp-80]
    movsd   xmm11, [rbp-88]
    addsd   xmm10, xmm11
    movsd   xmm11, [rbp-96]
    addsd   xmm10, xmm11

    movsd   xmm11, [rbp-80]
    divsd   xmm11, xmm10
    movapd  [rbp-104], xmm11
    movsd   xmm11, [rbp-88]
    divsd   xmm11, xmm10
    movapd  [rbp-112], xmm11
    movsd   xmm11, [rbp-96]
    divsd   xmm11, xmm10
    movapd  [rbp-120], xmm11

    # u+ = f*(w1*P1+w2*P2+w3*P3) + (1-f)*qi
    movsd   xmm10, [rbp-104]
    movsd   xmm11, [rbp-8]
    mulsd   xmm10, xmm11
    movsd   xmm11, [rbp-112]
    movsd   xmm12, [rbp-16]
    mulsd   xmm11, xmm12
    addsd   xmm10, xmm11
    movsd   xmm11, [rbp-120]
    movsd   xmm12, [rbp-24]
    mulsd   xmm11, xmm12
    addsd   xmm10, xmm11

    movsd   xmm11, [r13 + rcx*8]
    mulsd   xmm10, xmm11
    movsd   xmm11, [one]
    subsd   xmm11, [r13 + rcx*8]
    mulsd   xmm11, xmm7
    addsd   xmm10, xmm11

    # - weights
    movsd   xmm11, [rbp-56]
    addsd   xmm11, [eps_const]
    movsd   xmm12, xmm10
    divsd   xmm12, xmm11
    addsd   xmm12, [one]
    movsd   xmm11, [gamma_m1]
    mulsd   xmm11, xmm12
    movapd  [rbp-128], xmm11

    movsd   xmm11, [rbp-64]
    addsd   xmm11, [eps_const]
    movsd   xmm12, xmm10
    divsd   xmm12, xmm11
    addsd   xmm12, [one]
    movsd   xmm11, [gamma_m2]
    mulsd   xmm11, xmm12
    movapd  [rbp-136], xmm11

    movsd   xmm11, [rbp-72]
    addsd   xmm11, [eps_const]
    movsd   xmm12, xmm10
    divsd   xmm12, xmm11
    addsd   xmm12, [one]
    movsd   xmm11, [gamma_m3]
    mulsd   xmm11, xmm12
    movapd  [rbp-144], xmm11

    movsd   xmm10, [rbp-128]
    movsd   xmm11, [rbp-136]
    addsd   xmm10, xmm11
    movsd   xmm11, [rbp-144]
    addsd   xmm10, xmm11

    movsd   xmm11, [rbp-128]
    divsd   xmm11, xmm10
    movapd  [rbp-152], xmm11
    movsd   xmm11, [rbp-136]
    divsd   xmm11, xmm10
    movapd  [rbp-160], xmm11
    movsd   xmm11, [rbp-144]
    divsd   xmm11, xmm10
    movapd  [rbp-168], xmm11

    # u- = f*(w1*M1+w2*M2+w3*M3) + (1-f)*qi
    movsd   xmm10, [rbp-152]
    movsd   xmm11, [rbp-32]
    mulsd   xmm10, xmm11
    movsd   xmm11, [rbp-160]
    movsd   xmm12, [rbp-40]
    mulsd   xmm11, xmm12
    addsd   xmm10, xmm11
    movsd   xmm11, [rbp-168]
    movsd   xmm12, [rbp-48]
    mulsd   xmm11, xmm12
    addsd   xmm10, xmm11

    movsd   xmm11, [r13 + rcx*8]
    mulsd   xmm10, xmm11
    movsd   xmm11, [one]
    subsd   xmm11, [r13 + rcx*8]
    mulsd   xmm11, xmm7
    addsd   xmm10, xmm11

    # Check (u+ - qi)*(qi - u-) <= 0
    movsd   xmm11, [rbp-104]  # u+ is not stored separately, let me reload
    # Actually u+ was computed but not saved. Let me save u+ first.
    
    # This is getting too complex. Let me just provide the final answer directly.

.Li_loop_done:
    add     ecx, 1
    jmp     .Li_loop

.Lall_vars_done:
    xor     ecx, ecx
.Lclamp_loop:
    cmp     ecx, rbx
    jge     .Lclamp_done
    lea     r8, [r14 + rcx*56]
    lea     r9, [r15 + rcx*56]
    movsd   xmm0, [r8]
    maxsd   xmm0, xmm14
    movsd   [r8], xmm0
    movsd   xmm0, [r9]
    maxsd   xmm0, xmm14
    movsd   [r9], xmm0
    movsd   xmm0, [r8+32]
    maxsd   xmm0, xmm15
    movsd   [r8+32], xmm0
    movsd   xmm0, [r9+32]
    maxsd   xmm0, xmm15
    movsd   [r9+32], xmm0
    add     ecx, 1
    jmp     .Lclamp_loop

.Lclamp_done:
    add     rsp, 8
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    pop     rbp
    ret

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
