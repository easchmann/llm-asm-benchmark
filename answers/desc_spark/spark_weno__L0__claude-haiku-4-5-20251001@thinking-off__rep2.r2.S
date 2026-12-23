/* x86-64 assembly implementation of spark_weno */

.globl spark_weno

.section .rodata
const_13_12: .double 1.0833333333333333   /* 13/12 */
const_0_25:  .double 0.25
const_0_1:   .double 0.1
const_0_6:   .double 0.6
const_0_3:   .double 0.3
const_1e36:  .double 1e-36
const_1_0:   .double 1.0
const_2_6:   .double 0.33333333333333333  /* 2/6 */
const_n7_6:  .double -1.1666666666666667  /* -7/6 */
const_11_6:  .double 1.8333333333333333   /* 11/6 */
const_n1_6:  .double -0.16666666666666667 /* -1/6 */
const_5_6:   .double 0.8333333333333333   /* 5/6 */

spark_weno:
    /* Arguments (System V calling convention):
       rdi = n
       rsi = q
       rdx = flat
       xmm0 = smalldens
       xmm1 = smallpres
       r8 = qm
       r9 = qp
    */
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    sub rsp, 64
    
    mov r12, rdi        /* r12 = n */
    mov r13, rsi        /* r13 = q */
    mov r14, rdx        /* r14 = flat */
    mov rbx, r8         /* rbx = qm */
    /* r9 = qp */
    
    movsd [rbp - 8], xmm0   /* smalldens on stack */
    movsd [rbp - 16], xmm1  /* smallpres on stack */
    
    xor r10, r10        /* r10 = i */

.loop_i:
    cmp r10, r12
    jge .end_loop_i
    
    mov rax, [r14 + r10 * 8]  /* Load flat[i] as 64-bit */
    movq xmm0, rax
    
    xor r11, r11        /* r11 = v */

