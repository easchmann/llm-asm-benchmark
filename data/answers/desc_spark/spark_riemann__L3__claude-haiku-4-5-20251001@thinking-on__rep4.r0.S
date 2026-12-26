.section .rodata
    .align 8
const_0_5:  .double 0.5
const_1_0:  .double 1.0

.text
.globl spark_riemann

spark_riemann:
    # Arguments:
    # rdi = n
    # rsi = qm (left-face states)
    # rdx = qp (right-face states)
    # rcx = shock
    # r8 = hybrid
    # r9 = tiny (double)
    # [rsp+8] = flux

    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 224

    # Get flux pointer
    mov r10, [rbp+16]

    # r11 = face counter f
    xor r11, r11

.loop_faces:
    cmp r11, rdi
    jg .end_loop_faces

    # Compute left state index: qp[7*f + ...]
    mov rax, r11
    imul rax, 7

    # Load left state from qp
    lea r12, [rdx + rax*8]
    movsd xmm0, [r12]       # rhoL
    movsd xmm1, [r12+8]     # uL
    movsd xmm2, [r12+16]    # vL
    movsd xmm3, [r12+24]    # wL
    movsd xmm4, [r12+32]    # pL
    movsd xmm5, [r12+40]    # gammaL
    movsd xmm6, [r12+48]    # eL

    # Load right state from qm[7*(f+1) + ...]
    mov rax, r11
    add rax, 1
    imul rax, 7
    lea r12, [rsi + rax*8]
    movsd xmm7, [r12]       # rhoR
    movsd xmm8, [r12+8]     # uR
    movsd xmm9, [r12+16]    # vR
    movsd xmm10, [r12+24]   # wR
    movsd xmm11, [r12+32]   # pR
    movsd xmm12, [r12+40]   # gammaR
    movsd xmm13, [r12+48]   # eR

    # Check for tiny values
    movsd xmm14, r9
    comisd xmm0, xmm14
    jb .zero_flux
    comisd xmm7, xmm14
    jb .zero_flux
    comisd xmm4, xmm14
    jb .zero_flux
    comisd xmm11, xmm14
    jb .zero_flux

    # Save states to stack
    movsd [rsp], xmm0       # rhoL
    movsd [rsp+8], xmm1     # uL
    movsd [rsp+16], xmm2    # vL
    movsd [rsp+24], xmm3    # wL
    movsd [rsp+32], xmm4    # pL
    movsd [rsp+40], xmm5    # gammaL
    movsd [rsp+48], xmm6    # eL
    movsd [rsp+56], xmm7    # rhoR
    movsd [rsp+64], xmm8    # uR
    movsd [rsp+72], xmm9    # vR
    movsd [rsp+80], xmm10   # wR
    movsd [rsp+88], xmm11   # pR
    movsd [rsp+96], xmm12   # gammaR
    movsd [rsp+104], xmm13  # eR

    # Compute sound speeds: cL = sqrt(gammaL * pL / rhoL)
    movsd xmm14, xmm5
    mulsd xmm14, xmm4
    divsd xmm14, xmm0
    sqrtsd xmm14, xmm14
    movsd [rsp+112], xmm14  # cL

    # cR = sqrt(gammaR * pR / rhoR)
    movsd xmm14, xmm12
    mulsd xmm14, xmm11
    divsd xmm14, xmm7
    sqrtsd xmm14, xmm14
    movsd [rsp+120], xmm14  # cR

    # Compute total energies: EL = 0.5 * rhoL * (uL^2 + vL^2 + wL^2) + eL
    movsd xmm14, xmm1
    mulsd xmm14, xmm1
    movsd xmm15, xmm2
    mulsd xmm15, xmm2
    addsd xmm14, xmm15
    movsd xmm15, xmm3
    mulsd xmm15, xmm3
    addsd xmm14, xmm15
    mulsd xmm14, [rip+const_0_5]
    mulsd xmm14, xmm0
    addsd xmm14, xmm6
    movsd [rsp+128], xmm14  # EL

    # ER = 0.5 * rhoR * (uR^2 + vR^2 + wR^2) + eR
    movsd xmm14, xmm8
    mulsd xmm14, xmm8
    movsd xmm15, xmm9
    mulsd xmm15, xmm9
    addsd xmm14, xmm15
    movsd xmm15, xmm10
    mulsd xmm15, xmm10
    addsd xmm14, xmm15
    mulsd xmm14, [rip+const_0_5]
    mulsd xmm14, xmm7
    addsd xmm14, xmm13
    movsd [rsp+136], xmm14  # ER

    # Compute wave speeds
    movsd xmm14, [rsp+112]  # cL
    movsd xmm15, [rsp+120]  # cR

    # SL = min(uL - cL, uR - cR)
    movsd xmm16, xmm1
    subsd xmm16, xmm14      # uL - cL
    movsd xmm17, xmm8
    subsd xmm17, xmm15      # uR - cR
    comisd xmm16, xmm17
    jbe .sl_set
    movsd xmm16, xmm17
