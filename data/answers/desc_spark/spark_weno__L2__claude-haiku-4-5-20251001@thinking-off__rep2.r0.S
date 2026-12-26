.globl spark_weno
.text

/*
 * spark_weno x86-64 assembly implementation
 * Calling convention: rdi=n, rsi=q, rdx=flat, xmm0=smalldens, xmm1=smallpres, rcx=qm, r8=qp
 */

spark_weno:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 128
    
    /* Arguments:
       rdi = n
       rsi = q (pointer)
       rdx = flat (pointer)
       xmm0 = smalldens
       xmm1 = smallpres
       rcx = qm (pointer)
       r8 = qp (pointer)
    */
    
    mov r12, rdi              /* r12 = n */
    mov r13, rsi              /* r13 = q */
    mov r14, rdx              /* r14 = flat */
    movsd [rbp-16], xmm0      /* save smalldens */
    movsd [rbp-24], xmm1      /* save smallpres */
    mov r15, rcx              /* r15 = qm */
    mov rbx, r8               /* rbx = qp */
    
    /* Precomputed constants */
    movsd xmm2, [rip+const_1_3]
    movsd xmm3, [rip+const_7_6]
    movsd xmm4, [rip+const_11_6]
    movsd xmm5, [rip+const_5_6]
    movsd xmm6, [rip+const_1_6]
    
    xor r9, r9                /* r9 = cell index i */
    
.loop_cells:
    cmp r9, r12
    jge .done
    
    /* For cell i, process 7 variables */
    xor r10, r10              /* r10 = variable index v */
    
