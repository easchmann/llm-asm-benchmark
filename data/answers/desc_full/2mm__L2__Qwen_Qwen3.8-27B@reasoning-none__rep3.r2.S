.text
.globl mm2
.type mm2, @function

mm2:
    push rbp
    push r15
    push r14
    push r13
    push r12
    push rbx
    push r10

    # Save incoming arguments
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # r8 = tmp, r9 = A, r10 = B, r11 = C, [rsp+8] = D

    movq %rdi, %r12      # ni
    movq %rsi, %r13      # nj
    movq %rdx, %r14      # nk
    movq %rcx, %r15      # nl

    # Save pointers to callee-saved or stack
    # rbx = tmp (from r8)
    movq %r8, %rbx       # tmp
    
    # After 7 pushes:
    # rsp points to saved r10
    # saved r10 at rsp
    # saved rbx at rsp+8
    # saved r12 at rsp+16
    # saved r13 at rsp+24
    # saved r14 at rsp+32
    # saved r15 at rsp+40
    # saved rbp at rsp+48
    # D at rsp+64 (original rsp+8)
    
    # We need to save A (r9), B (r10), C (r11) 
    # r10 is already pushed, so we can't use it freely.
    # Let's save A, B, C, D to stack slots above the pushes.
    # Current rsp is 56 bytes below original rsp.
    # Original rsp = current rsp + 56.
    # D was at original rsp + 8 = current rsp + 64.
    
    # Let's allocate some space for saving registers and constants.
    # We'll use the red zone? No, let's just be safe and use stack.
    # We have already pushed 7 registers.
    # Let's save A, B, C to stack at fixed offsets.
    # We can use the space at current rsp - 16, rsp - 24, etc. 
    # But we didn't allocate it. Let's just use the area where we pushed.
    # Actually, we can just reload from the stack slots if we saved them.
    # But we didn't save A, B, C yet.
    
    # Let's save A (r9), B (r10), C (r11) to the stack area we are about to use?
    # No, let's just use rax, rcx, rdx, rsi, rdi for loops and indexing.
    # We need to keep A, B, C, D pointers available.
    
    # Let's save A, B, C, D, alpha, beta to the stack at offsets from current rsp.
    # Current rsp is 56 bytes below entry rsp.
    # Let's subtract 128 bytes to get a clean area.
    subq $128, %rsp
    
    # Save pointers
    movq %r9, 0(%rsp)    # A
    movq %r10, 8(%rsp)   # B
    movq %r11, 16(%rsp)  # C
    movq 120(%rsp), 24(%rsp) # D (entry rsp + 8 = current rsp + 128 + 8? No.)
    # Entry rsp = current rsp + 128 + 56? No.
    # We pushed 7 regs (56 bytes).
    # Then subq $128.
    # So entry rsp = current rsp + 128 + 56 = current rsp + 184.
    # D was at entry rsp + 8 = current rsp + 192.
    movq 192(%rsp), 24(%rsp)  # D
    
    # Save alpha and beta
    movsd %xmm0, 32(%rsp)  # alpha
    movsd %xmm1, 40(%rsp)  # beta
    
    # Now:
    # r12 = ni
    # r13 = nj
    # r14 = nk
    # r15 = nl
    # rbx = tmp
    # A at 0(%rsp)
    # B at 8(%rsp)
    # C at 16(%rsp)
    # D at 24(%rsp)
    # alpha at 32(%rsp)
    # beta at 40(%rsp)

    # Phase 1: tmp = A * B
    # tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    
    movsd 32(%rsp), %xmm2  # alpha
    
    xorq %rcx, %rcx
.L1i:
    # i = rcx
    # Base for tmp[i][0]
    movq %rcx, %rax
    imulq %r13, %rax        # rax = i * nj
    salq $3, %rax           # rax = i * nj * 8
    leaq (%rbx,%rax), %r11  # r11 = &tmp[i][0]
    
    # Base for A[i][0]
    movq %rcx, %rax
    imulq %r14, %rax        # rax = i * nk
    salq $3, %rax           # rax = i * nk * 8
    movq 0(%rsp), %r10      # r10 = A
    leaq (%r10,%rax), %r10  # r10 = &A[i][0]
    
    # For each j in 0..nj-1
    xorq %rdx, %rdx
