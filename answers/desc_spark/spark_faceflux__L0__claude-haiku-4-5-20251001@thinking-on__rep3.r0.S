.section .text
.globl spark_faceflux

spark_faceflux:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # Stack layout:
    # rsp+0: prevp[7] (56 bytes)
    # rsp+56: qm[7] (56 bytes)
    # rsp+112: qp[7] (56 bytes)
    # rsp+168: tiny, smalldens, smallpres, cvisc (32 bytes)
    # rsp+200: temporary computation space
    sub rsp, 400
    
    # Save arguments
    movsd [rsp + 168], xmm0  # tiny
    movsd [rsp + 176], xmm1  # smalldens
    movsd [rsp + 184], xmm2  # smallpres
    movsd [rsp + 192], xmm3  # cvisc
    
    mov r12, rdi             # n
    mov r13, rsi             # q
    mov r14, rdx             # shock
    mov r15, rcx             # hybrid
    mov rbx, r8              # flux
    
    # Main loop: c from -1 to n
    mov r9d, -1              # c = -1
    
.loop_c:
    cmp r9d, r12d
    jg .end_loop_c
    
    # Compute flattening(q, c)
    movsd xmm4, [rel .one]
    mov r10d, r9d
    sub r10d, 1
    
.loop_ii:
    mov r11d, r9d
    add r11d, 2
    cmp r10d, r11d
    jg .done_flatten
    
    # Compute indices for Q lookups
    # Q(i,v) = q[7*(i+4)+v], so address = q + 8*(7*(i+4)+v)
    
    # dp = Q(ii+1, PRES) - Q(ii-1, PRES)
    mov rax, r10
    add rax, 1
    add rax, 4
    imul rax, 7
    add rax, 4
    movsd xmm0, [r13 + rax*8]
    
    mov rax, r10
    sub rax, 1
    add rax, 4
    imul rax, 7
    add rax, 4
    movsd xmm1, [r13 + rax*8]
    subsd xmm0, xmm1
    
    # dp2 = Q(ii+2, PRES) - Q(ii-2, PRES)
    mov rax, r10
    add rax, 2
    add rax, 4
    imul rax, 7
    add rax, 4
    movsd xmm2, [r13 + rax*8]
    
    mov rax, r10
    sub rax, 2
    add rax, 4
    imul rax, 7
    add rax, 4
    movsd xmm3, [r13 + rax*8]
    subsd xmm2, xmm3
    
    # ad = |dp|, ad2 = |dp2|
    movsd xmm5, xmm0
    movsd xmm6, xmm2
    movsd xmm7, [rel .zero]
    
    cmpsd xmm5, xmm7, 2
    movsd xmm7, xmm0
    negsd xmm7
    blendvpd xmm0, xmm7
    
    cmpsd xmm6, [rel .zero], 2
    movsd xmm7, xmm2
    negsd xmm7
    blendvpd xmm2, xmm7
    movsd xmm1, xmm0
    movsd xmm0, xmm2
    
    # beta = ad / (ad2 > 1e-99 ? ad2 : 1e-99)
    movsd xmm2, [rel .tiny_threshold]
    maxsd xmm0, xmm2
    divsd xmm1, xmm0
    
    # z = ad / (Q(ii, GAMC) * Q(ii, PRES))
    mov rax, r10
    add rax, 4
    imul rax, 7
    movsd xmm2, [r13 + rax*8 + 40]
    movsd xmm3, [r13 + rax*8 + 32]
    mulsd xmm2, xmm3
    movsd xmm0, xmm1
    divsd xmm0, xmm2
    
    # f = (0.85 - beta) / 0.1
    movsd xmm2, [rel .float_085]
    subsd xmm2, xmm1
    movsd xmm3, [rel .float_01]
    divsd xmm2, xmm3
    
    # f = min(max(f, 0), 1)
    movsd xmm3, [rel .zero]
    maxsd xmm2, xmm3
    movsd xmm3, [rel .one]
    minsd xmm2, xmm3
    
    # Check velocity condition
    mov rax, r10
    add rax, 1
    add rax, 4
    imul rax, 7
    add rax, 1
    movsd xmm3, [r13 + rax*8]
    
    mov rax, r10
    sub rax, 1
    add rax, 4
    imul rax, 7
    add rax, 1
    movsd xmm5, [r13 + rax*8]
    
    ucomisd xmm3, xmm5
    jae .vel_not_decreasing
    
    # Velocity is decreasing
    movsd xmm3, [rel .float_075]
    subsd xmm3, xmm0
    movsd xmm5, [rel .float_05]
    divsd xmm3, xmm5
    movsd xmm5, [rel .one]
    minsd xmm3, xmm5
    movsd xmm5, [rel .zero]
    maxsd xmm3, xmm5
    maxsd xmm2, xmm3
    jmp .flatten_cont
    
