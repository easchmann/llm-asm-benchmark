.globl spark_weno
.p2align 4
spark_weno:
    push rbp
    mov rbp, rsp
    sub rsp, 160
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # Arguments (System V x86-64):
    # rdi = n, rsi = q, rdx = flat, xmm0 = smalldens, xmm1 = smallpres, rcx = qm, r8 = qp
    
    mov r12, rdi                # r12 = n
    mov r13, rsi                # r13 = q
    mov r14, rdx                # r14 = flat
    mov r15, rcx                # r15 = qm
    
    movsd [rbp - 16], xmm0      # save smalldens
    movsd [rbp - 24], xmm1      # save smallpres
    mov [rbp - 32], r8          # save qp
    
    xor r10, r10                # i = 0
    
.Li_loop:
    cmp r10, r12
    jge .Li_end
    
    # Load flat[i]
    movsd xmm15, [r14 + r10*8]
    
    # Base output index: 7*i
    mov r11d, r10d
    imul r11d, 7
    
    xor r9d, r9d                # v = 0
    
.Lv_loop:
    cmp r9d, 7
    jge .Lv_end
    
    # Input index: 7*i + v
    mov eax, r11d
    add eax, r9d
    
    # Load stencil points
    # Q(i,v) at index 7*(i+2)+v, but using offset form
    mov rcx, r10
    imul rcx, 7
    add rcx, r9
    
    movsd xmm0, [r13 + rcx*8 - 112]    # s0 = Q(i-2,v)
    movsd xmm1, [r13 + rcx*8 - 56]     # s1 = Q(i-1,v)
    movsd xmm2, [r13 + rcx*8]          # s2 = Q(i,v)
    movsd xmm3, [r13 + rcx*8 + 56]     # s3 = Q(i+1,v)
    movsd xmm4, [r13 + rcx*8 + 112]    # s4 = Q(i+2,v)
    
    # Save stencil points
    movsd [rsp], xmm0           # s0
    movsd [rsp + 8], xmm1       # s1
    movsd [rsp + 16], xmm2      # s2
    movsd [rsp + 24], xmm3      # s3
    movsd [rsp + 32], xmm4      # s4
    
    # Compute b1: 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2
    movsd xmm5, xmm0
    movsd xmm6, xmm1
    addsd xmm6, xmm6
    subsd xmm5, xmm6
    addsd xmm5, xmm2            # t = s0-2*s1+s2
    
    movsd xmm6, xmm0
    movsd xmm7, xmm1
    mulsd xmm7, [.LC_4]
    subsd xmm6, xmm7
    movsd xmm7, xmm2
    mulsd xmm7, [.LC_3]
    addsd xmm6, xmm7            # u = s0-4*s1+3*s2
    
    movsd xmm7, xmm5
    mulsd xmm7, xmm5
    mulsd xmm7, [.LC_13_12]
    movsd xmm8, xmm6
    mulsd xmm8, xmm6
    mulsd xmm8, [.LC_0_25]
    addsd xmm7, xmm8
    movsd [rsp + 40], xmm7      # b1
    
    # Compute b2: 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2
    movsd xmm5, xmm1
    movsd xmm6, xmm2
    addsd xmm6, xmm6
    subsd xmm5, xmm6
    addsd xmm5, xmm3            # t
    
    movsd xmm6, xmm1
    subsd xmm6, xmm3            # u
    
    movsd xmm7, xmm5
    mulsd xmm7, xmm5
    mulsd xmm7, [.LC_13_12]
    movsd xmm8, xmm6
    mulsd xmm8, xmm6
    mulsd xmm8, [.LC_0_25]
    addsd xmm7, xmm8
    movsd [rsp + 48], xmm7      # b2
    
    # Compute b3: 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2
    movsd xmm5, xmm2
    movsd xmm6, xmm3
    addsd xmm6, xmm6
    subsd xmm5, xmm6
    addsd xmm5, xmm4            # t
    
    movsd xmm6, xmm2
    mulsd xmm6, [.LC_3]
    movsd xmm7, xmm3
    mulsd xmm7, [.LC_4]
    subsd xmm6, xmm7
    addsd xmm6, xmm4            # u
    
    movsd xmm7, xmm5
    mulsd xmm7, xmm5
    mulsd xmm7, [.LC_13_12]
    movsd xmm8, xmm6
    mulsd xmm8, xmm6
    mulsd xmm8, [.LC_0_25]
    addsd xmm7, xmm8
    movsd [rsp + 56], xmm7      # b3
    
    # Compute tau = |b1 - b3|
    movsd xmm5, [rsp + 40]
    movsd xmm6, [rsp + 56]
    subsd xmm5, xmm6
    
    # Take absolute value
    xorpd xmm7, xmm7
    comisd xmm5, xmm7
    jge .L_tau_pos
    xorpd xmm6, xmm6
    subsd xmm6, xmm5
    movsd xmm5, xmm6