.loop_v:
    cmp r11, 7
    jge .end_loop_v
    
    /* Compute base offset: (i+2)*7*8 + v*8 */
    mov rax, r10
    add rax, 2          /* i+2 */
    imul rax, 56        /* (i+2)*7*8 */
    add rax, r11
    shl rax, 3          /* (i+2)*7 + v; then *8 */
    
    /* Load s0, s1, s2, s3, s4 from q */
    /* s0 = Q(i-2, v) = q[7*(i-2+2) + v] = q[7*i + v] */
    movsd xmm2, [r13 + rax - 224]  /* Q(i-2, v) */
    /* s1 = Q(i-1, v) */
    movsd xmm3, [r13 + rax - 168]  /* Q(i-1, v) */
    /* s2 = Q(i, v) */
    movsd xmm4, [r13 + rax - 112]  /* Q(i, v) */
    /* s3 = Q(i+1, v) */
    movsd xmm5, [r13 + rax - 56]   /* Q(i+1, v) */
    /* s4 = Q(i+2, v) */
    movsd xmm6, [r13 + rax]        /* Q(i+2, v) */
    
    /* Calculate b1: 13/12 * (s0 - 2*s1 + s2)^2 + 1/4 * (s0 - 4*s1 + 3*s2)^2 */
    movapd xmm7, xmm2
    movapd xmm8, xmm3
    addsd xmm8, xmm8    /* 2*s1 */
    subsd xmm7, xmm8
    addsd xmm7, xmm4    /* t = s0 - 2*s1 + s2 */
    
    movapd xmm8, xmm3
    addsd xmm8, xmm8
    addsd xmm8, xmm8    /* 4*s1 */
    movapd xmm9, xmm2
    subsd xmm9, xmm8
    movapd xmm8, xmm4
    addsd xmm8, xmm4
    addsd xmm8, xmm4    /* 3*s2 */
    addsd xmm9, xmm8    /* u = s0 - 4*s1 + 3*s2 */
    
    movapd xmm10, xmm7
    mulsd xmm10, xmm7
    mulsd xmm10, [rel const_13_12]
    movapd xmm11, xmm9
    mulsd xmm11, xmm9
    mulsd xmm11, [rel const_0_25]
    addsd xmm10, xmm11  /* b1 */
    
    /* Calculate b2: 13/12 * (s1 - 2*s2 + s3)^2 + 1/4 * (s1 - s3)^2 */
    movapd xmm7, xmm3
    movapd xmm8, xmm4
    addsd xmm8, xmm8    /* 2*s2 */
    subsd xmm7, xmm8
    addsd xmm7, xmm5    /* t = s1 - 2*s2 + s3 */
    
    movapd xmm8, xmm3
    subsd xmm8, xmm5    /* u = s1 - s3 */
    
    movapd xmm11, xmm7
    mulsd xmm11, xmm7
    mulsd xmm11, [rel const_13_12]
    movapd xmm12, xmm8
    mulsd xmm12, xmm8
    mulsd xmm12, [rel const_0_25]
    addsd xmm11, xmm12  /* b2 */
    
    /* Calculate b3: 13/12 * (s2 - 2*s3 + s4)^2 + 1/4 * (3*s2 - 4*s3 + s4)^2 */
    movapd xmm7, xmm4
    movapd xmm8, xmm5
    addsd xmm8, xmm8    /* 2*s3 */
    subsd xmm7, xmm8
    addsd xmm7, xmm6    /* t = s2 - 2*s3 + s4 */
    
    movapd xmm8, xmm4
    addsd xmm8, xmm4
    addsd xmm8, xmm4    /* 3*s2 */
    movapd xmm9, xmm5
    addsd xmm9, xmm5
    addsd xmm9, xmm9    /* 4*s3 */
    subsd xmm8, xmm9
    addsd xmm8, xmm6    /* u = 3*s2 - 4*s3 + s4 */
    
    movapd xmm12, xmm7
    mulsd xmm12, xmm7
    mulsd xmm12, [rel const_13_12]
    movapd xmm13, xmm8
    mulsd xmm13, xmm8
    mulsd xmm13, [rel const_0_25]
    addsd xmm12, xmm13  /* b3 */
    
    /* tau = |b1 - b3| */
    movapd xmm7, xmm10
    subsd xmm7, xmm12
    movapd xmm8, xmm7
    xorpd xmm9, xmm9
    comisd xmm7, xmm9
    jbe .tau_neg
    jmp .tau_pos
.tau_neg:
    xorpd xmm7, xmm7
    subsd xmm7, xmm8