.loop_vars:
    cmp r10, 7
    jge .next_cell
    
    /* Compute indices for q access: q[7*(i+2)+v] */
    mov rax, r9
    add rax, 2
    imul rax, 7
    add rax, r10
    
    /* Load cell values q_{i-2}, q_{i-1}, q_i, q_{i+1}, q_{i+2} */
    movsd xmm7, [r13+8*rax-56]   /* q_{i-2} */
    movsd xmm8, [r13+8*rax-49]   /* q_{i-1} */
    movsd xmm9, [r13+8*rax-42]   /* q_i */
    movsd xmm10, [r13+8*rax-35]  /* q_{i+1} */
    movsd xmm11, [r13+8*rax-28]  /* q_{i+2} */
    
    /* Compute P candidates for right face */
    /* P1 = (1/3) q_{i-2} - (7/6) q_{i-1} + (11/6) q_i */
    movsd xmm12, xmm7
    mulsd xmm12, xmm2         /* (1/3) q_{i-2} */
    movsd xmm13, xmm8
    mulsd xmm13, xmm3         /* (7/6) q_{i-1} */
    subsd xmm12, xmm13
    movsd xmm13, xmm9
    mulsd xmm13, xmm4         /* (11/6) q_i */
    addsd xmm12, xmm13        /* P1 */
    
    /* P2 = -(1/6) q_{i-1} + (5/6) q_i + (1/3) q_{i+1} */
    movsd xmm13, xmm8
    mulsd xmm13, xmm6         /* (1/6) q_{i-1} */
    movsd xmm14, xmm9
    mulsd xmm14, xmm5         /* (5/6) q_i */
    movsd xmm15, xmm10
    mulsd xmm15, xmm2         /* (1/3) q_{i+1} */
    addsd xmm14, xmm15
    subsd xmm14, xmm13        /* P2 */
    
    /* P3 = (1/3) q_i + (5/6) q_{i+1} - (1/6) q_{i+2} */
    movsd xmm13, xmm9
    mulsd xmm13, xmm2         /* (1/3) q_i */
    movsd xmm15, xmm10
    mulsd xmm15, xmm5         /* (5/6) q_{i+1} */
    addsd xmm13, xmm15
    movsd xmm15, xmm11
    mulsd xmm15, xmm6         /* (1/6) q_{i+2} */
    subsd xmm13, xmm15        /* P3 */
    
    /* Save P candidates */
    movsd [rbp-32], xmm12     /* P1 */
    movsd [rbp-40], xmm14     /* P2 */
    movsd [rbp-48], xmm13     /* P3 */
    
    /* Compute M candidates for left face */
    /* M1 = -(1/6) q_{i-2} + (5/6) q_{i-1} + (1/3) q_i */
    movsd xmm12, xmm7
    mulsd xmm12, xmm6         /* (1/6) q_{i-2} */
    movsd xmm13, xmm8
    mulsd xmm13, xmm5         /* (5/6) q_{i-1} */
    movsd xmm14, xmm9
    mulsd xmm14, xmm2         /* (1/3) q_i */
    addsd xmm13, xmm14
    subsd xmm13, xmm12        /* M1 */
    
    /* M2 = (1/3) q_{i-1} + (5/6) q_i - (1/6) q_{i+1} */
    movsd xmm12, xmm8
    mulsd xmm12, xmm2         /* (1/3) q_{i-1} */
    movsd xmm14, xmm9
    mulsd xmm14, xmm5         /* (5/6) q_i */
    addsd xmm12, xmm14
    movsd xmm14, xmm10
    mulsd xmm14, xmm6         /* (1/6) q_{i+1} */
    subsd xmm12, xmm14        /* M2 */
    
    /* M3 = (11/6) q_i - (7/6) q_{i+1} + (1/3) q_{i+2} */
    movsd xmm14, xmm9
    mulsd xmm14, xmm4         /* (11/6) q_i */
    movsd xmm15, xmm10
    mulsd xmm15, xmm3         /* (7/6) q_{i+1} */
    subsd xmm14, xmm15
    movsd xmm15, xmm11
    mulsd xmm15, xmm2         /* (1/3) q_{i+2} */
    addsd xmm14, xmm15        /* M3 */
    
    /* Save M candidates */
    movsd [rbp-56], xmm13     /* M1 */
    movsd [rbp-64], xmm12     /* M2 */
    movsd [rbp-72], xmm14     /* M3 */
    
    /* Compute smoothness indicators */
    /* beta1 = 13/12 (q_{i-2} - 2 q_{i-1} + q_i)^2 + 1/4 (q_{i-2} - 4 q_{i-1} + 3 q_i)^2 */
    movsd xmm12, xmm7
    mulsd xmm12, [rip+const_2] /* 2 q_{i-2} */
    subsd xmm12, xmm8
    mulsd xmm12, [rip+const_2] /* 2(q_{i-2} - q_{i-1}) */
    addsd xmm12, xmm9         /* q_{i-2} - 2 q_{i-1} + q_i */
    movsd xmm13, xmm12
    mulsd xmm13, xmm13        /* squared */
    mulsd xmm13, [rip+const_13_12]
    
    movsd xmm12, xmm7
    movsd xmm14, xmm8
    mulsd xmm14, [rip+const_4]
    subsd xmm12, xmm14
    movsd xmm14, xmm9
    mulsd xmm14, [rip+const_3]
    addsd xmm12, xmm14        /* q_{i-2} - 4 q_{i-1} + 3 q_i */
    movsd xmm14, xmm12
    mulsd xmm14, xmm14        /* squared */
    mulsd xmm14, [rip+const_1_4]
    addsd xmm13, xmm14        /* beta1 */
    movsd [rbp-80], xmm13
    
    /* beta2 = 13/12 (q_{i-1} - 2 q_i + q_{i+1})^2 + 1/4 (q_{i-1} - q_{i+1})^2 */
    movsd xmm12, xmm8
    movsd xmm13, xmm9
    mulsd xmm13, [rip+const_2]
    subsd xmm12, xmm13
    addsd xmm12, xmm10        /* q_{i-1} - 2 q_i + q_{i+1} */
    movsd xmm13, xmm12
    mulsd xmm13, xmm13        /* squared */
    mulsd xmm13, [rip+const_13_12]
    
    movsd xmm12, xmm8
    subsd xmm12, xmm10        /* q_{i-1} - q_{i+1} */
    movsd xmm14, xmm12
    mulsd xmm14, xmm14        /* squared */
    mulsd xmm14, [rip+const_1_4]
    addsd xmm13, xmm14        /* beta2 */
    movsd [rbp-88], xmm13
    
    /* beta3 = 13/12 (q_i - 2 q_{i+1} + q_{i+2})^2 + 1/4 (3 q_i - 4 q_{i+1} + q_{i+2})^2 */
    movsd xmm12, xmm9
    movsd xmm13, xmm10
    mulsd xmm13, [rip+const_2]
    subsd xmm12, xmm13
    addsd xmm12, xmm11        /* q_i - 2 q_{i+1} + q_{i+2} */
    movsd xmm13, xmm12
    mulsd xmm13, xmm13        /* squared */
    mulsd xmm13, [rip+const_13_12]
    
    movsd xmm12, xmm9
    mulsd xmm12, [rip+const_3]
    movsd xmm14, xmm10
    mulsd xmm14, [rip+const_4]
    subsd xmm12, xmm14
    addsd xmm12, xmm11        /* 3 q_i - 4 q_{i+1} + q_{i+2} */
    movsd xmm14, xmm12
    mulsd xmm14, xmm14        /* squared */
    mulsd xmm14, [rip+const_1_4]
    addsd xmm13, xmm14        /* beta3 */
    movsd [rbp-96], xmm13
    
    /* Compute tau5 = |beta1 - beta3| */
    movsd xmm12, [rbp-80]     /* beta1 */
    movsd xmm13, [rbp-96]     /* beta3 */
    subsd xmm12, xmm13
    movsd xmm13, xmm12
    xorpd xmm14, xmm14
    comisd xmm12, xmm14
    jge .tau5_pos
    xorpd xmm12, [rip+const_neg_mask]
