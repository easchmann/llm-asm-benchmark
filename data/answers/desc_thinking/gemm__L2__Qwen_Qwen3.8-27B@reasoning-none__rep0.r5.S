    .text
    .globl gemm
    .p2align 4

# void gemm(long ni, long nj, long nk, double alpha, double beta, 
#           double *C, const double *A, const double *B)
#
# System V calling convention:
# %rdi = ni
# %rsi = nj
# %rdx = nk
# %xmm0 = alpha
# %xmm1 = beta
# %rcx = C
# %r8  = A
# %r9  = B

gemm:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save XMM0-XMM5 (callee-saved)
    movapd  %xmm0, -16(%rsp)
    movapd  %xmm1, -32(%rsp)
    movapd  %xmm2, -48(%rsp)
    movapd  %xmm3, -64(%rsp)
    movapd  %xmm4, -80(%rsp)
    movapd  %xmm5, -96(%rsp)

    # Save arguments to callee-saved registers
    movq    %rdi, %r12      # r12 = ni
    movq    %rsi, %r13      # r13 = nj
    movq    %rdx, %r14      # r14 = nk
    movq    %rcx, %r15      # r15 = C
    movq    %r8,  %rbx      # rbx = A
    movq    %r9,  %r10      # r10 = B (using r10 as a temp, but r10 is callee-saved on Linux? No, r10-r11 are caller-saved)
    # Actually r10 and r11 are caller-saved, so we can use them freely.
    # But let's be careful. Let me use r11 for B pointer too.
    movq    %r9, %r11       # r11 = B
    movapd  %xmm0, %xmm6    # xmm6 = alpha
    movapd  %xmm1, %xmm7    # xmm7 = beta

    xorq    %rax, %rax      # i = 0

.Lloop_i:
    cmpq    %r12, %rax
    jge     .Lend_i

    # Compute A row pointer: &A[i*nk]
    movq    %rax, %r8
    imulq   %r14, %r8
    leaq    (%rbx, %r8, 8), %r8       # r8 = &A[i*nk]

    # Compute C row pointer: &C[i*nj]
    movq    %rax, %r9
    imulq   %r13, %r9
    leaq    (%r15, %r9, 8), %r9       # r9 = &C[i*nj]

    xorq    %rsi, %rsi      # j = 0

.Lloop_j:
    cmpq    %r13, %rsi
    jge     .Lend_j

    # Initialize accumulator
    xorpd   %xmm10, %xmm10   # xmm10 = 0.0

    # Set up pointers for inner loop over k
    # A[i][k] starts at r8, step 8
    # B[k][j] starts at B + j*8, step nj*8
    movq    %r8, %r10        # r10 = &A[i][0]
    
    # B[0][j] = B + j*8
    movq    %rsi, %r11
    sallq   $3, %r11
    leaq    (%r11, %r9, 0), %r11  # Wait, r9 is C row, not B. Let me fix.
    # B pointer for j: B + j*8
    movq    %rsi, %r11
    sallq   $3, %r11
    leaq    (%r11, %r11, 0), %r11  # This is wrong. Let me redo.
    
    # Let me use a temporary to compute B + j*8
    # r11 currently holds B (the base pointer). We need B + j*8.
    # But we just overwrote r11. Let me save B base first.
    
    # Actually, let me restructure. Let me save B base in a register.
    # Let's use r14 for B base? No, r14 = nk.
    # Let me use a different approach. I'll compute the B column base each j iteration.

    # Let me restart the j-loop setup more carefully.