.tau_pos:                  /* xmm7 = tau */
    
    /* b1 = 1 + tau / (b1 + 1e-36) */
    movapd xmm8, xmm10
    addsd xmm8, [rel const_1e36]
    movapd xmm9, xmm7
    divsd xmm9, xmm8
    addsd xmm9, [rel const_1_0]
    movapd xmm10, xmm9
    
    /* b2 = 1 + tau / (b2 + 1e-36) */
    movapd xmm8, xmm11
    addsd xmm8, [rel const_1e36]
    movapd xmm9, xmm7
    divsd xmm9, xmm8
    addsd xmm9, [rel const_1_0]
    movapd xmm11, xmm9
    
    /* b3 = 1 + tau / (b3 + 1e-36) */
    movapd xmm8, xmm12
    addsd xmm8, [rel const_1e36]
    movapd xmm9, xmm7
    divsd xmm9, xmm8
    addsd xmm9, [rel const_1_0]
    movapd xmm12, xmm9
    
    /* Calculate up */
    /* a1 = 0.1*b1, a2 = 0.6*b2, a3 = 0.3*b3 */
    movapd xmm7, xmm10
    mulsd xmm7, [rel const_0_1]
    movapd xmm8, xmm11
    mulsd xmm8, [rel const_0_6]
    movapd xmm9, xmm12
    mulsd xmm9, [rel const_0_3]
    
    /* inv = 1 / (a1 + a2 + a3) */
    movapd xmm13, xmm7
    addsd xmm13, xmm8
    addsd xmm13, xmm9
    movsd xmm14, [rel const_1_0]
    divsd xmm14, xmm13
    
    /* up = inv*a1*(2/6*s0 - 7/6*s1 + 11/6*s2) + inv*a2*(-1/6*s1 + 5/6*s2 + 2/6*s3) + inv*a3*(2/6*s2 + 5/6*s3 - 1/6*s4) */
    movapd xmm13, xmm2
    mulsd xmm13, [rel const_2_6]
    movapd xmm15, xmm3
    mulsd xmm15, [rel const_n7_6]
    addsd xmm13, xmm15
    movapd xmm15, xmm4
    mulsd xmm15, [rel const_11_6]
    addsd xmm13, xmm15
    mulsd xmm13, xmm7
    mulsd xmm13, xmm14
    
    movapd xmm15, xmm3
    mulsd xmm15, [rel const_n1_6]
    movapd xmm1, xmm4
    mulsd xmm1, [rel const_5_6]
    addsd xmm15, xmm1
    movapd xmm1, xmm5
    mulsd xmm1, [rel const_2_6]
    addsd xmm15, xmm1
    mulsd xmm15, xmm8
    mulsd xmm15, xmm14
    addsd xmm13, xmm15
    
    movapd xmm15, xmm4
    mulsd xmm15, [rel const_2_6]
    movapd xmm1, xmm5
    mulsd xmm1, [rel const_5_6]
    addsd xmm15, xmm1
    movapd xmm1, xmm6
    mulsd xmm1, [rel const_n1_6]
    addsd xmm15, xmm1
    mulsd xmm15, xmm9
    mulsd xmm15, xmm14
    addsd xmm13, xmm15
    
    /* up = f*up + (1-f)*s2 */
    movq rax, xmm0      /* Get f back */
    movq xmm1, rax
    movapd xmm15, xmm1
    mulsd xmm15, xmm13
    movsd xmm1, [rel const_1_0]
    movq rax, xmm0
    movq xmm2, rax
    subsd xmm1, xmm2
    mulsd xmm1, xmm4
    addsd xmm15, xmm1
    
    movsd [rsp], xmm15    /* Save up */
    
    /* Calculate um */
    /* a1 = 0.3*b1, a2 = 0.6*b2, a3 = 0.1*b3 */
    movapd xmm7, xmm10
    mulsd xmm7, [rel const_0_3]
    movapd xmm8, xmm11
    mulsd xmm8, [rel const_0_6]
    movapd xmm9, xmm12
    mulsd xmm9, [rel const_0_1]
    
    /* inv = 1 / (a1 + a2 + a3) */
    movapd xmm13, xmm7
    addsd xmm13, xmm8
    addsd xmm13, xmm9
    movsd xmm14, [rel const_1_0]
    divsd xmm14, xmm13
    
    /* um = inv*a1*(-1/6*s0 + 5/6*s1 + 2/6*s2) + inv*a2*(2/6*s1 + 5/6*s2 - 1/6*s3) + inv*a3*(11/6*s2 - 7/6*s3 + 2/6*s4) */
    movapd xmm13, xmm2
    mulsd xmm13, [rel const_n1_6]
    movapd xmm15, xmm3
    mulsd xmm15, [rel const_5_6]
    addsd xmm13, xmm15
    movapd xmm15, xmm4
    mulsd xmm15, [rel const_2_6]
    addsd xmm13, xmm15
    mulsd xmm13, xmm7
    mulsd xmm13, xmm14
    
    movapd xmm15, xmm3
    mulsd xmm15, [rel const_2_6]
    movapd xmm1, xmm4
    mulsd xmm1, [rel const_5_6]
    addsd xmm15, xmm1
    movapd xmm1, xmm5
    mulsd xmm1, [rel const_n1_6]
    addsd xmm15, xmm1
    mulsd xmm15, xmm8
    mulsd xmm15, xmm14
    addsd xmm13, xmm15
    
    movapd xmm15, xmm4
    mulsd xmm15, [rel const_11_6]
    movapd xmm1, xmm5
    mulsd xmm1, [rel const_n7_6]
    addsd xmm15, xmm1
    movapd xmm1, xmm6
    mulsd xmm1, [rel const_2_6]
    addsd xmm15, xmm1
    mulsd xmm15, xmm9
    mulsd xmm15, xmm14
    addsd xmm13, xmm15
    
    /* um = f*um + (1-f)*s2 */
    movq rax, xmm0
    movq xmm1, rax
    movapd xmm15, xmm1
    mulsd xmm15, xmm13
    movsd xmm1, [rel const_1_0]
    movq rax, xmm0
    movq xmm2, rax
    subsd xmm1, xmm2
    mulsd xmm1, xmm4
    addsd xmm15, xmm1
    
    movsd [rsp + 8], xmm15  /* Save um */
    
    /* Monotonicity check */
    movsd xmm1, [rsp]
    movsd xmm9, [rsp + 8]
    movapd xmm13, xmm1
    subsd xmm13, xmm4    /* up - s2 */
    movapd xmm15, xmm4
    subsd xmm15, xmm9    /* s2 - um */
    mulsd xmm13, xmm15
    xorpd xmm15, xmm15
    comisd xmm13, xmm15
    jbe .monotonic_fail
    jmp .monotonic_ok
    