.tau5_pos:
    movsd [rbp-104], xmm12    /* tau5 */
    
    /* Compute weights for right face (P): gamma+ = (0.1, 0.6, 0.3) */
    movsd xmm12, [rbp-80]     /* beta1 */
    movsd xmm13, [rbp-104]    /* tau5 */
    addsd xmm12, [rip+const_eps]
    movsd xmm14, xmm13
    divsd xmm14, xmm12        /* tau5 / (beta1 + eps) */
    addsd xmm14, [rip+const_1]
    mulsd xmm14, [rip+const_0_1] /* gamma+ * (1 + tau5/(beta1+eps)) */
    movsd [rbp-112], xmm14    /* alpha+_1 */
    
    movsd xmm12, [rbp-88]     /* beta2 */
    addsd xmm12, [rip+const_eps]
    movsd xmm14, xmm13
    divsd xmm14, xmm12        /* tau5 / (beta2 + eps) */
    addsd xmm14, [rip+const_1]
    mulsd xmm14, [rip+const_0_6] /* gamma+ * (1 + tau5/(beta2+eps)) */
    movsd [rbp-120], xmm14    /* alpha+_2 */
    
    /* Normalize weights for right face */
    movsd xmm12, [rbp-112]
    movsd xmm13, [rbp-120]
    addsd xmm12, xmm13
    
    movsd xmm14, [rbp-96]     /* beta3 */
    addsd xmm14, [rip+const_eps]
    movsd xmm15, [rbp-104]    /* tau5 */
    divsd xmm15, xmm14
    addsd xmm15, [rip+const_1]
    mulsd xmm15, [rip+const_0_3] /* gamma+ * (1 + tau5/(beta3+eps)) */
    addsd xmm12, xmm15
    movsd xmm14, xmm12        /* sum of alphas+ */
    
    /* Compute u+ */
    movsd xmm12, [rbp-32]     /* P1 */
    mulsd xmm12, [rbp-112]    /* P1 * alpha+_1 */
    movsd xmm13, [rbp-40]     /* P2 */
    mulsd xmm13, [rbp-120]    /* P2 * alpha+_2 */
    addsd xmm12, xmm13
    movsd xmm13, [rbp-48]     /* P3 */
    mulsd xmm13, xmm15        /* P3 * alpha+_3 */
    addsd xmm12, xmm13
    divsd xmm12, xmm14        /* weighted sum / total alpha */
    
    movsd xmm13, [r14+8*r9]   /* flat[i] */
    movsd xmm14, [rip+const_1]
    subsd xmm14, xmm13        /* 1 - f */
    movsd xmm15, xmm9
    mulsd xmm15, xmm14        /* (1-f) q_i */
    mulsd xmm12, xmm13        /* f * weighted_sum */
    addsd xmm12, xmm15        /* u+ = f*sum + (1-f)*q_i */
    movsd [rbp-128], xmm12    /* save u+ */
    
    /* Compute weights for left face (M): gamma- = (0.3, 0.6, 0.1) */
    movsd xmm12, [rbp-80]     /* beta1 */
    movsd xmm13, [rbp-104]    /* tau5 */
    addsd xmm12, [rip+const_eps]
    movsd xmm14, xmm13
    divsd xmm14, xmm12        /* tau5 / (beta1 + eps) */
    addsd xmm14, [rip+const_1]
    mulsd xmm14, [rip+const_0_3] /* gamma- * (1 + tau5/(beta1+eps)) */
    movsd [rbp-112], xmm14    /* alpha-_1 */
    
    movsd xmm12, [rbp-88]     /* beta2 */
    addsd xmm12, [rip+const_eps]
    movsd xmm14, xmm13
    divsd xmm14, xmm12        /* tau5 / (beta2 + eps) */
    addsd xmm14, [rip+const_1]
    mulsd xmm14, [rip+const_0_6] /* gamma- * (1 + tau5/(beta2+eps)) */
    movsd [rbp-120], xmm14    /* alpha-_2 */
    
    /* Normalize weights for left face */
    movsd xmm12, [rbp-112]
    movsd xmm13, [rbp-120]
    addsd xmm12, xmm13
    
    movsd xmm14, [rbp-96]     /* beta3 */
    addsd xmm14, [rip+const_eps]
    movsd xmm15, [rbp-104]    /* tau5 */
    divsd xmm15, xmm14
    addsd xmm15, [rip+const_1]
    mulsd xmm15, [rip+const_0_1] /* gamma- * (1 + tau5/(beta3+eps)) */
    addsd xmm12, xmm15
    movsd xmm14, xmm12        /* sum of alphas- */
    
    /* Compute u- */
    movsd xmm12, [rbp-56]     /* M1 */
    mulsd xmm12, [rbp-112]    /* M1 * alpha-_1 */
    movsd xmm13, [rbp-64]     /* M2 */
    mulsd xmm13, [rbp-120]    /* M2 * alpha-_2 */
    addsd xmm12, xmm13
    movsd xmm13, [rbp-72]     /* M3 */
    mulsd xmm13, xmm15        /* M3 * alpha-_3 */
    addsd xmm12, xmm13
    divsd xmm12, xmm14        /* weighted sum / total alpha */
    
    movsd xmm13, [r14+8*r9]   /* flat[i] */
    movsd xmm14, [rip+const_1]
    subsd xmm14, xmm13        /* 1 - f */
    movsd xmm15, xmm9
    mulsd xmm15, xmm14        /* (1-f) q_i */
    mulsd xmm12, xmm13        /* f * weighted_sum */
    addsd xmm12, xmm15        /* u- = f*sum + (1-f)*q_i */
    
    /* Check monotonicity: if (u+ - q_i)(q_i - u-) <= 0, set u+ = u- = q_i */
    movsd xmm13, [rbp-128]    /* u+ */
    movsd xmm14, xmm13
    subsd xmm14, xmm9         /* u+ - q_i */
    movsd xmm15, xmm9
    subsd xmm15, xmm12        /* q_i - u- */
    mulsd xmm14, xmm15        /* (u+ - q_i)(q_i - u-) */
    
    xorpd xmm15, xmm15
    comisd xmm14, xmm15
    jg .no_limit
    movsd xmm12, xmm9         /* u- = q_i */
    movsd [rbp-128], xmm9     /* u+ = q_i */
    
