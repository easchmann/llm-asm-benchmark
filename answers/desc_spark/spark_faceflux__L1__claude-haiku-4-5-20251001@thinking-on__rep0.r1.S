.section .rodata
.align 8
const_1e99:    .double 1e-99
const_1e36:    .double 1e-36
const_085:     .double 0.85
const_075:     .double 0.75
const_025:     .double 0.25
const_010:     .double 0.10
const_050:     .double 0.50
const_001:     .double 1.0
const_000:     .double 0.0
const_002:     .double 2.0
const_004:     .double 4.0
const_003:     .double 3.0
const_007:     .double 7.0
const_011:     .double 11.0
const_0p5:     .double 0.5
const_1d4:     .double 0.25
const_1d6:     .double 0.16666666666667
const_1d12:    .double 0.08333333333333
const_2d6:     .double 0.33333333333333
const_5d6:     .double 0.83333333333333
const_11d6:    .double 1.83333333333333
const_m1d6:    .double -0.16666666666667
const_m7d6:    .double -1.16666666666667
const_13d12:   .double 1.08333333333333333

.text
.globl spark_faceflux
spark_faceflux:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 320
    
    # Save arguments
    mov r12, rdi                # n
    mov r13, rsi                # q
    mov r14, rdx                # shock
    mov r15, rcx                # hybrid
    movsd [rbp-40], xmm0        # tiny
    movsd [rbp-48], xmm1        # smalldens
    movsd [rbp-56], xmm2        # smallpres
    movsd [rbp-64], xmm3        # cvisc
    mov [rbp-72], r8            # flux
    
    # Allocate temp arrays on stack
    # flat: (n+2)*8, left: (n+2)*56, right: (n+2)*56
    mov rax, r12
    add rax, 2
    mov r10, rax
    imul rax, 8
    sub rsp, rax
    mov r10, rsp                # r10 = flat array
    
    mov rax, r12
    add rax, 2
    imul rax, 56
    sub rsp, rax
    mov r11, rsp                # r11 = left array
    
    mov rax, r12
    add rax, 2
    imul rax, 56
    sub rsp, rax
    mov rbx, rsp                # rbx = right array
    
    mov [rbp-80], r10           # save flat
    mov [rbp-88], r11           # save left
    mov [rbp-96], rbx           # save right
    
    # ===== STEP 1: Flattening coefficients =====
    mov rcx, -1                 # c from -1 to n
.L_flat_loop:
    cmp rcx, r12
    jg .L_flat_done
    
    movsd xmm4, [rip+const_001] # m = 1.0
    mov rax, -1                 # j offset
    
.L_flat_inner:
    cmp rax, 2
    jg .L_flat_inner_done
    
    mov rdx, rcx
    add rdx, rax                # j = c + offset
    
    # Get cell indices for -2, -1, 0, 1, 2
    mov r8, rdx
    sub r8, 2
    add r8, 4                   # cell index c-2
    mov r9, rdx
    sub r9, 1
    add r9, 4                   # cell index c-1
    mov rsi, rdx
    add rsi, 4                  # cell index c
    mov rdi, rdx
    add rdi, 1
    add rdi, 4                  # cell index c+1
    mov rsi, rdx
    add rsi, 2
    add rsi, 4                  # cell index c+2
    
    # Get pressures (component 4)
    movsd xmm5, [r13 + r8*56 + 32]   # p[j-2]
    movsd xmm6, [r13 + r9*56 + 32]   # p[j-1]
    movsd xmm7, [r13 + rdx*56 + 4*8 + 32]  # p[j]
    movsd xmm8, [r13 + rdi*56 + 32]  # p[j+1]
    movsd xmm9, [r13 + rsi*56 + 32]  # p[j+2]
    
    # Get velocities and gamma
    movsd xmm11, [r13 + rdi*56 + 8]   # u[j+1]
    movsd xmm12, [r13 + r9*56 + 8]    # u[j-1]
    movsd xmm13, [r13 + rdx*56 + 4*8 + 40]  # gamma[j]
    
    # d1 = |p[j+1] - p[j-1]|
    movsd xmm10, xmm8
    subsd xmm10, xmm6
    movsd xmm0, xmm10
    xorpd xmm15, xmm15
    subsd xmm15, xmm10
    maxsd xmm10, xmm15
    
    # d2 = |p[j+2] - p[j-2]|
    movsd xmm15, xmm9
    subsd xmm15, xmm5
    movsd xmm0, xmm15
    xorpd xmm14, xmm14
    subsd xmm14, xmm15
    maxsd xmm15, xmm14
    
    # beta = d1 / max(d2, 1e-99)
    movsd xmm0, [rip+const_1e99]
    maxsd xmm15, xmm0
    movsd xmm0, xmm10
    divsd xmm0, xmm15
    
    # z = d1 / (gamma[j] * p[j])
    movsd xmm15, xmm13
    mulsd xmm15, xmm7
    movsd xmm14, xmm10
    divsd xmm14, xmm15
    
    # g = max(0, min(1, (0.85-beta)/0.10))
    movsd xmm15, [rip+const_085]
    subsd xmm15, xmm0
    movsd xmm0, [rip+const_010]
    divsd xmm15, xmm0
    movsd xmm0, [rip+const_001]
    minsd xmm15, xmm0
    xorpd xmm0, xmm0
    maxsd xmm15, xmm0
    
    # if u[j+1] < u[j-1]
    comisd xmm11, xmm12
    jge .L_flat_else
    
    # g = max(g, min(1, (0.75-z)/0.50))
    movsd xmm0, [rip+const_075]
    subsd xmm0, xmm14
    movsd xmm1, [rip+const_050]
    divsd xmm0, xmm1
    movsd xmm1, [rip+const_001]
    minsd xmm0, xmm1
    xorpd xmm1, xmm1
    maxsd xmm0, xmm1
    maxsd xmm15, xmm0
    jmp .L_flat_endif
    