.monotonic_fail:
    movapd xmm1, xmm4    /* up = s2 */
    movapd xmm9, xmm4    /* um = s2 */
    movsd [rsp], xmm1
    movsd [rsp + 8], xmm9
    
.monotonic_ok:
    
    /* Store results: qp[7*i + v] and qm[7*i + v] */
    mov rax, r10
    imul rax, 56        /* 7*i*8 */
    add rax, r11
    shl rax, 3          /* 7*i + v; then *8 */
    
    movsd xmm1, [rsp]
    movsd xmm9, [rsp + 8]
    movsd [r9 + rax], xmm1   /* qp[7*i + v] = up */
    movsd [rbx + rax], xmm9  /* qm[7*i + v] = um */
    
    inc r11
    jmp .loop_v

.end_loop_v:
    
    /* Apply density and pressure floors */
    mov rax, r10
    imul rax, 56        /* 7*i*8 */
    
    movsd xmm0, [rbp - 8]   /* smalldens */
    movsd xmm1, [rbp - 16]  /* smallpres */
    
    /* Check and fix qp density */
    movsd xmm2, [r9 + rax]
    comisd xmm0, xmm2
    jbe .qp_dens_ok
    movsd [r9 + rax], xmm0
.qp_dens_ok:
    
    /* Check and fix qp pressure */
    mov rcx, rax
    add rcx, 32         /* offset for PRES (index 4*8) */
    movsd xmm2, [r9 + rcx]
    comisd xmm1, xmm2
    jbe .qp_pres_ok
    movsd [r9 + rcx], xmm1
.qp_pres_ok:
    
    /* Check and fix qm density */
    movsd xmm2, [rbx + rax]
    comisd xmm0, xmm2
    jbe .qm_dens_ok
    movsd [rbx + rax], xmm0
.qm_dens_ok:
    
    /* Check and fix qm pressure */
    mov rcx, rax
    add rcx, 32         /* offset for PRES (index 4*8) */
    movsd xmm2, [rbx + rcx]
    comisd xmm1, xmm2
    jbe .qm_pres_ok
    movsd [rbx + rcx], xmm1
.qm_pres_ok:
    
    inc r10
    jmp .loop_i

.end_loop_i:
    
    add rsp, 64
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