.vel_not_decreasing:
    movsd xmm2, [rel .one]
    
.flatten_cont:
    minsd xmm4, xmm2
    inc r10d
    jmp .loop_ii
    
.done_flatten:
    # xmm4 = flattening factor
    
    # Reconstruct for all 7 variables
    xor rcx, rcx
.loop_v:
    cmp rcx, 7
    jge .done_reconstruct
    
    # Get stencil values s0-s4
    mov rax, r9
    sub rax, 2
    add rax, 4
    imul rax, 7
    add rax, rcx
    movsd xmm0, [r13 + rax*8]
    
    mov rax, r9
    sub rax, 1
    add rax, 4
    imul rax, 7
    add rax, rcx
    movsd xmm1, [r13 + rax*8]
    
    mov rax, r9
    add rax, 4
    imul rax, 7
    add rax, rcx
    movsd xmm2, [r13 + rax*8]
    
    mov rax, r9
    add rax, 1
    add rax, 4
    imul rax, 7
    add rax, rcx
    movsd xmm3, [r13 + rax*8]
    
    mov rax, r9
    add rax, 2
    add rax, 4
    imul rax, 7
    add rax, rcx
    movsd xmm5, [r13 + rax*8]
    
    # Compute smoothness indicators
    # b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2
    movsd xmm6, xmm0
    movsd xmm7, xmm1
    addsd xmm7, xmm7
    subsd xmm6, xmm7
    addsd xmm6, xmm2
    
    movsd xmm7, xmm0
    movsd xmm8, xmm1
    mulsd xmm8, [rel .four]
    subsd xmm7, xmm8
    addsd xmm7, xmm2
    addsd xmm7, xmm2
    addsd xmm7, xmm2
    
    movsd xmm8, xmm6
    mulsd xmm8, xmm8
    movsd xmm9, xmm7
    mulsd xmm9, xmm9
    mulsd xmm8, [rel .coeff_b1a]
    mulsd xmm9, [rel .coeff_b1b]
    addsd xmm8, xmm9
    
    # Store b1
    movsd [rsp + 200], xmm8
    
    # b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2
    movsd xmm6, xmm1
    movsd xmm7, xmm2
    addsd xmm7, xmm7
    subsd xmm6, xmm7
    addsd xmm6, xmm3
    
    movsd xmm7, xmm1
    subsd xmm7, xmm3
    
    movsd xmm8, xmm6
    mulsd xmm8, xmm8
    movsd xmm9, xmm7
    mulsd xmm9, xmm9
    mulsd xmm8, [rel .coeff_b1a]
    mulsd xmm9, [rel .coeff_b1b]
    addsd xmm8, xmm9
    
    # Store b2
    movsd [rsp + 208], xmm8
    
    # b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2
    movsd xmm6, xmm2
    movsd xmm7, xmm3
    addsd xmm7, xmm7
    subsd xmm6, xmm7
    addsd xmm6, xmm5
    
    movsd xmm7, xmm2
    mulsd xmm7, [rel .three]
    movsd xmm8, xmm3
    mulsd xmm8, [rel .four]
    subsd xmm7, xmm8
    addsd xmm7, xmm5
    
    movsd xmm8, xmm6
    mulsd xmm8, xmm8
    movsd xmm9, xmm7
    mulsd xmm9, xmm9
    mulsd xmm8, [rel .coeff_b1a]
    mulsd xmm9, [rel .coeff_b1b]
    addsd xmm8, xmm9
    
    # Store b3
    movsd [rsp + 216], xmm8
    
    # Compute tau and weights
    movsd xmm6, [rsp + 200]
    movsd xmm7, [rsp + 216]
    subsd xmm6, xmm7
    movsd xmm7, xmm6
    cmpsd xmm7, [rel .zero], 1
    negsd xmm6
    blendvpd xmm6, xmm6
    
    # Compute normalized smoothness indicators
    movsd xmm7, [rsp + 200]
    movsd xmm8, [rel .epsilon]
    addsd xmm7, xmm8
    movsd xmm8, xmm6
    divsd xmm8, xmm7
    addsd xmm8, [rel .one]
    movsd xmm7, xmm8
    mulsd xmm7, [rel .coeff_a1]
    movsd [rsp + 224], xmm7
    
    movsd xmm7, [rsp + 208]
    movsd xmm8, [rel .epsilon]
    addsd xmm7, xmm8
    movsd xmm8, xmm6
    divsd xmm8, xmm7
    addsd xmm8, [rel .one]
    movsd xmm7, xmm8
    mulsd xmm7, [rel .coeff_a2]
    movsd [rsp + 232], xmm7
    
    movsd xmm7, [rsp + 216]
    movsd xmm8, [rel .epsilon]
    addsd xmm7, xmm8
    movsd xmm8, xmm6
    divsd xmm8, xmm7
    addsd xmm8, [rel .one]
    movsd xmm7, xmm8
    mulsd xmm7, [rel .coeff_a3]
    movsd [rsp + 240], xmm7
    
    movsd xmm8, [rsp + 224]
    movsd xmm9, [rsp + 232]
    addsd xmm8, xmm9
    movsd xmm9, [rsp + 240]
    addsd xmm8, xmm9
    
    # Compute up and um
    movsd xmm7, [rel .one]
    divsd xmm7, xmm8
    
    # up = w1*p1 + w2*p2 + w3*p3; um = similar
    movsd xmm8, [rsp + 224]
    mulsd xmm8, xmm7
    movsd xmm6, xmm0
    mulsd xmm6, [rel .coeff_p1_0]
    addsd xmm6, xmm1
    mulsd xmm6, [rel .coeff_p1_1]
    addsd xmm6, xmm2
    mulsd xmm6, [rel .coeff_p1_2]
    mulsd xmm6, xmm8
    
    movsd xmm8, [rsp + 232]
    mulsd xmm8, xmm7
    movsd xmm9, xmm1
    mulsd xmm9, [rel .coeff_p2_0]
    addsd xmm9, xmm2
    mulsd xmm9, [rel .coeff_p2_1]
    addsd xmm9, xmm3
    mulsd xmm9, [rel .coeff_p2_2]
    mulsd xmm9, xmm8
    addsd xmm6, xmm9
    
    movsd xmm8, [rsp + 240]
    mulsd xmm8, xmm7
    movsd xmm9, xmm2
    mulsd xmm9, [rel .coeff_p3_0]
    addsd xmm9, xmm3
    mulsd xmm9, [rel .coeff_p3_1]
    addsd xmm9, xmm5
    mulsd xmm9, [rel .coeff_p3_2]
    mulsd xmm9, xmm8
    addsd xmm6, xmm9
    
    # Apply flattening
    movsd xmm8, xmm6
    subsd xmm8, xmm2
    mulsd xmm8, xmm4
    movsd xmm9, [rel .one]
    subsd xmm9, xmm4
    mulsd xmm9, xmm2
    addsd xmm8, xmm9
    movsd [rsp + 112 + rcx*8], xmm8
    
    # Compute um similarly
    movsd xmm8, [rsp + 224]
    mulsd xmm8, xmm7
    mulsd xmm8, [rel .coeff_a3]
    movsd xmm6, xmm0
    mulsd xmm6, [rel .coeff_p1_0]
    addsd xmm6, xmm1
    mulsd xmm6, [rel .coeff_p1_1]
    addsd xmm6, xmm2
    mulsd xmm6, [rel .coeff_p1_2]
    mulsd xmm6, xmm8
    
    movsd xmm8, [rsp + 232]
    mulsd xmm8, xmm7
    mulsd xmm8, [rel .coeff_a2]
    movsd xmm9, xmm1
    mulsd xmm9, [rel .coeff_p2_0]
    addsd xmm9, xmm2
    mulsd xmm9, [rel .coeff_p2_1]
    addsd xmm9, xmm3
    mulsd xmm9, [rel .coeff_p2_2]
    mulsd xmm9, xmm8
    addsd xmm6, xmm9
    
    movsd xmm8, [rsp + 240]
    mulsd xmm8, xmm7
    mulsd xmm8, [rel .coeff_a1]
    movsd xmm9, xmm2
    mulsd xmm9, [rel .coeff_p3_0]
    addsd xmm9, xmm3
    mulsd xmm9, [rel .coeff_p3_1]
    addsd xmm9, xmm5
    mulsd xmm9, [rel .coeff_p3_2]
    mulsd xmm9, xmm8
    addsd xmm6, xmm9
    
    # Apply flattening
    movsd xmm8, xmm6
    subsd xmm8, xmm2
    mulsd xmm8, xmm4
    movsd xmm9, [rel .one]
    subsd xmm9, xmm4
    mulsd xmm9, xmm2
    addsd xmm8, xmm9
    movsd [rsp + 56 + rcx*8], xmm8
    
    inc rcx
    jmp .loop_v
    