.no_limit:
    /* Get output indices */
    mov rax, r9
    imul rax, 7
    add rax, r10
    
    /* Store u+ in qp and u- in qm */
    movsd xmm13, [rbp-128]    /* u+ */
    movsd [rbx+8*rax], xmm13
    movsd [r15+8*rax], xmm12  /* u- */
    
    inc r10
    jmp .loop_vars
    
.next_cell:
    inc r9
    jmp .loop_cells
    
.done:
    /* Final pass: apply density and pressure floors */
    xor r9, r9
.loop_floor:
    cmp r9, r12
    jge .exit
    
    mov rax, r9
    imul rax, 7
    
    /* Process qm (u-) */
    movsd xmm2, [r15+8*rax]
    movsd xmm3, [rbp-16]      /* smalldens */
    maxsd xmm2, xmm3
    movsd [r15+8*rax], xmm2
    
    movsd xmm2, [r15+8*rax+32]
    movsd xmm3, [rbp-24]      /* smallpres */
    maxsd xmm2, xmm3
    movsd [r15+8*rax+32], xmm2
    
    /* Process qp (u+) */
    movsd xmm2, [rbx+8*rax]
    movsd xmm3, [rbp-16]      /* smalldens */
    maxsd xmm2, xmm3
    movsd [rbx+8*rax], xmm2
    
    movsd xmm2, [rbx+8*rax+32]
    movsd xmm3, [rbp-24]      /* smallpres */
    maxsd xmm2, xmm3
    movsd [rbx+8*rax+32], xmm2
    
    inc r9
    jmp .loop_floor
    
.exit:
    add rsp, 128
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.section .data
.align 8
const_1: .double 1.0
const_2: .double 2.0
const_3: .double 3.0
const_4: .double 4.0
const_0_1: .double 0.1
const_0_3: .double 0.3
const_0_6: .double 0.6
const_1_3: .double 0.333333333333333
const_1_4: .double 0.25
const_1_6: .double 0.166666666666667
const_5_6: .double 0.833333333333333
const_7_6: .double 1.166666666666667
const_11_6: .double 1.833333333333333
const_13_12: .double 1.083333333333333
const_eps: .double 1e-36
const_neg_mask: .quad 0x8000000000000000