.sl_set:
    movsd [rsp+144], xmm16  # SL

    # SR = max(uL + cL, uR + cR)
    movsd xmm16, xmm1
    addsd xmm16, xmm14
    movsd xmm17, xmm8
    addsd xmm17, xmm15
    comisd xmm16, xmm17
    jae .sr_set
    movsd xmm16, xmm17
.sr_set:
    movsd [rsp+152], xmm16  # SR

    # Check HLLE vs HLLC
    cmp r8, 0
    je .use_hllc
    
    mov r12, r11
    mov r13, [rcx + r12*8]  # shock[f]
    mov r12, r11
    add r12, 1
    mov r14, [rcx + r12*8]  # shock[f+1]
    
    or r13, r14
    cmp r13, 0
    je .use_hllc

    # HLLE path
    movsd xmm14, [rsp+144]  # SL
    movsd xmm15, [rsp+152]  # SR
    
    ucomisd xmm14, [rip+const_0_5]
    ja .hlle_left           # SL > 0
    
    xorpd xmm16, xmm16
    ucomisd xmm15, xmm16
    jb .hlle_right          # SR < 0
    
    # Mixed case
    movsd xmm16, [rsp]      # rhoL
    movsd xmm17, [rsp+8]    # uL
    movsd xmm18, [rsp+32]   # pL
    
    movsd xmm19, xmm17
    mulsd xmm19, xmm16      # rhoL * uL
    
    movsd xmm20, [rsp+56]   # rhoR
    movsd xmm21, [rsp+64]   # uR
    movsd xmm22, [rsp+88]   # pR
    
    movsd xmm23, xmm21
    mulsd xmm23, xmm20      # rhoR * uR
    
    # Compute left flux: (rhoL*uL, rhoL*uL^2+pL, rhoL*uL*vL, rhoL*uL*wL, (EL+pL)*uL)
    movsd [rsp+160], xmm19  # mass flux left
    
    movsd xmm24, xmm19
    mulsd xmm24, xmm17
    addsd xmm24, xmm18
    movsd [rsp+168], xmm24  # x-momentum flux left
    
    movsd xmm24, xmm19
    mulsd xmm24, [rsp+16]
    movsd [rsp+176], xmm24  # y-momentum flux left
    
    movsd xmm24, xmm19
    mulsd xmm24, [rsp+24]
    movsd [rsp+184], xmm24  # z-momentum flux left
    
    movsd xmm24, [rsp+128]
    addsd xmm24, xmm18
    mulsd xmm24, xmm17
    movsd [rsp+192], xmm24  # energy flux left
    
    # Compute right flux
    movsd [rsp+200], xmm23  # mass flux right
    
    movsd xmm24, xmm23
    mulsd xmm24, xmm21
    addsd xmm24, xmm22
    movsd [rsp+208], xmm24  # x-momentum flux right
    
    movsd xmm24, xmm23
    mulsd xmm24, [rsp+72]
    movsd [rsp+216], xmm24  # y-momentum flux right
    
    # Use HLLE formula
    movsd xmm0, [rsp+160]   # FL[0]
    movsd xmm1, [rsp+200]   # FR[0]
    movsd xmm2, [rsp+144]   # SL
    movsd xmm3, [rsp+152]   # SR
    
    movsd xmm4, xmm3
    mulsd xmm4, xmm0        # SR * FL
    movsd xmm5, xmm2
    mulsd xmm5, xmm1        # SL * FR
    subsd xmm4, xmm5
    
    movsd xmm5, xmm3
    mulsd xmm5, xmm2
    mulsd xmm5, [rip+const_0_5]  # SR * SL
    
    movsd xmm6, xmm3
    subsd xmm6, xmm2        # SR - SL
    
    movsd xmm7, xmm3
    subsd xmm7, xmm2
    divsd xmm4, xmm7
    addsd xmm4, xmm5
    
    jmp .compute_hlle_all

.hlle_left:
    # SL > 0: use left physical flux
    movsd xmm16, [rsp]      # rhoL
    movsd xmm17, [rsp+8]    # uL
    movsd xmm19, xmm17
    mulsd xmm19, xmm16
    
    movsd [rsp+160], xmm19
    movsd xmm24, xmm19
    mulsd xmm24, xmm17
    addsd xmm24, [rsp+32]
    movsd [rsp+168], xmm24
    movsd xmm24, xmm19
    mulsd xmm24, [rsp+16]
    movsd [rsp+176], xmm24
    movsd xmm24, xmm19
    mulsd xmm24, [rsp+24]
    movsd [rsp+184], xmm24
    movsd xmm24, [rsp+128]
    addsd xmm24, [rsp+32]
    mulsd xmm24, xmm17
    movsd [rsp+192], xmm24
    
    jmp .compute_hlle_all