.L_tau_pos:
    movsd [rsp + 64], xmm5      # tau
    
    # Update b1, b2, b3
    movsd xmm5, [rsp + 40]
    addsd xmm5, [.LC_1e_36]
    movsd xmm6, [rsp + 64]
    divsd xmm6, xmm5
    addsd xmm6, [.LC_1]
    movsd [rsp + 40], xmm6      # b1 updated
    
    movsd xmm5, [rsp + 48]
    addsd xmm5, [.LC_1e_36]
    movsd xmm6, [rsp + 64]
    divsd xmm6, xmm5
    addsd xmm6, [.LC_1]
    movsd [rsp + 48], xmm6      # b2 updated
    
    movsd xmm5, [rsp + 56]
    addsd xmm5, [.LC_1e_36]
    movsd xmm6, [rsp + 64]
    divsd xmm6, xmm5
    addsd xmm6, [.LC_1]
    movsd [rsp + 56], xmm6      # b3 updated
    
    # Compute up weights: a1=0.1*b1, a2=0.6*b2, a3=0.3*b3
    movsd xmm5, [rsp + 40]
    mulsd xmm5, [.LC_0_1]
    movsd [rsp + 72], xmm5      # a1
    
    movsd xmm5, [rsp + 48]
    mulsd xmm5, [.LC_0_6]
    movsd [rsp + 80], xmm5      # a2
    
    movsd xmm5, [rsp + 56]
    mulsd xmm5, [.LC_0_3]
    movsd [rsp + 88], xmm5      # a3
    
    # inv = 1/(a1+a2+a3)
    movsd xmm5, [rsp + 72]
    addsd xmm5, [rsp + 80]
    addsd xmm5, [rsp + 88]
    movsd xmm6, [.LC_1]
    divsd xmm6, xmm5
    movsd [rsp + 96], xmm6      # inv
    
    # Compute up
    movsd xmm0, [rsp]           # s0
    movsd xmm1, [rsp + 8]       # s1
    movsd xmm2, [rsp + 16]      # s2
    movsd xmm3, [rsp + 24]      # s3
    movsd xmm4, [rsp + 32]      # s4
    
    # Stencil 1
    movsd xmm5, xmm0
    mulsd xmm5, [.LC_2_6]
    movsd xmm6, xmm1
    mulsd xmm6, [.LC_m7_6]
    addsd xmm5, xmm6
    movsd xmm6, xmm2
    mulsd xmm6, [.LC_11_6]
    addsd xmm5, xmm6
    
    movsd xmm6, [rsp + 72]
    mulsd xmm6, [rsp + 96]
    mulsd xmm5, xmm6
    movsd [rsp + 104], xmm5     # Temporary for up computation
    
    # Stencil 2
    movsd xmm5, xmm1
    mulsd xmm5, [.LC_m1_6]
    movsd xmm6, xmm2
    mulsd xmm6, [.LC_5_6]
    addsd xmm5, xmm6
    movsd xmm6, xmm3
    mulsd xmm6, [.LC_2_6]
    addsd xmm5, xmm6
    
    movsd xmm6, [rsp + 80]
    mulsd xmm6, [rsp + 96]
    mulsd xmm5, xmm6
    addsd xmm5, [rsp + 104]
    movsd [rsp + 104], xmm5
    
    # Stencil 3
    movsd xmm5, xmm2
    mulsd xmm5, [.LC_2_6]
    movsd xmm6, xmm3
    mulsd xmm6, [.LC_5_6]
    addsd xmm5, xmm6
    movsd xmm6, xmm4
    mulsd xmm6, [.LC_m1_6]
    addsd xmm5, xmm6
    
    movsd xmm6, [rsp + 88]
    mulsd xmm6, [rsp + 96]
    mulsd xmm5, xmm6
    addsd xmm5, [rsp + 104]
    
    # up = f*up + (1-f)*s2
    movsd xmm6, xmm15           # f
    movsd xmm7, [.LC_1]
    subsd xmm7, xmm6            # 1-f
    mulsd xmm5, xmm6
    movsd xmm8, xmm2            # s2
    mulsd xmm8, xmm7
    addsd xmm5, xmm8
    movsd [rsp + 104], xmm5     # up
    
    # Compute um weights: a1=0.3*b1, a2=0.6*b2, a3=0.1*b3
    movsd xmm5, [rsp + 40]
    mulsd xmm5, [.LC_0_3]
    movsd [rsp + 72], xmm5
    
    movsd xmm5, [rsp + 48]
    mulsd xmm5, [.LC_0_6]
    movsd [rsp + 80], xmm5
    
    movsd xmm5, [rsp + 56]
    mulsd xmm5, [.LC_0_1]
    movsd [rsp + 88], xmm5
    
    # inv = 1/(a1+a2+a3)
    movsd xmm5, [rsp + 72]
    addsd xmm5, [rsp + 80]
    addsd xmm5, [rsp + 88]
    movsd xmm6, [.LC_1]
    divsd xmm6, xmm5
    movsd [rsp + 96], xmm6
    
    # Compute um
    movsd xmm0, [rsp]
    movsd xmm1, [rsp + 8]
    movsd xmm2, [rsp + 16]
    movsd xmm3, [rsp + 24]
    movsd xmm4, [rsp + 32]
    
    # Stencil 1
    movsd xmm5, xmm0
    mulsd xmm5, [.LC_m1_6]
    movsd xmm6, xmm1
    mulsd xmm6, [.LC_5_6]
    addsd xmm5, xmm6
    movsd xmm6, xmm2
    mulsd xmm6, [.LC_2_6]
    addsd xmm5, xmm6
    
    movsd xmm6, [rsp + 72]
    mulsd xmm6, [rsp + 96]
    mulsd xmm5, xmm6
    movsd [rsp + 112], xmm5
    
    # Stencil 2
    movsd xmm5, xmm1
    mulsd xmm5, [.LC_2_6]
    movsd xmm6, xmm2
    mulsd xmm6, [.LC_5_6]
    addsd xmm5, xmm6
    movsd xmm6, xmm3
    mulsd xmm6, [.LC_m1_6]
    addsd xmm5, xmm6
    
    movsd xmm6, [rsp + 80]
    mulsd xmm6, [rsp + 96]
    mulsd xmm5, xmm6
    addsd xmm5, [rsp + 112]
    movsd [rsp + 112], xmm5
    
    # Stencil 3
    movsd xmm5, xmm2
    mulsd xmm5, [.LC_11_6]
    movsd xmm6, xmm3
    mulsd xmm6, [.LC_m7_6]
    addsd xmm5, xmm6
    movsd xmm6, xmm4
    mulsd xmm6, [.LC_2_6]
    addsd xmm5, xmm6
    
    movsd xmm6, [rsp + 88]
    mulsd xmm6, [rsp + 96]
    mulsd xmm5, xmm6
    addsd xmm5, [rsp + 112]
    
    # um = f*um + (1-f)*s2
    movsd xmm6, xmm15
    movsd xmm7, [.LC_1]
    subsd xmm7, xmm6
    mulsd xmm5, xmm6
    movsd xmm8, xmm2
    mulsd xmm8, xmm7
    addsd xmm5, xmm8
    movsd [rsp + 112], xmm5     # um
    
    # Check monotonicity
    movsd xmm5, [rsp + 104]     # up
    movsd xmm6, [rsp + 16]      # s2
    subsd xmm5, xmm6            # up - s2
    
    movsd xmm6, [rsp + 16]      # s2
    movsd xmm7, [rsp + 112]     # um
    subsd xmm6, xmm7            # s2 - um
    
    mulsd xmm5, xmm6            # (up-s2)*(s2-um)
    
    xorpd xmm6, xmm6
    comisd xmm5, xmm6
    jle .L_set_mono
    
    # Not monotone, use computed values
    movsd xmm10, [rsp + 104]    # up
    movsd xmm11, [rsp + 112]    # um
    jmp .L_store
    