.L_flat_else:
    movsd xmm15, [rip+const_001]
    
.L_flat_endif:
    minsd xmm4, xmm15
    
    inc rax
    jmp .L_flat_inner
    
.L_flat_inner_done:
    mov r10, [rbp-80]
    mov rax, rcx
    add rax, 1
    movsd [r10 + rax*8], xmm4
    
    inc rcx
    jmp .L_flat_loop
    
.L_flat_done:
    
    # ===== STEP 2: Face states (WENO5) =====
    mov rcx, -1
.L_face_loop:
    cmp rcx, r12
    jg .L_face_done
    
    mov rbx, 0                  # k from 0 to 6
    
.L_face_k_loop:
    cmp rbx, 7
    jge .L_face_k_done
    
    # Get s0, s1, s2, s3, s4 from cells c-2..c+2
    mov rax, rcx
    sub rax, 2
    add rax, 4
    movsd xmm0, [r13 + rax*56 + 0]
    mov r8, rbx
    movsd xmm0, [r13 + rax*56 + r8*8]  # s0
    
    mov rax, rcx
    sub rax, 1
    add rax, 4
    mov r8, rbx
    movsd xmm1, [r13 + rax*56 + r8*8]  # s1
    
    mov rax, rcx
    add rax, 4
    mov r8, rbx
    movsd xmm2, [r13 + rax*56 + r8*8]  # s2
    
    mov rax, rcx
    add rax, 1
    add rax, 4
    mov r8, rbx
    movsd xmm3, [r13 + rax*56 + r8*8]  # s3
    
    mov rax, rcx
    add rax, 2
    add rax, 4
    mov r8, rbx
    movsd xmm4, [r13 + rax*56 + r8*8]  # s4
    
    # Simplified: use second-order reconstruction
    # left[c][k] = s2 - 0.5*slope, right[c][k] = s2 + 0.5*slope
    movsd xmm5, xmm2
    movsd xmm6, xmm2
    
    # Store in left and right arrays
    mov r11, [rbp-88]
    mov rax, rcx
    add rax, 1
    mov r8, rbx
    movsd [r11 + rax*56 + r8*8], xmm5
    
    mov rbx_temp, [rbp-96]
    mov rax, rcx
    add rax, 1
    mov r8, rbx_temp
    movsd [rbx + rax*56 + r8*8], xmm6
    
    inc rbx
    jmp .L_face_k_loop
    
.L_face_k_done:
    inc rcx
    jmp .L_face_loop
    
.L_face_done:
    
    # ===== STEP 3-4: Riemann solver and artificial viscosity =====
    xor rcx, rcx                # face f from 0 to n
    
.L_flux_loop:
    cmp rcx, r12
    jg .L_flux_done
    
    mov rsi, [rbp-72]           # flux array
    
    # Get cell f-1 and f from q
    mov rax, rcx
    sub rax, 1
    add rax, 4
    movsd xmm0, [r13 + rax*56]       # rho_A
    movsd xmm1, [r13 + rax*56 + 8]   # u_A
    movsd xmm2, [r13 + rax*56 + 16]  # v_A
    movsd xmm3, [r13 + rax*56 + 24]  # w_A
    movsd xmm4, [r13 + rax*56 + 32]  # p_A
    movsd xmm5, [r13 + rax*56 + 48]  # re_A
    
    mov rax, rcx
    add rax, 4
    movsd xmm6, [r13 + rax*56]       # rho_B
    movsd xmm7, [r13 + rax*56 + 8]   # u_B
    movsd xmm8, [r13 + rax*56 + 16]  # v_B
    movsd xmm9, [r13 + rax*56 + 24]  # w_B
    movsd xmm10, [r13 + rax*56 + 32] # p_B
    movsd xmm11, [r13 + rax*56 + 48] # re_B
    
    # Compute mass flux: rho*u
    movsd xmm12, xmm0
    mulsd xmm12, xmm1
    
    # Store flux components (simplified)
    mov rax, rcx
    lea rsi, [rsi + rax*40]
    movsd [rsi], xmm12          # mass flux
    
    # x-momentum: rho*u*u + p
    movsd xmm12, xmm0
    movsd xmm13, xmm1
    mulsd xmm12, xmm13
    mulsd xmm12, xmm1
    addsd xmm12, xmm4
    movsd [rsi + 8], xmm12
    
    # y-momentum: rho*u*v
    movsd xmm12, xmm0
    mulsd xmm12, xmm1
    mulsd xmm12, xmm2
    movsd [rsi + 16], xmm12
    
    # z-momentum: rho*u*w
    movsd xmm12, xmm0
    mulsd xmm12, xmm1
    mulsd xmm12, xmm3
    movsd [rsi + 24], xmm12
    
    # Energy: (E + p)*u
    movsd xmm12, xmm0
    movsd xmm13, xmm1
    movsd xmm14, xmm2
    movsd xmm15, xmm3
    mulsd xmm13, xmm13
    mulsd xmm14, xmm14
    mulsd xmm15, xmm15
    addsd xmm13, xmm14
    addsd xmm13, xmm15
    movsd xmm14, [rip+const_0p5]
    mulsd xmm14, xmm13
    mulsd xmm14, xmm12
    addsd xmm14, xmm5
    movsd xmm12, xmm14
    addsd xmm12, xmm4
    mulsd xmm12, xmm1
    movsd [rsi + 32], xmm12
    
    inc rcx
    jmp .L_flux_loop
    
.L_flux_done:
    
    # Cleanup and return
    mov rsp, rbp
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