.Lloop_j:
    cmpq    %r13, %rsi
    jge     .Lend_j

    # Initialize accumulator
    xorpd   %xmm10, %xmm10   # xmm10 = 0.0

    # A[i][k] pointer starts at r8 (which is &A[i*nk])
    movq    %r8, %r10        # r10 = &A[i][0]

    # B[k][j] pointer starts at B + j*8
    # We need B base. Let me reload it.
    movq    %r9, %r11        # r11 was B? No, r9 is C row. Let me use a different approach.
    
    # I think I'm getting confused. Let me save B base in r11 at the start.
    
    # Let me redo the whole thing with cleaner register usage.
    # r12 = ni
    # r13 = nj  
    # r14 = nk
    # r15 = C
    # rbx = A
    # r11 = B (saved at start)
    
    # But I already moved r9 to r11 earlier. Let me check: 
    # movq %r9, %r11 was done, so r11 = B. Good.
    
    # B[0][j] = B + j*8 = r11 + j*8
    movq    %rsi, %r10
    sallq   $3, %r10
    leaq    (%r11, %r10, 1), %r10    # r10 = B + j*8

    # Precompute stride for B: nj*8 bytes
    movq    %r13, %r9
    sallq   $3, %r9         # r9 = nj * 8

    # A pointer is at r8 (&A[i*nk]), but we need to use a separate register for A in k loop
    movq    %r8, %r10       # Wait, I just overwrote r10. Let me use r10 for A and compute B base differently.
    
    # OK let me use:
    # r10 = A[i][k] pointer (starts at &A[i*nk])
    # r9  = B[k][j] pointer (starts at B + j*8), steps by nj*8
    
    movq    %r8, %r10       # r10 = &A[i][0]
    
    # B base for j: 
    movq    %rsi, %r9
    sallq   $3, %r9
    leaq    (%r11, %r9, 1), %r9    # r9 = B + j*8
    
    # B stride: nj * 8
    movq    %r13, %r8
    sallq   $3, %r8         # r8 = nj * 8  (we no longer need A row base, so reuse r8)
    
    xorq    %rax, %rax      # k = 0

.Lloop_k:
    cmpq    %r14, %rax
    jge     .Lend_k

    # Load A[i][k]
    movsd   (%r10), %xmm11

    # Load B[k][j]
    movsd   (%r9), %xmm12

    # Multiply and accumulate
    mulsd   %xmm12, %xmm11
    addsd   %xmm11, %xmm10    # Wait, r10 is an address. We can't use it as xmm10.
    
    # I made a mistake: r10 is a GPR, xmm10 is an XMM register. They are different!
    # addsd %xmm11, %xmm10 is correct.
    addsd   %xmm11, %xmm10

    # Advance pointers
    addq    $8, %r10
    addq    %r8, %r9

    # Increment k
    incq    %rax
    jmp     .Lloop_k

.Lend_k:
    # C[i][j] = alpha * acc + beta * C[i][j]
    # Load current C[i][j]
    # C row is at r15 + i*nj. We need to recompute or have saved it.
    # Let me compute C[i][j] address.
    movq    %rax, %rcx      # Use rax as temp (it holds k count, but we're done with it)
    # Wait, rax = nk now. Let me use a different register.
    
    # Let me save the C row base when we enter the j loop.
    # Actually, let me just recompute it.
    
    # C[i][j] = C + (i*nj + j)*8
    # We have i in rax? No, rax was used for k. 
    # The i value is in the outer loop. Let me save i.
    
    # I think the cleanest approach is to save i in a register before the j loop.
    
    # Let me restructure: save i in r11? No, r11 = B.
    # Let me use r10 for i? No, r10 is used in k loop.
    
    # OK, let me save i in a new register. I'll push/pop or use a memory location.
    # Actually, since rax is the i counter in the outer loop, and we overwrite it in the k loop,
    # let me save i in r11 temporarily? No, r11 = B.
    
    # Let me use the stack to save i, or better, let me restructure to not lose i.
    
    # Alternative: Let me save the C row pointer (r9 in the original plan) and keep i in rax by not overwriting it.
    # I'll use a different register for k. Let me use rdx for k.
    
    # Let me rewrite the whole j loop with rdx as k counter.

.Lloop_j:
    cmpq    %r13, %rsi
    jge     .Lend_j

    # Initialize accumulator
    xorpd   %xmm10, %xmm10   # xmm10 = 0.0

    # A[i][k] pointer
    movq    %r8, %r10        # r10 = &A[i][0]

    # B[k][j] pointer: B + j*8
    movq    %rsi, %rdx
    sallq   $3, %rdx
    leaq    (%r11, %rdx, 1), %rdx    # rdx = B + j*8

    # B stride: nj * 8
    movq    %r13, %r9
    sallq   $3, %r9         # r9 = nj * 8

    xorq    %rax, %rax      # k = 0

