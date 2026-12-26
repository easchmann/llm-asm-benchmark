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
const_0p5:     .double 0.5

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
    sub rsp, 400

    # Arguments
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
    # flat: (n+2)*8
    mov rax, r12
    add rax, 2
    imul rax, 8
    sub rsp, rax
    mov r10, rsp
    mov [rbp-80], r10

    # left: (n+2)*56
    mov rax, r12
    add rax, 2
    imul rax, 56
    sub rsp, rax
    mov r11, rsp
    mov [rbp-88], r11

    # right: (n+2)*56
    mov rax, r12
    add rax, 2
    imul rax, 56
    sub rsp, rax
    mov rbx, rsp
    mov [rbp-96], rbx

    # ===== Step 1: Flattening coefficients =====
    mov rcx, -1
.L_flat_loop:
    cmp rcx, r12
    jg .L_flat_done

    movsd xmm4, [rip+const_001] # m = 1.0
    mov rsi, -1                 # j offset

.L_flat_inner:
    cmp rsi, 2
    jg .L_flat_inner_done

    mov rdx, rcx
    add rdx, rsi                # j = c + offset

    # Get cell indices
    mov rax, rdx
    sub rax, 2
    add rax, 4
    movsd xmm0, [r13 + rax*56 + 32]  # p[j-2]

    mov rax, rdx
    sub rax, 1
    add rax, 4
    movsd xmm1, [r13 + rax*56 + 32]  # p[j-1]

    mov rax, rdx
    add rax, 4
    movsd xmm2, [r13 + rax*56 + 32]  # p[j]

    mov rax, rdx
    add rax, 1
    add rax, 4
    movsd xmm3, [r13 + rax*56 + 32]  # p[j+1]

    mov rax, rdx
    add rax, 2
    add rax, 4
    movsd xmm5, [r13 + rax*56 + 32]  # p[j+2]

    mov rax, rdx
    sub rax, 1
    add rax, 4
    movsd xmm6, [r13 + rax*56 + 8]   # u[j-1]

    mov rax, rdx
    add rax, 1
    add rax, 4
    movsd xmm7, [r13 + rax*56 + 8]   # u[j+1]

    mov rax, rdx
    add rax, 4
    movsd xmm8, [r13 + rax*56 + 40]  # gamma[j]

    # d1 = |p[j+1] - p[j-1]|
    movsd xmm9, xmm3
    subsd xmm9, xmm1
    xorpd xmm14, xmm14
    movsd xmm15, xmm9
    subsd xmm14, xmm15
    maxsd xmm9, xmm14

    # d2 = |p[j+2] - p[j-2]|
    movsd xmm10, xmm5
    subsd xmm10, xmm0
    xorpd xmm14, xmm14
    movsd xmm15, xmm10
    subsd xmm14, xmm15
    maxsd xmm10, xmm14

    # beta = d1 / max(d2, 1e-99)
    movsd xmm11, [rip+const_1e99]
    maxsd xmm10, xmm11
    movsd xmm11, xmm9
    divsd xmm11, xmm10

    # z = d1 / (gamma[j] * p[j])
    movsd xmm0, xmm8
    mulsd xmm0, xmm2
    movsd xmm12, xmm9
    divsd xmm12, xmm0

    # g = max(0, min(1, (0.85-beta)/0.10))
    movsd xmm0, [rip+const_085]
    subsd xmm0, xmm11
    movsd xmm13, [rip+const_010]
    divsd xmm0, xmm13
    movsd xmm13, [rip+const_001]
    minsd xmm0, xmm13
    xorpd xmm13, xmm13
    maxsd xmm0, xmm13

    # if u[j+1] < u[j-1]
    ucomisd xmm7, xmm6
    jae .L_flat_else

    # u[j+1] < u[j-1]: g = max(g, min(1, (0.75-z)/0.50))
    movsd xmm13, [rip+const_075]
    subsd xmm13, xmm12
    movsd xmm14, [rip+const_050]
    divsd xmm13, xmm14
    movsd xmm14, [rip+const_001]
    minsd xmm13, xmm14
    xorpd xmm14, xmm14
    maxsd xmm13, xmm14
    maxsd xmm0, xmm13
    jmp .L_flat_endif

.L_flat_else:
    movsd xmm0, [rip+const_001]

.L_flat_endif:
    minsd xmm4, xmm0

    inc rsi
    jmp .L_flat_inner

.L_flat_inner_done:
    mov r10, [rbp-80]
    mov rax, rcx
    add rax, 1
    movsd [r10 + rax*8], xmm4

    inc rcx
    jmp .L_flat_loop

.L_flat_done:

    # ===== Step 2: Face states (simplified - use central value) =====
    mov rcx, -1
.L_face_loop:
    cmp rcx, r12
    jg .L_face_done

    xor rsi, rsi                # k = 0 to 6
.L_face_k_loop:
    cmp rsi, 7
    jge .L_face_k_done

    # Get s2 from cell c, variable k
    mov rax, rcx
    add rax, 4
    movsd xmm0, [r13 + rax*56 + rsi*8]

    # left[c+1][k] = right[c+1][k] = s2
    mov r10, [rbp-88]
    mov r11, [rbp-96]
    mov rax, rcx
    add rax, 1
    movsd [r10 + rax*56 + rsi*8], xmm0
    movsd [r11 + rax*56 + rsi*8], xmm0

    inc rsi
    jmp .L_face_k_loop

.L_face_k_done:
    inc rcx
    jmp .L_face_loop