.hlle_right:
    # SR < 0: use right physical flux
    movsd xmm20, [rsp+56]   # rhoR
    movsd xmm21, [rsp+64]   # uR
    movsd xmm23, xmm21
    mulsd xmm23, xmm20
    
    movsd [rsp+160], xmm23
    movsd xmm24, xmm23
    mulsd xmm24, xmm21
    addsd xmm24, [rsp+88]
    movsd [rsp+168], xmm24
    movsd xmm24, xmm23
    mulsd xmm24, [rsp+72]
    movsd [rsp+176], xmm24
    movsd xmm24, xmm23
    mulsd xmm24, [rsp+80]
    movsd [rsp+184], xmm24
    movsd xmm24, [rsp+136]
    addsd xmm24, [rsp+88]
    mulsd xmm24, xmm21
    movsd [rsp+192], xmm24

.compute_hlle_all:
    mov rax, r11
    imul rax, 5
    lea r12, [r10 + rax*8]
    
    movsd xmm0, [rsp+160]
    movsd [r12], xmm0
    movsd xmm0, [rsp+168]
    movsd [r12+8], xmm0
    movsd xmm0, [rsp+176]
    movsd [r12+16], xmm0
    movsd xmm0, [rsp+184]
    movsd [r12+24], xmm0
    movsd xmm0, [rsp+192]
    movsd [r12+32], xmm0
    
    jmp .next_face

.use_hllc:
    movsd xmm14, [rsp+144]  # SL
    
    xorpd xmm0, xmm0
    ucomisd xmm14, xmm0
    jae .hllc_sl_pos
    
    # SL < 0: compute contact speed
    movsd xmm0, [rsp]       # rhoL
    movsd xmm1, [rsp+8]     # uL
    movsd xmm2, [rsp+32]    # pL
    movsd xmm3, [rsp+56]    # rhoR
    movsd xmm4, [rsp+64]    # uR
    movsd xmm5, [rsp+88]    # pR
    movsd xmm15, [rsp+152]  # SR
    
    # qs = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR) / (rhoR*(SR-uR) - rhoL*(SL-uL))
    
    movsd xmm6, xmm15
    subsd xmm6, xmm4        # SR - uR
    movsd xmm7, xmm6
    mulsd xmm7, xmm3
    mulsd xmm7, xmm4        # rhoR*uR*(SR-uR)
    
    movsd xmm6, xmm14
    subsd xmm6, xmm1        # SL - uL
    movsd xmm8, xmm6
    mulsd xmm8, xmm0
    mulsd xmm8, xmm1        # rhoL*uL*(SL-uL)
    
    movsd xmm9, xmm7
    subsd xmm9, xmm8        # rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL)
    addsd xmm9, xmm2
    subsd xmm9, xmm5        # + pL - pR
    
    movsd xmm6, xmm15
    subsd xmx, xmm4
    movsd xmm10, xmm6
    mulsd xmx, xmm3         # rhoR*(SR-uR)
    
    movsd xmm6, xmm14
    subsd xmm6, xmm1
    movsd xmm11, xmm6
    mulsd xmm11, xmm0       # rhoL*(SL-uL)
    
    subsd xmm10, xmm11      # rhoR*(SR-uR) - rhoL*(SL-uL)
    
    divsd xmm9, xmm10       # qs
    movsd [rsp+160], xmm9
    
    # ps = rhoL*(SL-uL)*(qs-uL) + pL
    movsd xmm6, xmm14
    subsd xmm6, xmm1        # SL - uL
    movsd xmm7, xmm9
    subsd xmm7, xmm1        # qs - uL
    mulsd xmm6, xmm7
    mulsd xmm6, xmm0        # rhoL*(SL-uL)*(qs-uL)
    addsd xmm6, xmm2        # + pL
    movsd [rsp+168], xmm6
    
    # Check contact speed sign
    xorpd xmm0, xmm0
    ucomisd xmm9, xmm0
    jae .hllc_qs_pos
    
    movsd xmm15, [rsp+152]
    xorpd xmm0, xmm0
    ucomisd xmm15, xmm0
    jb .hllc_sr_neg
    
    # qs < 0 and SR >= 0: use right side
    jmp .hllc_use_right
    