.done_reconstruct:
    # Apply density and pressure floor
    cmp rcx, 0
    jl .skip_qp_dens
    movsd xmm0, [rsp + 112]
    movsd xmm1, [rsp + 176]
    maxsd xmm0, xmm1
    movsd [rsp + 112], xmm0
    
.skip_qp_dens:
    movsd xmm0, [rsp + 112 + 32]
    movsd xmm1, [rsp + 184]
    maxsd xmm0, xmm1
    movsd [rsp + 112 + 32], xmm0
    
    movsd xmm0, [rsp + 56]
    movsd xmm1, [rsp + 176]
    maxsd xmm0, xmm1
    movsd [rsp + 56], xmm0
    
    movsd xmm0, [rsp + 56 + 32]
    movsd xmm1, [rsp + 184]
    maxsd xmm0, xmm1
    movsd [rsp + 56 + 32], xmm0
    
    # If c >= 0, compute riemann solver and apply viscosity
    cmp r9d, 0
    jl .skip_riemann
    
    # Riemann solver - simplified HLL
    mov rax, r9
    sub rax, 1
    add rax, 4
    imul rax, 7
    
    movsd xmm0, [r13 + rax*8]
    movsd xmm1, [r13 + rax*8 + 8]
    movsd xmm2, [r13 + rax*8 + 32]
    movsd xmm3, [r13 + rax*8 + 40]
    
    # Speed of sound cL, cR
    movsd xmm5, xmm3
    mulsd xmm5, xmm2
    divsd xmm5, xmm0
    sqrtsd xmm5, xmm5
    
    movsd xmm6, [rsp + 56 + 40]
    movsd xmm7, [rsp + 56 + 32]
    mulsd xmm6, xmm7
    movsd xmm7, [rsp + 56]
    divsd xmm6, xmm7
    sqrtsd xmm6, xmm6
    
    # SL, SR
    movsd xmm7, xmm1
    subsd xmm7, xmm5
    movsd xmm8, [rsp + 56 + 8]
    subsd xmm8, xmm6
    minsd xmm7, xmm8
    
    movsd xmm8, xmm1
    addsd xmm8, xmm5
    movsd xmm9, [rsp + 56 + 8]
    addsd xmm9, xmm6
    maxsd xmm8, xmm9
    
    # Flux computation (simplified)
    mov rax, r9
    imul rax, 5
    
    # Mass flux
    movsd xmm10, xmm0
    mulsd xmm10, xmm1
    movsd [rbx + rax*8], xmm10
    
    # Momentum flux
    movsd xmm10, xmm1
    mulsd xmm10, xmm1
    movsd xmm11, xmm2
    addsd xmm10, xmm11
    mulsd xmm10, xmm0
    movsd [rbx + rax*8 + 8], xmm10
    
    movsd xmm10, xmm0
    mulsd xmm10, xmm1
    movsd xmm11, [r13 + rax*8 + 16]
    mulsd xmm10, xmm11
    movsd [rbx + rax*8 + 16], xmm10
    
    movsd xmm10, xmm0
    mulsd xmm10, xmm1
    movsd xmm11, [r13 + rax*8 + 24]
    mulsd xmm10, xmm11
    movsd [rbx + rax*8 + 24], xmm10
    
    # Energy flux
    movsd xmm10, xmm0
    movsd xmm11, xmm1
    mulsd xmm11, xmm1
    movsd xmm12, [r13 + rax*8 + 16]
    mulsd xmm12, xmm12
    addsd xmm11, xmm12
    movsd xmm12, [r13 + rax*8 + 24]
    mulsd xmm12, xmm12
    addsd xmm11, xmm12
    mulsd xmm11, [rel .half]
    mulsd xmm10, xmm11
    movsd xmm11, [r13 + rax*8 + 48]
    addsd xmm10, xmm11
    mulsd xmm10, xmm1
    addsd xmm10, xmm2
    mulsd xmm10, xmm1
    movsd [rbx + rax*8 + 32], xmm10
    
    # Apply artificial viscosity
    mov rax, r9
    add rax, 4
    imul rax, 7
    
    movsd xmm0, [r13 + rax*8 + 8]
    mov rax, r9
    sub rax, 1
    add rax, 4
    imul rax, 7
    movsd xmm1, [r13 + rax*8 + 8]
    
    subsd xmm0, xmm1
    negsd xmm0
    movsd xmm1, [rel .zero]
    maxsd xmm0, xmm1
    
    movsd xmm2, [rsp + 192]
    mulsd xmm2, xmm0
    
    mov rax, r9
    imul rax, 5
    
    mov rax, r9
    add rax, 4
    imul rax, 7
    
    movsd xmm0, [r13 + rax*8]
    mov rax, r9
    sub rax, 1
    add rax, 4
    imul rax, 7
    movsd xmm1, [r13 + rax*8]
    
    subsd xmm0, xmm1
    mulsd xmm0, xmm2
    
    mov rax, r9
    imul rax, 5
    movsd xmm1, [rbx + rax*8]
    addsd xmm1, xmm0
    movsd [rbx + rax*8], xmm1
    