.L1j:
    # Compute tmp[i][j]
    xorpd %xmm4, %xmm4
    # k from 0 to nk-1
    xorq %r8, %r8
.L1k:
    # Load A[i][k]
    movsd (%r10,%r8,8), %xmm5  # xmm5 = A[i][k]
    
    # Load B[k][j]
    movq 8(%rsp), %r9       # r9 = B
    movq %r8, %rax
    imulq %r13, %rax        # rax = k * nj
    addq %rdx, %rax         # rax = k * nj + j
    salq $3, %rax           # rax = (k * nj + j) * 8
    movsd (%r9,%rax), %xmm6 # xmm6 = B[k][j]
    
    # Multiply and accumulate
    mulsd %xmm6, %xmm5      # xmm5 = A[i][k] * B[k][j]
    addsd %xmm5, %xmm4      # xmm4 += A[i][k] * B[k][j]
    
    incq %r8
    cmpq %r14, %r8
    jne .L1k
    
    # Store alpha * sum to tmp[i][j]
    mulsd %xmm2, %xmm4      # xmm4 = alpha * sum
    movsd %xmm4, (%r11,%rdx,8)  # tmp[i][j] = alpha * sum
    
    incq %rdx
    cmpq %r13, %rdx
    jne .L1j
    
    incq %rcx
    cmpq %r12, %rcx
    jne .L1i
    
    # Phase 2: D = tmp * C + beta * D
    # D[i][l] = sum_j tmp[i][j] * C[j][l] + beta * D[i][l]
    
    movsd 40(%rsp), %xmm3   # beta
    
    xorq %rcx, %rcx
.L2i:
    # i = rcx
    # Base for tmp[i][0]
    movq %rcx, %rax
    imulq %r13, %rax        # rax = i * nj
    salq $3, %rax           # rax = i * nj * 8
    leaq (%rbx,%rax), %r11  # r11 = &tmp[i][0]
    
    # Base for D[i][0]
    movq 24(%rsp), %r9      # r9 = D
    movq %rcx, %rax
    imulq %r15, %rax        # rax = i * nl
    salq $3, %rax           # rax = i * nl * 8
    leaq (%r9,%rax), %r9    # r9 = &D[i][0]
    
    # For each l in 0..nl-1
    xorq %rdx, %rdx
.L2l:
    # Compute sum_j tmp[i][j] * C[j][l]
    xorpd %xmm4, %xmm4
    xorq %r8, %r8
.L2j:
    # Load tmp[i][j]
    movsd (%r11,%r8,8), %xmm5  # xmm5 = tmp[i][j]
    
    # Load C[j][l]
    movq 16(%rsp), %r10     # r10 = C
    movq %r8, %rax
    imulq %r15, %rax        # rax = j * nl
    addq %rdx, %rax         # rax = j * nl + l
    salq $3, %rax           # rax = (j * nl + l) * 8
    movsd (%r10,%rax), %xmm6 # xmm6 = C[j][l]
    
    # Multiply and accumulate
    mulsd %xmm6, %xmm5      # xmm5 = tmp[i][j] * C[j][l]
    addsd %xmm5, %xmm4      # xmm4 += tmp[i][j] * C[j][l]
    
    incq %r8
    cmpq %r13, %r8
    jne .L2j
    
    # Load old D[i][l]
    movsd (%r9,%rdx,8), %xmm6  # xmm6 = D[i][l]
    mulsd %xmm3, %xmm6          # xmm6 = beta * D[i][l]
    addsd %xmm4, %xmm6          # xmm6 = sum_j tmp[i][j]*C[j][l] + beta*D[i][l]
    movsd %xmm6, (%r9,%rdx,8)  # D[i][l] = ...
    
    incq %rdx
    cmpq %r15, %rdx
    jne .L2l
    
    incq %rcx
    cmpq %r12, %rcx
    jne .L2i

    addq $128, %rsp
    pop r10
    pop rbx
    pop r12
    pop r13
    pop r14
    pop r15
    pop rbp
    ret

.size mm2, .-mm2