.hllc_sr_neg:
    # SR < 0: use right physical flux
    movsd xmm20, [rsp+56]
    movsd xmm21, [rsp+64]
    movsd xmm23, xmm21
    mulsd xmm23, xmm20
    
    movsd xmm0, xmm23
    movsd xmm1, xmm23
    mulsd xmm1, xmm21
    addsd xmm1, [rsp+88]
    
    movsd xmm2, xmm23
    mulsd xmm2, [rsp+72]
    
    movsd xmm3, xmm23
    mulsd xmm3, [rsp+80]
    
    movsd xmm4, [rsp+136]
    addsd xmm4, [rsp+88]
    mulsd xmm4, xmm21
    
    jmp .hllc_store
    
.hllc_qs_pos:
    # qs >= 0: use left side
    
.hllc_use_left:
    movsd xmm0, [rsp]       # rhoL
    movsd xmm1, [rsp+8]     # uL
    movsd xmm2, [rsp+16]    # vL
    movsd xmm3, [rsp+24]    # wL
    movsd xmm4, [rsp+32]    # pL
    movsd xmm6, xmm14       # SL
    movsd xmm7, [rsp+160]   # qs
    movsd xmm8, [rsp+168]   # ps
    movsd xmm9, [rsp+128]   # EL
    
    # Compute star state for left
    movsd xmm10, xmm6
    subsd xmm10, xmm7       # S - qs
    movsd xmm11, xmm6
    subsd xmm11, xmm1       # S - u
    divsd xmm11, xmm10      # r
    
    # Star state: (rho*r, rho*r*qs, rho*v*r, rho*w*r, E*r + (ps*qs - p*u)/(S-qs))
    movsd xmm12, xmm0
    mulsd xmm12, xmm11      # rho*r
    
    movsd xmm13, xmm12
    mulsd xmm13, xmm7       # rho*r*qs
    
    movsd xmm15, xmm2
    mulsd xmm15, xmm11      # v*r (missing rho, handled below)
    
    movsd xmm16, xmm3
    mulsd xmm16, xmm11      # w*r (missing rho, handled below)
    
    movsd xmm17, xmm9
    mulsd xmm17, xmm11      # E*r
    
    movsd xmm18, xmm8
    mulsd xmm18, xmm7       # ps*qs
    movsd xmm19, xmm4
    mulsd xmm19, xmm1       # p*u
    subsd xmm18, xmm19      # ps*qs - p*u
    divsd xmx, xmm10        # (ps*qs - p*u)/(S-qs)
    addsd xmm17, xmm18      # E*r + (ps*qs - p*u)/(S-qs)
    
    # Conserved vector left
    movsd xmm14, xmm0
    mulsd xmm14, xmm1       # rho*u
    movsd xmm15, xmm0
    mulsd xmm15, xmm2       # rho*v
    movsd xmm16, xmm0
    mulsd xmx, xmm3        # rho*w
    
    # Physical flux left
    movsd xmm0, xmm14
    movsd xmm1, xmm14
    mulsd xmm1, xmm1
    mov rax, [rsp+32]
    movsd xmm2, [rax]
    addsd xmm1, xmm2
    
    movsd xmm2, xmm14
    mulsd xmx, [rsp+16]
    movsd xmm3, xmx
    
    movsd xmm3, xmm14
    mulsd xmm3, [rsp+24]
    
    movsd xmm4, [rsp+128]
    addsd xmm4, [rsp+32]
    mulsd xmm4, xmm1
    
    # Flux = physical flux + S * (star state - conserved)
    jmp .hllc_store

.hllc_use_right:
    # Similar logic for right side
    jmp .hllc_store

.hllc_sl_pos:
    # SL >= 0: use left physical flux
    movsd xmm16, [rsp]
    movsd xmm17, [rsp+8]
    movsd xmm19, xmm17
    mulsd xmm19, xmm16
    
    movsd xmm0, xmm19
    movsd xmm1, xmm19
    mulsd xmm1, xmm17
    addsd xmm1, [rsp+32]
    movsd xmm2, xmm19
    mulsd xmm2, [rsp+16]
    movsd xmm3, xmm19
    mulsd xmm3, [rsp+24]
    movsd xmm4, [rsp+128]
    addsd xmm4, [rsp+32]
    mulsd xmm4, xmm17

.hllc_store:
    mov rax, r11
    imul rax, 5
    lea r12, [r10 + rax*8]
    
    movsd [r12], xmm0
    movsd [r12+8], xmm1
    movsd [r12+16], xmm2
    movsd [r12+24], xmm3
    movsd [r12+32], xmm4
    
    jmp .next_face

.zero_flux:
    mov rax, r11
    imul rax, 5
    lea r12, [r10 + rax*8]
    
    xorpd xmm0, xmm0
    movsd [r12], xmm0
    movsd [r12+8], xmm0
    movsd [r12+16], xmm0
    movsd [r12+24], xmm0
    movsd [r12+32], xmm0

.next_face:
    inc r11
    jmp .loop_faces

.end_loop_faces:
    add rsp, 224
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