.L_set_mono:
    # Set to s2
    movsd xmm10, [rsp + 16]     # s2
    movsd xmm11, [rsp + 16]     # s2
    
.L_store:
    # Store in qp[7*i+v] and qm[7*i+v]
    mov r8, [rbp - 32]          # qp pointer
    movsd [r8 + rax*8], xmm10   # qp[7*i+v]
    movsd [r15 + rax*8], xmm11  # qm[7*i+v]
    
    inc r9d
    jmp .Lv_loop
    
.Lv_end:
    # Apply density/pressure constraints
    mov r8, [rbp - 32]          # qp
    mov rax, r11d
    
    # Check qp density
    movsd xmm0, [r8 + rax*8]
    movsd xmm1, [rbp - 16]
    comisd xmm0, xmm1
    jge .Lqp_dens_ok
    movsd [r8 + rax*8], xmm1
.Lqp_dens_ok:
    
    # Check qp pressure (offset 4 = +32 bytes in 8-byte units)
    movsd xmm0, [r8 + rax*8 + 32]
    movsd xmm1, [rbp - 24]
    comisd xmm0, xmm1
    jge .Lqp_pres_ok
    movsd [r8 + rax*8 + 32], xmm1
.Lqp_pres_ok:
    
    # Check qm density
    movsd xmm0, [r15 + rax*8]
    movsd xmm1, [rbp - 16]
    comisd xmm0, xmm1
    jge .Lqm_dens_ok
    movsd [r15 + rax*8], xmm1
.Lqm_dens_ok:
    
    # Check qm pressure
    movsd xmm0, [r15 + rax*8 + 32]
    movsd xmm1, [rbp - 24]
    comisd xmm0, xmm1
    jge .Lqm_pres_ok
    movsd [r15 + rax*8 + 32], xmm1
.Lqm_pres_ok:
    
    inc r10
    jmp .Li_loop
    
.Li_end:
    add rsp, 160
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.section .rodata
.align 8
.LC_1: .double 1.0
.LC_0_1: .double 0.1
.LC_0_3: .double 0.3
.LC_0_6: .double 0.6
.LC_0_25: .double 0.25
.LC_1e_36: .double 1e-36
.LC_2: .double 2.0
.LC_3: .double 3.0
.LC_4: .double 4.0
.LC_13_12: .double 1.08333333333333333333
.LC_2_6: .double 0.33333333333333333333
.LC_5_6: .double 0.83333333333333333333
.LC_11_6: .double 1.83333333333333333333
.LC_m1_6: .double -0.16666666666666666667
.LC_m7_6: .double -1.16666666666666666667
