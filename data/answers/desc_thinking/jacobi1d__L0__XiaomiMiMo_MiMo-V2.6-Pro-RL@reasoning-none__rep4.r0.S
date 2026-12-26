    .text
    .globl jacobi1d
    .type jacobi1d, @function

jacobi1d:
    # Args:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    # Save tsteps in a callee-saved or stack, but let's use r12 (callee-saved) to be safe.
    push r12
    push r13
    
    mov r12, rdi # tsteps
    
    # Setup constant 3.0
    # 3.0 = 0x4008000000000000
    mov rax, 0x4008000000000000
    vmovq xmm15, rax
    vunpcklpd xmm15, xmm15, xmm15
    
    # Check inputs
    test r12, r12
    jle .Ldone
    cmp rsi, 3
    jl .Ldone
    
    # save pointers
    mov r10, rdx # A (will modify offset)
    mov r11, rcx # B (will modify offset)
    
    # Save n
    mov r13, rsi

.Ltime_loop:
    # Loop t from 1 to tsteps
    
    # --- Phase 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 ---
    
    # We process i from 1 to n-2.
    # Count = n-2.
    mov rcx, r13
    sub rcx, 2
    
    # pointers
    # rdi = &A[i] (initially &A[1])
    # rax = &B[i] (initially &B[1])
    
    lea rdi, [r10 + 8] # &A[1]
    lea rax, [r11 + 8] # &B[1]
    
    # Vector loop: process 2 elements per iter
    
    cmp rcx, 2
    jl .Lp1_tail
    
.Lp1_vec:
    # Load A[i-1], A[i] (xmm0, mem[rdi-8])
    vmovupd xmm0, [rdi - 8]
    # Load A[i], A[i+1] (xmm1, mem[rdi])
    vmovupd xmm1, [rdi]
    # Load A[i+1], A[i+2] (xmm2, mem[rdi+8])
    vmovupd xmm2, [rdi + 8]
    
    # Sum
    vaddpd xmm0, xmm0, xmm1
    vaddpd xmm0, xmm0, xmm2
    
    # Divide
    vdivpd xmm0, xmm0, xmm15
    
    # Store
    vmovupd [rax], xmm0
    
    add rdi, 16
    add rax, 16
    sub rcx, 2
    cmp rcx, 2
    jge .Lp1_vec
    
.Lp1_tail:
    test rcx, rcx
    jz .Lp1_end
    
.Lp1_scalar:
    vmovsd xmm0, [rdi - 8] # A[i-1]
    vmovsd xmm1, [rdi]     # A[i]
    vmovsd xmm2, [rdi + 8] # A[i+1]
    vaddsd xmm0, xmm0, xmm1
    vaddsd xmm0, xmm0, xmm2
    vdivsd xmm0, xmm0, xmm15
    vmovsd [rax], xmm0
    
    add rdi, 8
    add rax, 8
    dec rcx
    jnz .Lp1_scalar

.Lp1_end:
    # --- Phase 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 ---
    
    # Count = n-2
    mov rcx, r13
    sub rcx, 2
    
    # Reset pointers (Swap roles)
    # rdi = &B[i] (initially &B[1])
    # rax = &A[i] (initially &A[1])
    
    lea rdi, [r11 + 8] # &B[1]
    lea rax, [r10 + 8] # &A[1]
    
    cmp rcx, 2
    jl .Lp2_tail
    
.Lp2_vec:
    vmovupd xmm0, [rdi - 8]
    vmovupd xmm1, [rdi]
    vmovupd xmm2, [rdi + 8]
    
    vaddpd xmm0, xmm0, xmm1
    vaddpd xmm0, xmm0, xmm2
    
    vdivpd xmm0, xmm0, xmm15
    
    vmovupd [rax], xmm0
    
    add rdi, 16
    add rax, 16
    sub rcx, 2
    cmp rcx, 2
    jge .Lp2_vec
    
.Lp2_tail:
    test rcx, rcx
    jz .Ltime_end
    
.Lp2_scalar:
    vmovsd xmm0, [rdi - 8]
    vmovsd xmm1, [rdi]
    vmovsd xmm2, [rdi + 8]
    vaddsd xmm0, xmm0, xmm1
    vaddsd xmm0, xmm0, xmm2
    vdivsd xmm0, xmm0, xmm15
    vmovsd [rax], xmm0
    
    add rdi, 8
    add rax, 8
    dec rcx
    jnz .Lp2_scalar

.Ltime_end:
    dec r12
    jnz .Ltime_loop

.Ldone:
    pop r13
    pop r12
    ret