.Lloop_k:
    cmpq    %r14, %rax
    jge     .Lend_k

    # Load A[i][k]
    movsd   (%r10), %xmm11

    # Load B[k][j]
    movsd   (%rdx), %xmm12

    # Multiply and accumulate
    mulsd   %xmm12, %xmm11
    addsd   %xmm11, %xmm10

    # Advance pointers
    addq    $8, %r10
    addq    %r9, %rdx

    # Increment k
    incq    %rax
    jmp     .Lloop_k

.Lend_k:
    # C[i][j] = alpha * acc + beta * C[i][j]
    # Load current C[i][j]
    # C row base: we need to compute it. C + i*nj + j
    # Let me save the C row base when entering the j loop.
    
    # Actually, let me just recompute. We have i in... wait, where is i?
    # i is in rax from the outer loop, but we used rax as k counter.
    # Let me save i in a register at the start of the j loop.
    
    # Let me save i in r11? No, r11 = B.
    # Let me use rcx to save i.
    
    # I'll restructure: at the start of the j loop, save i in rcx.

.Lloop_j:
    cmpq    %r13, %rsi
    jge     .Lend_j

    # Save i in rcx
    # But where is i? i is the outer loop counter. Let me use a different approach.
    # Let me move i from rax to a register before the j loop.
    
    # Actually, the outer loop uses rax as i. Before the j loop, let me save i.
    # But I don't have a free register. Let me push i onto the stack.
    
    # Or, let me restructure the outer loop to not use rax, and use a different register for i.
    
    # This is getting complicated. Let me just push i onto the stack for each j iteration.

    pushq   %rax            # save i

    # Initialize accumulator
    xorpd   %xmm10, %xmm10   # xmm10 = 0.0

    # A[i][k] pointer
    movq    %r8, %r10        # r10 = &A[i][0]

    # B[k][j] pointer: B + j*8
    movq    %rsi, %rdx
    sallq   $3, %rdx
    leaq    (%r11, %rdx, 1), %rdx    # rdx = B + j*8

    # B stride: nj * 8
    movq    %r13, %r9
    sallq   $3, %r9         # r9 = nj * 8

    xorq    %rax, %rax      # k = 0

.Lloop_k:
    cmpq    %r14, %rax
    jge     .Lend_k

    # Load A[i][k]
    movsd   (%r10), %xmm11

    # Load B[k][j]
    movsd   (%rdx), %xmm12

    # Multiply and accumulate
    mulsd   %xmm12, %xmm11
    addsd   %xmm11, %xmm10

    # Advance pointers
    addq    $8, %r10
    addq    %r9, %rdx

    # Increment k
    incq    %rax
    jmp     .Lloop_k

.Lend_k:
    # C[i][j] = alpha * acc + beta * C[i][j]
    # Load current C[i][j]
    # C row base: C + i*nj + j
    # i is on the stack
    popq    %rax            # restore i

    # Compute C[i][j] address
    movq    %rax, %rdx
    imulq   %r13, %rdx
    addq    %rsi, %rdx
    sallq   $3, %rdx
    leaq    (%r15, %rdx, 1), %rdx    # rdx = &C[i][j]

    # Load C[i][j]
    movsd   (%rdx), %xmm11

    # Compute alpha * acc + beta * C[i][j]
    mulsd   %xmm6, %xmm10     # xmm10 = alpha * acc
    mulsd   %xmm7, %xmm11     # xmm11 = beta * C[i][j]
    addsd   %xmm11, %xmm10    # xmm10 = alpha * acc + beta * C[i][j]

    # Store back to C[i][j]
    movsd   %xmm10, (%rdx)

    # Next j
    incq    %rsi
    jmp     .Lloop_j

.Lend_j:
    # Next i
    incq    %rax
    jmp     .Lloop_i

.Lend_i:
    # Restore XMM registers
    movapd  -16(%rsp),  %xmm0
    movapd  -32(%rsp),  %xmm1
    movapd  -48(%rsp),  %xmm2
    movapd  -64(%rsp),  %xmm3
    movapd  -80(%rsp),  %xmm4
    movapd  -96(%rsp),  %xmm5

    addq    $0, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .note.GNU-stack, "", @progbits
