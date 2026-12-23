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

gemm:
    push rbp
    mov rbp, rsp
    
    # Save arguments to callee-saved registers
    mov r14, rdi      # r14 = ni
    mov r15, rsi      # r15 = nj
    mov r12, rdx      # r12 = nk
    movsd xmm0, [rcx]   # xmm0 = alpha (rcx holds pointer? No, rcx is double directly)
    
    # Wait, in System V ABI, doubles are passed in xmm registers, not general registers.
    # Let me reconsider the calling convention.
    # Actually, the function signature is:
    # void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
    # 
    # In System V AMD64 ABI:
    # Integer/pointer arguments are passed in: rdi, rsi, rdx, rcx, r8, r9
    # Floating point arguments are passed in: xmm0, xmm1, xmm2, ...
    # 
    # So the mapping should be:
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # xmm0 = alpha
    # xmm1 = beta
    # r8  = C
    # r9  = A
    # [rsp+8] = B (since we have 6 integer args and 2 float args, the 7th arg (B) goes on stack)
    
    # Let me redo this with the correct ABI understanding.
    
    pop rbp
    ret
    
    # The above was wrong. Let me restart with correct understanding.

    # Actually, looking at the previous code, it treated alpha and beta as if they were in general registers,
    # which is incorrect for System V ABI. Doubles are passed in SSE registers.
    
    # Let me write the correct version.

gemm:
    push rbp
    mov rbp, rsp
    
    # Setup local frame for A and B pointers (stack arguments)
    # Original rsp layout after push rbp:
    # [rbp+0] = old rbp
    # [rbp+8] = return address
    # [rbp+16] = B (7th argument)
    
    # Save arguments to callee-saved registers
    mov r14, rdi      # r14 = ni
    mov r15, rsi      # r15 = nj
    mov r12, rdx      # r12 = nk
    mov r13, r8       # r13 = C pointer
    mov r11, r9       # r11 = A pointer
    mov r10, [rbp+16] # r10 = B pointer
    
    # alpha is in xmm0, beta is in xmm1 - keep them as is for now
    # But we need to be careful: we'll be using xmm0 and xmm1 in loops, so let's save them
    
    # For now, we'll work with xmm0 = alpha, xmm1 = beta
    
    # Loop over i from 0 to ni-1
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
    mov rax, r12       # k = 0
    
.Lloop_k:
    cmp rax, r12
    jge .Lafter_k
    
    # Load A[i][k]: A + i*nk + k
    # A[i][k] at r11 + rcx*r12 + rax
    lea r8, [r11 + rcx*r12 + rax*8]
    movsd xmm3, [r8]
    
    # Load B[k][j]: B + k*nj + j
    # B[k][j] at r10 + rax*r15 + rdx
    lea r8, [r10 + rax*r15 + rdx*8]
    mulsd xmm3, [r8]
    
    # Accumulate
    addsd xmm2, xmm3
    
    inc rax
    jmp .Lloop_k
    
.Lafter_k:
    # dot = xmm2
    # C[i][j] = alpha * dot + beta * C[i][j]
    # C[i][j] at C + i*nj + j = r13 + rcx*r15 + rdx
    
    # Compute alpha * dot
    mulsd xmm2, xmm0   # xmm2 = alpha * dot
    
    # Load C[i][j]
    lea r8, [r13 + rcx*r15 + rdx*8]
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
