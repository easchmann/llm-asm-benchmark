.globl spark_weno

.data
const_1: .double 1.0
const_2: .double 2.0
const_3: .double 3.0
const_4: .double 4.0
const_5: .double 5.0
const_7: .double 7.0
const_11: .double 11.0
const_neg1: .double -1.0
const_13_12: .double 1.08333333333333
const_1_4: .double 0.25
const_1_6: .double 0.16666666666667
const_0_1: .double 0.1
const_0_3: .double 0.3
const_0_6: .double 0.6
const_1_eps: .double 1e-36

.text
spark_weno:
    push rbp
    mov rbp, rsp
    sub rsp, 256
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    mov r12, rdi            # n
    mov r13, rsi            # q
    mov r14, rdx            # flat
    movsd [rbp-8], xmm0     # smalldens
    movsd [rbp-16], xmm1    # smallpres
    mov r15, r8             # qm
    mov rbx, r9             # qp
    
    xor r10, r10
.cell_loop:
    cmp r10, r12
    jge .done
    
    xor r11, r11
.var_loop:
    cmp r11, 7
    jge .cell_done
    
    # Load 5 stencil values
    mov rax, r10
    imul rax, 7
    add rax, r11
    movsd xmm2, [r13 + rax*8]
    
    mov rax, r10
    add rax, 1
    imul rax, 7
    add rax, r11
    movsd xmm3, [r13 + rax*8]
    
    mov rax, r10
    add rax, 2
    imul rax, 7
    add rax, r11
    movsd xmm4, [r13 + rax*8]   # s2
    
    mov rax, r10
    add rax, 3
    imul rax, 7
    add rax, r11
    movsd xmm5, [r13 + rax*8]
    
    mov rax, r10
    add rax, 4
    imul rax, 7
    add rax, r11
    movsd xmm6, [r13 + rax*8]
    
    # Compute b1
    movsd xmm7, xmm2
    movsd xmm8, xmm3
    mulsd xmm8, [rel const_2]
    subsd xmm7, xmm8
    addsd xmm7, xmm4
    movsd xmm8, xmm7
    mulsd xmm8, xmm8
    mulsd xmm8, [rel const_13_12]
    
    movsd xmm7, xmm2
    movsd xmm9, xmm3
    mulsd xmm9, [rel const_4]
    subsd xmm7, xmm9
    movsd xmm9, xmm4
    mulsd xmm9, [rel const_3]
    addsd xmm7, xmm9
    movsd xmm9, xmm7
    mulsd xmm9, xmm9
    mulsd xmm9, [rel const_1_4]
    addsd xmm8, xmm9
    movsd [rbp-24], xmm8        # b1
    
    # Compute b2
    movsd xmm7, xmm3
    movsd xmm8, xmm4
    mulsd xmm8, [rel const_2]
    subsd xmm7, xmm8
    addsd xmm7, xmm5
    movsd xmm8, xmm7
    mulsd xmm8, xmm8
    mulsd xmm8, [rel const_13_12]
    
    movsd xmm7, xmm3
    subsd xmm7, xmm5
    movsd xmm9, xmm7
    mulsd xmm9, xmm9
    mulsd xmm9, [rel const_1_4]
    addsd xmm8, xmm9
    movsd [rbp-32], xmm8        # b2
    
    # Compute b3
    movsd xmm7, xmm4
    movsd xmm8, xmm5
    mulsd xmm8, [rel const_2]
    subsd xmm7, xmm8
    addsd xmm7, xmm6
    movsd xmm8, xmm7
    mulsd xmm8, xmm8
    mulsd xmm8, [rel const_13_12]
    
    movsd xmm7, xmm4
    mulsd xmm7, [rel const_3]
    movsd xmm9, xmm5
    mulsd xmm9, [rel const_4]
    subsd xmm7, xmm9
    addsd xmm7, xmm6
    movsd xmm9, xmm7
    mulsd xmm9, xmm9
    mulsd xmm9, [rel const_1_4]
    addsd xmm8, xmm9
    movsd [rbp-40], xmm8        # b3
    
    # Compute tau
    movsd xmm7, [rbp-24]
    subsd xmm7, [rbp-40]
    movsd xmm8, xmm7
    mulsd xmm8, [rel const_neg1]
    xorpd xmm9, xmm9
    comisd xmm7, xmm9
    cmovb xmm7, xmm8
    movsd [rbp-48], xmm7        # tau
    
    # Compute c1, c2, c3
    movsd xmm7, [rbp-24]
    addsd xmm7, [rel const_1_eps]
    movsd xmm8, [rbp-48]
    divsd xmm8, xmm7
    addsd xmm8, [rel const_1]
    movsd [rbp-56], xmm8        # c1
    
    movsd xmm7, [rbp-32]
    addsd xmm7, [rel const_1_eps]
    movsd xmm8, [rbp-48]
    divsd xmm8, xmm7
    addsd xmm8, [rel const_1]
    movsd [rbp-64], xmm8        # c2
    
    movsd xmm7, [rbp-40]
    addsd xmm7, [rel const_1_eps]
    movsd xmm8, [rbp-48]
    divsd xmm8, xmm7
    addsd xmm8, [rel const_1]
    movsd [rbp-72], xmm8        # c3
    
    # Right face candidates
    movsd xmm7, xmm2
    mulsd xmm7, [rel const_2]
    movsd xmm8, xmm3
    mulsd xmm8, [rel const_7]
    subsd xmm7, xmm8
    movsd xmm8, xmm4
    mulsd xmm8, [rel const_11]
    addsd xmm7, xmm8
    mulsd xmm7, [rel const_1_6]
    movsd [rbp-80], xmm7        # r1
    
    movsd xmm7, xmm3
    mulsd xmm7, [rel const_neg1]
    movsd xmm8, xmm4
    mulsd xmm8, [rel const_5]
    addsd xmm7, xmm8
    movsd xmm8, xmm5
    mulsd xmm8, [rel const_2]
    addsd xmm7, xmm8
    mulsd xmm7, [rel const_1_6]
    movsd [rbp-88], xmm7        # r2
    
    movsd xmm7, xmm4
    mulsd xmm7, [rel const_2]
    movsd xmm8, xmm5
    mulsd xmm8, [rel const_5]
    addsd xmm7, xmm8
    movsd xmm8, xmm6
    mulsd xmm8, [rel const_neg1]
    addsd xmm7, xmm8
    mulsd xmm7, [rel const_1_6]
    movsd [rbp-96], xmm7        # r3
    
    # Right face weighted sum
    movsd xmm7, [rel const_0_1]
    mulsd xmm7, [rbp-56]
    movsd xmm8, [rel const_0_6]
    mulsd xmm8, [rbp-64]
    addsd xmm7, xmm8
    movsd xmm8, [rel const_0_3]
    mulsd xmm8, [rbp-72]
    addsd xmm7, xmm8
    movsd [rbp-104], xmm7       # weight sum
    
    movsd xmm7, [rbp-80]
    mulsd xmm7, [rel const_0_1]
    mulsd xmm7, [rbp-56]
    movsd xmm8, [rbp-88]
    movsd xmm9, [rel const_0_6]
    mulsd xmm9, [rbp-64]
    mulsd xmm8, xmm9
    addsd xmm7, xmm8
    movsd xmm8, [rbp-96]
    movsd xmm9, [rel const_0_3]
    mulsd xmm9, [rbp-72]
    mulsd xmm8, xmm9
    addsd xmm7, xmm8
    divsd xmm7, [rbp-104]
    movsd [rbp-112], xmm7       # qp
    
    # Left face candidates
    movsd xmm7, xmm2
    mulsd xmm7, [rel const_neg1]
    movsd xmm8, xmm3
    mulsd xmm8, [rel const_5]
    addsd xmm7, xmm8
    movsd xmm8, xmm4
    mulsd xmm8, [rel const_2]
    addsd xmm7, xmm8
    mulsd xmm7, [rel const_1_6]
    movsd [rbp-120], xmm7       # l1
    
    movsd xmm7, xmm3
    mulsd xmm7, [rel const_2]
    movsd xmm8, xmm4
    mulsd xmm8, [rel const_5]
    addsd xmm7, xmm8
    movsd xmm8, xmm5
    mulsd xmm8, [rel const_neg1]
    addsd xmm7, xmm8
    mulsd xmm7, [rel const_1_6]
    movsd [rbp-128], xmm7       # l2
    
    movsd xmm7, xmm4
    mulsd xmm7, [rel const_11]
    movsd xmm8, xmm5
    mulsd xmm8, [rel const_7]
    subsd xmm7, xmm8
    movsd xmm8, xmm6
    mulsd xmm8, [rel const_2]
    addsd xmm7, xmm8
    mulsd xmm7, [rel const_1_6]
    movsd [rbp-136], xmm7       # l3
    
    # Left face weighted sum
    movsd xmm7, [rel const_0_3]
    mulsd xmm7, [rbp-56]
    movsd xmm8, [rel const_0_6]
    mulsd xmm8, [rbp-64]
    addsd xmm7, xmm8
    movsd xmm8, [rel const_0_1]
    mulsd xmm8, [rbp-72]
    addsd xmm7, xmm8
    movsd [rbp-144], xmm7       # weight sum
    
    movsd xmm7, [rbp-120]
    movsd xmm9, [rel const_0_3]
    mulsd xmm9, [rbp-56]
    mulsd xmm7, xmm9
    movsd xmm8, [rbp-128]
    movsd xmm9, [rel const_0_6]
    mulsd xmm9, [rbp-64]
    mulsd xmm8, xmm9
    addsd xmm7, xmm8
    movsd xmm8, [rbp-136]
    movsd xmm9, [rel const_0_1]
    mulsd xmm9, [rbp-72]
    mulsd xmm8, xmm9
    addsd xmm7, xmm8
    divsd xmm7, [rbp-144]
    movsd [rbp-152], xmm7       # qm
    
    # Mix with flatness
    mov rax, r10
    movsd xmm7, [r14 + rax*8]
    
    movsd xmm8, xmm7
    mulsd xmm8, [rbp-112]
    movsd xmm9, [rel const_1]
    subsd xmm9, xmm7
    mulsd xmm9, xmm4
    addsd xmm8, xmm9
    movsd [rbp-160], xmm8
    
    movsd xmm8, xmm7
    mulsd xmm8, [rbp-152]
    movsd xmm9, [rel const_1]
    subsd xmm9, xmm7
    mulsd xmm9, xmm4
    addsd xmm8, xmm9
    movsd [rbp-168], xmm8
    
    # Store
    mov rax, r10
    imul rax, 7
    add rax, r11
    
    movsd xmm7, [rbp-160]
    movsd [r15 + rax*8], xmm7
    
    movsd xmm7, [rbp-168]
    movsd [rbx + rax*8], xmm7
    
    inc r11
    jmp .var_loop
    
