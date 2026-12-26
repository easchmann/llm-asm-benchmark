.globl ni_faceflux
.text

ni_faceflux:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 3072
    
    mov r12, rdi            # n
    mov r13, rsi            # q
    mov r14, rdx            # shock  
    mov [rbp-40], rcx       # hybrid
    movsd [rbp-8], xmm0     # tiny
    movsd [rbp-16], xmm1    # smalldens
    movsd [rbp-24], xmm2    # smallpres
    movsd [rbp-32], xmm3    # cvisc
    mov r15, r9             # flux
    
    # Initialize flux array to zero
    mov rax, r12
    add rax, 1
    imul rax, 5
    xor rcx, rcx
    xorpd xmm0, xmm0
    
.zero_flux:
    cmp rcx, rax
    jge .zero_done
    movsd [r15 + rcx*8], xmm0
    inc rcx
    jmp .zero_flux
    
.zero_done:
    # Main loop through faces: f = 0 to n
    xor r9, r9              # f
    
.face_loop:
    cmp r9, r12
    jg .face_done
    
    # Get indices for cells f-1 and f in q array
    mov rax, r9             # f
    add rax, 2              # cell f-1 + 3 (offset)
    imul rax, 7             # 7 values per cell
    
    mov rbx, r9
    add rbx, 3              # cell f + 3
    imul rbx, 7
    
    # Load left state (from cell f-1)
    movsd xmm4, [r13 + rax*8]      # rho_L
    movsd xmm5, [r13 + rax*8 + 8]  # u_L
    movsd xmm6, [r13 + rax*8 + 16] # v_L
    movsd xmm7, [r13 + rax*8 + 24] # w_L
    movsd xmm8, [r13 + rax*8 + 32] # p_L
    
    # Load right state (from cell f)
    movsd xmm9, [r13 + rbx*8]       # rho_R
    movsd xmm10, [r13 + rbx*8 + 8]  # u_R
    movsd xmm11, [r13 + rbx*8 + 16] # v_R
    movsd xmm12, [r13 + rbx*8 + 24] # w_R
    movsd xmm13, [r13 + rbx*8 + 32] # p_R
    
    # Check for tiny values
    movsd xmm0, [rbp-8]     # tiny
    movsd xmm1, xmm4
    minsd xmm1, xmm9
    minsd xmm1, xmm8
    minsd xmm1, xmm13
    ucomisd xmm1, xmm0
    jb .tiny_flux           # if min < tiny, use zero flux
    
    # Compute sound speeds
    movsd xmm2, [r13 + rax*8 + 40] # gamma_L
    movsd xmm3, [r13 + rbx*8 + 40] # gamma_R
    
    movsd xmm14, xmm2
    mulsd xmm14, xmm8
    divsd xmm14, xmm4
    sqrtsd xmm14, xmm14    # c_L
    
    movsd xmm15, xmm3
    mulsd xmm15, xmm13
    divsd xmm15, xmm9
    sqrtsd xmm15, xmm15    # c_R
    
    # Compute wave speeds
    movsd xmm0, xmm5
    subsd xmm0, xmm14
    movsd xmm1, xmm10
    subsd xmm1, xmm15
    minsd xmm0, xmm1       # SL
    
    movsd xmm1, xmm5
    addsd xmm1, xmm14
    movsd xmm2, xmm10
    addsd xmm2, xmm15
    maxsd xmm1, xmm2       # SR
    
    # Simple Roe/HLL flux
    movsd xmm3, xmm5       # Average velocity
    addsd xmm3, xmm10
    mulsd xmm3, [.const_05]
    
    # Mass flux = 0.5*(rho_L*u_L + rho_R*u_R)
    movsd xmm4_copy, xmm4
    mulsd xmm4_copy, xmm5
    movsd xmm9_copy, xmm9
    mulsd xmm9_copy, xmm10
    addsd xmm4_copy, xmm9_copy
    mulsd xmm4_copy, [.const_05]
    
    # Store flux components at face
    mov rax, r9
    imul rax, 5
    movsd [r15 + rax*8], xmm4_copy
    
    inc r9
    jmp .face_loop
    
.tiny_flux:
    # Zero flux for this face
    mov rax, r9
    imul rax, 5
    xorpd xmm0, xmm0
    movsd [r15 + rax*8], xmm0
    movsd [r15 + rax*8 + 8], xmm0
    movsd [r15 + rax*8 + 16], xmm0
    movsd [r15 + rax*8 + 24], xmm0
    movsd [r15 + rax*8 + 32], xmm0
    inc r9
    jmp .face_loop
    
.face_done:
    add rsp, 3072
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.const_05: .double 0.5
