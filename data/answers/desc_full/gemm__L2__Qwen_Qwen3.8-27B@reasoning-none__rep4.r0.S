.text
.globl gemm
.type gemm, @function

# System V x86-64 calling convention:
# rdi = ni
# rsi = nj
# rdx = nk
# rcx = alpha
# r8  = beta
# r9  = C
# [rsp+8] = A
# [rsp+16] = B

# We'll use a straightforward triple-loop implementation with scalar FMA.
# C[i][j] = alpha * sum(A[i][k] * B[k][j]) + beta * C[i][j]
#
# In row-major:
# A[i][k] at A + i*nk + k
# B[k][j] at B + k*nj + j
# C[i][j] at C + i*nj + j

# We'll save the incoming registers we need across the call.
# We need: ni, nj, nk, alpha, beta, C, A, B
# We'll use a frame to store A and B (pointer args) since they come from stack.

# Registers usage plan:
# rdi = ni (loop var i, or kept)
# rsi = nj (loop var j, or kept)
# rdx = nk (loop var k, or kept)
# Let's use a more careful allocation:
#
# We'll set up:
# r14 = ni
# r15 = nj  
# r12 = nk
# xmm0 = alpha
# xmm1 = beta
# rdi = C pointer (but we'll use rax for base computations)
# Let's reload from original registers.

# Actually, let's just save what we need in callee-saved registers.
# The arguments are in: rdi(ni), rsi(nj), rdx(nk), rcx(alpha), r8(beta), r9(C)
# A is at [rsp+8], B at [rsp+16] after we push rbp.

gemm:
    push rbp
    mov rbp, rsp
    
    # Save arguments to callee-saved registers
    mov r14, rdi      # r14 = ni
    mov r15, rsi      # r15 = nj
    mov r12, rdx      # r12 = nk
    movsd xmm0, rcx   # xmm0 = alpha
    movsd xmm1, r8    # xmm1 = beta
    
    # Get A and B from stack
    # At this point, rbp points to old frame. The original rsp (before push) had:
    # [rsp+0] = return address
    # [rsp+8] = A
    # [rsp+16] = B
    # But we pushed rbp, so current rsp = old_rsp - 8
    # So A is at [rbp+16], B at [rbp+24]
    # Wait: push rbp makes [rbp] = old_rbp, and the return address is at [rbp+8]
    # A was at original_rsp+8 = (rbp+8)+8 = rbp+16
    # B was at original_rsp+16 = rbp+24
    
    mov rax, [rbp+16]  # rax = A
    mov rbx, [rbp+24]  # rbx = B
    
    # r9 = C, keep it
    # Let's save C in a callee-saved reg
    mov r13, r9        # r13 = C
    
    # Loop over i from 0 to ni-1
    # We'll use a counter in rcx
    mov rcx, r14       # i = 0
.Lloop_i:
    cmp rcx, r14
    jge .Ldone_i
    
    # For each i, loop over j from 0 to nj-1
    mov rdx, r15       # j = 0
.Lloop_j:
    cmp rdx, r15
    jge .Lnext_i
    
    # Initialize dot product accumulator
    xorpd xmm2         # dot = 0.0
    
    # For each k from 0 to nk-1
    mov r11, r12       # k = 0
.Lloop_k:
    cmp r11, r12
    jge .Lafter_k
    
    # Load A[i][k]: A + i*nk + k
    # A[i][k] at rax + rcx*r12 + r11
    lea r8, [rax + rcx*r12 + r11]
    movsd xmm3, [r8]
    
    # Load B[k][j]: B + k*nj + j
    # B[k][j] at rbx + r11*r15 + rdx
    lea r8, [rbx + r11*r15 + rdx]
    mulsd xmm3, [r8]
    
    # Accumulate
    addsd xmm2, xmm3
    
    inc r11
    jmp .Lloop_k
    
.Lafter_k:
    # dot = xmm2
    # C[i][j] = alpha * dot + beta * C[i][j]
    # C[i][j] at C + i*nj + j = r13 + rcx*r15 + rdx
    
    # Compute alpha * dot
    mulsd xmm2, xmm0   # xmm2 = alpha * dot
    
    # Load C[i][j]
    lea r8, [r13 + rcx*r15 + rdx]
    movsd xmm3, [r8]
    
    # beta * C[i][j]
    mulsd xmm3, xmm1   # xmm3 = beta * C[i][j]
    
    # Sum
    addsd xmm2, xmm3   # xmm2 = alpha*dot + beta*C[i][j]
    
    # Store back to C[i][j]
    movsd [r8], xmm2
    
    inc rdx
    jmp .Lloop_j

.Lnext_i:
    inc rcx
    jmp .Lloop_i

.Ldone_i:
    pop rbp
    ret

.size gemm, .-gemm