.cell_done:
    # Monotonicity check
    mov rax, r10
    imul rax, 7
    movsd xmm0, [r15 + rax*8]
    mov rcx, r10
    add rcx, 2
    imul rcx, 7
    movsd xmm1, [r13 + rcx*8]
    movsd xmm2, [rbx + rax*8]
    
    movsd xmm3, xmm2
    subsd xmm3, xmm1
    movsd xmm4, xmm1
    subsd xmm4, xmm0
    mulsd xmm3, xmm4
    xorpd xmm4, xmm4
    comisd xmm3, xmm4
    ja .after_mono
    
    # Copy s2 to all variables at both faces
    xor r11, r11
.mono_loop:
    cmp r11, 7
    jge .after_mono
    
    mov rcx, r10
    add rcx, 2
    imul rcx, 7
    add rcx, r11
    movsd xmm0, [r13 + rcx*8]
    
    mov rcx, r10
    imul rcx, 7
    add rcx, r11
    
    movsd [r15 + rcx*8], xmm0
    movsd [rbx + rcx*8], xmm0
    
    inc r11
    jmp .mono_loop
    
.after_mono:
    # Floor density
    mov rax, r10
    imul rax, 7
    
    movsd xmm0, [r15 + rax*8]
    movsd xmm1, [rbp-8]
    comisd xmm0, xmm1
    jae .qm_d_ok
    movsd [r15 + rax*8], xmm1
.qm_d_ok:
    
    movsd xmm0, [rbx + rax*8]
    movsd xmm1, [rbp-8]
    comisd xmm0, xmm1
    jae .qp_d_ok
    movsd [rbx + rax*8], xmm1
.qp_d_ok:
    
    # Floor pressure (variable 4)
    mov rax, r10
    imul rax, 7
    add rax, 4
    
    movsd xmm0, [r15 + rax*8]
    movsd xmm1, [rbp-16]
    comisd xmm0, xmm1
    jae .qm_p_ok
    movsd [r15 + rax*8], xmm1
.qm_p_ok:
    
    movsd xmm0, [rbx + rax*8]
    movsd xmm1, [rbp-16]
    comisd xmm0, xmm1
    jae .qp_p_ok
    movsd [rbx + rax*8], xmm1
.qp_p_ok:
    
    inc r10
    jmp .cell_loop
    
.done:
    add rsp, 256
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