.skip_riemann:
    
    # Copy qp to prevp
    mov rdi, rsp
    mov rsi, rsp + 112
    xor rcx, rcx
.copy_prevp:
    cmp rcx, 7
    jge .end_copy_prevp
    movsd xmm0, [rsi]
    movsd [rdi], xmm0
    add rdi, 8
    add rsi, 8
    inc rcx
    jmp .copy_prevp
    
.end_copy_prevp:
    
    inc r9d
    jmp .loop_c
    
.end_loop_c:
    add rsp, 400
    
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    
    pop rbp
    ret

.section .rodata
.align 8
.one:              .double 1.0
.zero:             .double 0.0
.half:             .double 0.5
.three:            .double 3.0
.four:             .double 4.0
.tiny_threshold:   .double 1e-99
.float_085:        .double 0.85
.float_075:        .double 0.75
.float_01:         .double 0.1
.float_05:         .double 0.5
.epsilon:          .double 1e-36
.coeff_b1a:        .double 13.0/12.0
.coeff_b1b:        .double 0.25
.coeff_a1:         .double 0.1
.coeff_a2:         .double 0.6
.coeff_a3:         .double 0.3
.coeff_p1_0:       .double 2.0/6.0
.coeff_p1_1:       .double -7.0/6.0
.coeff_p1_2:       .double 11.0/6.0
.coeff_p2_0:       .double -1.0/6.0
.coeff_p2_1:       .double 5.0/6.0
.coeff_p2_2:       .double 2.0/6.0
.coeff_p3_0:       .double 2.0/6.0
.coeff_p3_1:       .double 5.0/6.0
.coeff_p3_2:       .double -1.0/6.0
