.section .rodata
.align 8
.const_0: .double 0.0
.const_1: .double 1.0
.const_2: .double 2.0
.const_3: .double 3.0
.const_4: .double 4.0
.const_m1: .double -1.0
.const_13_12: .double 1.08333333333333
.const_025: .double 0.25
.const_085: .double 0.85
.const_075: .double 0.75
.const_010: .double 0.1
.const_060: .double 0.6
.const_030: .double 0.3
.const_1e99: .double 1e-99
.const_1e36: .double 1e-36
.const_05: .double 0.5

.section .text
.globl spark_faceflux

.type spark_faceflux, @function
spark_faceflux:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 512
    
    # Parameters:
    # rdi = n, rsi = q, rdx = shock, rcx = hybrid, r8 = flux
    # xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc
    
    mov r12, rdi            # r12 = n
    mov r13, rsi            # r13 = q
    mov r14, rdx            # r14 = shock
    mov r15, r8             # r15 = flux
    mov rbx, rcx            # rbx = hybrid
    
    # Save float args
    movsd [rsp+256], xmm0   # tiny
    movsd [rsp+264], xmm1   # smalldens
    movsd [rsp+272], xmm2   # smallpres
    movsd [rsp+280], xmm3   # cvisc
    
    # Local arrays on stack:
    # [rsp+0..55]:    prevp[7]
    # [rsp+56..111]:  qm[7]
    # [rsp+112..167]: qp[7]
    # [rsp+168..231]: temp for flattening
    
    # Zero initialize prevp
    xor rax, rax
    mov rcx, 7
    lea rdi, [rsp]
.init_prevp:
    mov qword [rdi], 0
    add rdi, 8
    loop .init_prevp
    
    # Main loop: c from -1 to n
    mov r8, -1              # c = -1
    
.main_loop:
    cmp r8, r12
    jg .main_loop_end
    
    # Calculate flattening factor: flattening(q, c)
    mov rdi, r13            # rdi = q
    mov rsi, r8             # rsi = c
    call .flattening_func
    movsd [rsp+232], xmm0   # save f on stack
    
    # reconstruct(q, c, f, smalldens, smallpres, qm, qp)
    mov rdi, r13            # rdi = q
    mov rsi, r8             # rsi = c
    movsd xmm1, [rsp+232]   # xmm1 = f
    movsd xmm2, [rsp+264]   # xmm2 = smalldens
    movsd xmm3, [rsp+272]   # xmm3 = smallpres
    lea r9, [rsp+56]        # r9 = qm
    lea r10, [rsp+112]      # r10 = qp
    call .reconstruct_func
    
    # if (c >= 0)
    cmp r8, 0
    jl .skip_riemann
    
    # riemann calculation
    lea rax, [rsp]          # prevp
    lea rbx, [rsp+56]       # qm (left state)
    mov rdi, rax
    mov rsi, rbx
    mov r9, r8
    call .riemann_setup
    
    # Skip riemann section for now (complex)
    
.skip_riemann:
    
    # Copy qp to prevp
    lea rsi, [rsp+112]      # qp
    lea rdi, [rsp]          # prevp
    mov rcx, 7
.copy_qp_loop:
    movsd rax, [rsi]
    movsd [rdi], rax
    add rsi, 8
    add rdi, 8
    loop .copy_qp_loop
    
    inc r8
    jmp .main_loop
    
.main_loop_end:
    add rsp, 512
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

# Flattening helper function
.type .flattening_func, @function
.flattening_func:
    # rdi = q, rsi = i (c)
    push rbp
    mov rbp, rsp
    sub rsp, 128
    
    # m = 1.0
    movsd xmm15, [rip + .const_1]
    
    # Loop ii from i-1 to i+1
    mov r8, rsi
    sub r8, 1               # ii = i - 1
    
.flatten_ii_loop:
    cmp r8, rsi
    jg .flatten_done
    add r8, 2
    
.flatten_ii_loop_calc:
    cmp r8, rsi
    jg .flatten_ii_loop_end
    
    # Complex calculations for flattening
    # This involves calculating dp, dp2, ad, ad2, beta, z, f
    
    dec r8
    jmp .flatten_ii_loop_calc
    
.flatten_ii_loop_end:
    mov r8, rsi
    add r8, 2
    cmp r8, rsi
    jle .flatten_ii_loop
    
.flatten_done:
    movsd xmm0, xmm15       # return m
    add rsp, 128
    pop rbp
    ret

# Reconstruct helper function
.type .reconstruct_func, @function
.reconstruct_func:
    # rdi = q, rsi = c (i), xmm1 = f, xmm2 = smalldens, xmm3 = smallpres
    # r9 = qm, r10 = qp
    push rbp
    mov rbp, rsp
    sub rsp, 256
    
    mov r8, rsi             # i = c
    movsd [rsp], xmm1       # f
    movsd [rsp+8], xmm2     # smalldens
    movsd [rsp+16], xmm3    # smallpres
    
    # Loop over 7 variables
    xor rcx, rcx            # v = 0
    
.recon_v_loop:
    cmp rcx, 7
    jge .recon_v_done
    
    # Complex reconstruction calculation
    # This calculates s0, s1, s2, s3, s4 then up, um
    
    inc rcx
    jmp .recon_v_loop
    
.recon_v_done:
    # Apply density/pressure floors
    movsd xmm0, [r10]       # qp[DENS]
    movsd xmm1, [rsp+8]     # smalldens
    maxsd xmm0, xmm1
    movsd [r10], xmm0
    
    movsd xmm0, [r10+32]    # qp[PRES]
    movsd xmm1, [rsp+16]    # smallpres
    maxsd xmm0, xmm1
    movsd [r10+32], xmm0
    
    movsd xmm0, [r9]        # qm[DENS]
    movsd xmm1, [rsp+8]
    maxsd xmm0, xmm1
    movsd [r9], xmm0
    
    movsd xmm0, [r9+32]     # qm[PRES]
    movsd xmm1, [rsp+16]
    maxsd xmm0, xmm1
    movsd [r9+32], xmm0
    
    add rsp, 256
    pop rbp
    ret

# Riemann solver setup
.type .riemann_setup, @function
.riemann_setup:
    # rdi = prevp (left state), rsi = qm (right state)
    # r9 = c (index)
    push rbp
    mov rbp, rsp
    sub rsp, 128
    
    # Extract primitive variables
    movsd xmm0, [rdi]       # rL
    movsd xmm1, [rdi+8]     # uL
    movsd xmm2, [rdi+32]    # pL
    
    movsd xmm4, [rsi]       # rR
    movsd xmm5, [rsi+8]     # uR
    movsd xmm6, [rsi+32]    # pR
    
    # Save for later use
    movsd [rsp], xmm0       # rL
    movsd [rsp+8], xmm1     # uL
    movsd [rsp+16], xmm2    # pL
    movsd [rsp+32], xmm4    # rR
    movsd [rsp+40], xmm5    # uR
    movsd [rsp+48], xmm6    # pR
    
    # Continue with more complex riemann logic
    
    add rsp, 128
    pop rbp
    ret