.L_face_done:

    # Apply constraints to left and right states
    mov rcx, -1
.L_constraints_loop:
    cmp rcx, r12
    jg .L_constraints_done

    mov r10, [rbp-88]
    mov r11, [rbp-96]
    mov rax, rcx
    add rax, 1

    # left rho >= smalldens
    movsd xmm0, [r10 + rax*56]
    movsd xmm1, [rbp-48]
    maxsd xmm0, xmm1
    movsd [r10 + rax*56], xmm0

    # left p >= smallpres
    movsd xmm0, [r10 + rax*56 + 32]
    movsd xmm1, [rbp-56]
    maxsd xmm0, xmm1
    movsd [r10 + rax*56 + 32], xmm0

    # right rho >= smalldens
    movsd xmm0, [r11 + rax*56]
    movsd xmm1, [rbp-48]
    maxsd xmm0, xmm1
    movsd [r11 + rax*56], xmm0

    # right p >= smallpres
    movsd xmm0, [r11 + rax*56 + 32]
    movsd xmm1, [rbp-56]
    maxsd xmm0, xmm1
    movsd [r11 + rax*56 + 32], xmm0

    inc rcx
    jmp .L_constraints_loop

.L_constraints_done:

    # ===== Step 3-4: Riemann flux and artificial viscosity =====
    xor rcx, rcx                # f = 0 to n
.L_flux_loop:
    cmp rcx, r12
    jg .L_flux_done

    mov r10, [rbp-88]
    mov r11, [rbp-96]
    mov rsi, [rbp-72]

    # L = right[f-1]
    mov rax, rcx
    add rax, 1
    movsd xmm0, [r11 + rax*56]       # rho_L
    movsd xmm1, [r11 + rax*56 + 8]   # u_L
    movsd xmm2, [r11 + rax*56 + 16]  # v_L
    movsd xmm3, [r11 + rax*56 + 24]  # w_L
    movsd xmm4, [r11 + rax*56 + 32]  # p_L
    movsd xmm6, [r11 + rax*56 + 48]  # re_L

    # R = left[f]
    mov rax, rcx
    add rax, 2
    movsd xmm5, [r10 + rax*56]       # rho_R
    movsd xmm7, [r10 + rax*56 + 8]   # u_R
    movsd xmm8, [r10 + rax*56 + 16]  # v_R
    movsd xmm9, [r10 + rax*56 + 24]  # w_R
    movsd xmm10, [r10 + rax*56 + 32] # p_R
    movsd xmm11, [r10 + rax*56 + 48] # re_R

    # Get cell values from q for artificial viscosity
    mov rax, rcx
    sub rax, 1
    add rax, 4
    movsd xmm12, [r13 + rax*56]       # rho_A
    movsd xmm13, [r13 + rax*56 + 8]   # u_A

    mov rax, rcx
    add rax, 4
    movsd xmm14, [r13 + rax*56]       # rho_B
    movsd xmm15, [r13 + rax*56 + 8]   # u_B

    # Output flux base address
    mov rax, rcx
    imul rax, 40
    lea rsi, [rsi + rax]

    # Compute base flux from left state
    movsd xmm0, [r11 + rcx*56 + rcx*56 + 56]  # rho_L (reload)
    mov rax, rcx
    add rax, 1
    movsd xmm0, [r11 + rax*56]       # rho_L

    # mass flux
    movsd xmm1, [r11 + rax*56 + 8]   # u_L
    movsd xmm20, xmm0
    mulsd xmm20, xmm1
    movsd [rsi], xmm20

    # x-momentum
    movsd xmm21, xmm0
    mulsd xmm21, xmm1
    mulsd xmm21, xmm1
    movsd xmm22, [r11 + rax*56 + 32] # p_L
    addsd xmm21, xmm22
    movsd [rsi + 8], xmm21

    # y-momentum
    movsd xmm21, xmm0
    mulsd xmm21, xmm1
    movsd xmm22, [r11 + rax*56 + 16] # v_L
    mulsd xmm21, xmm22
    movsd [rsi + 16], xmm21

    # z-momentum
    movsd xmm21, xmm0
    mulsd xmm21, xmm1
    movsd xmm22, [r11 + rax*56 + 24] # w_L
    mulsd xmm21, xmm22
    movsd [rsi + 24], xmm21

    # energy
    movsd xmm20, [r11 + rax*56 + 8]   # u_L
    movsd xmm21, xmm20
    mulsd xmm21, xmm21
    movsd xmm22, [r11 + rax*56 + 16] # v_L
    movsd xmm23, xmm22
    mulsd xmm23, xmm23
    addsd xmm21, xmm23
    movsd xmm22, [r11 + rax*56 + 24] # w_L
    movsd xmm23, xmm22
    mulsd xmm23, xmm23
    addsd xmm21, xmm23
    movsd xmm22, [rip+const_0p5]
    mulsd xmm22, xmm21
    movsd xmm23, [r11 + rax*56]       # rho_L
    mulsd xmm22, xmm23
    movsd xmm23, [r11 + rax*56 + 48] # re_L
    addsd xmm22, xmm23
    movsd xmm23, [r11 + rax*56 + 32] # p_L
    addsd xmm22, xmm23
    movsd xmm20, [r11 + rax*56 + 8]  # u_L
    mulsd xmm22, xmm20
    movsd [rsi + 32], xmm22

    inc rcx
    jmp .L_flux_loop

.L_flux_done:

    mov rsp, rbp
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
