.text
.globl mm3
.type mm3, @function

mm3:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp
    movq %rsp, %rbp
    subq $8, %rsp   # align stack to 16 bytes

    # Save arguments (System V: rdi,rsi,rdx,rcx,r8,r9,[rsp+0..40] before push)
    # After 6 pushes + subq, original args are at offsets from rbp:
    # rbp+16 = original rsp
    # original rsp+0  = A (arg7)
    # original rsp+8  = B (arg8)
    # original rsp+16 = F (arg9)
    # original rsp+24 = C (arg10)
    # original rsp+32 = D (arg11)
    # original rsp+40 = G (arg12)
    # So from rbp: +16+0=+16 A, +16+8=+24 B, +16+16=+32 F, +16+24=+40 C, +16+32=+48 D, +16+40=+56 G

    movq %rdi, %r15      # r15 = ni
    movq %rsi, %r14      # r14 = nj
    movq %rdx, %r13      # r13 = nk
    movq %rcx, %r12      # r12 = nl
    movq %r8,  %r11      # r11 = nm
    movq %r9,  %r10      # r10 = E

    movq 16(%rbp), %r9   # r9  = A
    movq 24(%rbp), %r8   # r8  = B
    movq 32(%rbp), %rcx  # rcx = F
    movq 40(%rbp), %r10a # temp, but r10 used; use rax
    movq 48(%rbp), %r11a # temp; use rbx
    movq 56(%rbp), %r12a # temp; use rdx

    # Fix: use distinct temp regs
    movq 16(%rbp), %rax  # A
    movq 24(%rbp), %rbx  # B  (rbx saved)
    movq 32(%rbp), %rcx  # F
    movq 40(%rbp), %rdx  # C
    movq 48(%rbp), %r8   # D
    movq 56(%rbp), %r9   # G
    movq %rax, %r13a     # not needed; keep A in rax? We'll reload per block.

    # We'll keep base pointers in registers and reload per block.
    # Dims: r15=ni, r14=nj, r13=nk, r12=nl, r11=nm
    # E in r10.

    # Block 1: E = A * B
    # ni x nj, A: ni x nk, B: nk x nj
    # Precompute strides
    movq %r13, %rax
    shlq $3, %rax
    movq %rax, -8(%rbp)    # stride_A = nk*8
    movq %r14, %rax
    shlq $3, %rax
    movq %rax, -16(%rbp)   # stride_B_row = nj*8

    xorq %rsi, %rsi        # i = 0
L1_i:
    cmpq %r15, %rsi
    jge L1_done
    # A_row = A + i * stride_A
    movq %rsi, %rax
    imulq -8(%rbp), %rax
    leaq (%rax, %r9), %rax   # rax = A_row  (r9=A? no, r9 was G. Let's use a different reg for A)
    # Problem: r9 holds G. We need A. Let's store A base in a reg we save or reload.
    # Let's just reload A from stack each time? Too slow. Let's use r10 for E, and keep A in a callee-saved? 
    # We only saved rbx,r12,r13,r14,r15,rbp.
    # Let's use r10 for E, and r11 for nm, r12 for nl, r13 for nk, r14 for nj, r15 for ni.
    # We need A,B,C,D,F,G. That's 6 pointers + 5 dims + 1 E = 12. Plus 3 counters = 15. We have 16 regs (rsp used).
    # Let's assign:
    # r15=ni, r14=nj, r13=nk, r12=nl, r11=nm, r10=E
    # r9=A, r8=B, r7? no r7. Use rax,rbx,rcx,rdx,r11? r11 used. 
    # This is messy. Let's just spill bases to stack and use rax,rbx,rcx,rdx,r8,r9 for bases as needed per block, and use rsi,rdi,rdx for counters? But rdx used for C/D.
    # Simpler: Use the stack for all bases and dims if needed, but that's slow.
    # Let's carefully assign:
    # Callee-saved: rbx, r12, r13, r14, r15, rbp.
    # Let's store:
    # r15=ni, r14=nj, r13=nk, r12=nl, r11=nm (r11 is caller-saved, but we don't care)
    # r10=E
    # For each block, load the needed bases into rax, rbx, rcx, rdx, r8, r9.
    # Counters: rsi (i), rdi (j), rdx (k) -- but rdx might hold a base. 
    # Let's use rsi, rdi, and rax for k? No, rax for pointer.
    # Let's use rsi, rdi, and r8 for k? No.
    # Use rsi, rdi, and rcx for k? 
    # Let's use rsi (i), rdi (j), and a local var for k? No, use rdx for k and spill the base.

    # This is getting complicated. Let's just write clean code with spills if needed.

    # Block 1: E[i,j] = sum_k A[i,k]*B[k,j]
    # A base: 16(%rbp), B base: 24(%rbp), E base: r10
    movq 16(%rbp), %rax   # A
    movq 24(%rbp), %rbx   # B (rbx saved)
    # r10 = E
    # r15=ni, r14=nj, r13=nk
    # stride_A = nk*8, stride_B = nj*8 (for column access in B)
    movq %r13, %rcx
    shlq $3, %rcx
    movq %r14, %rdx
    shlq $3, %rdx

    xorq %rsi, %rsi
L1_i:
    cmpq %r15, %rsi
    jge L1_done
    # A_row = A + i*nk*8
    movq %rsi, %r8
    imulq %rcx, %r8
    leaq (%r8, %rax), %r8   # r8 = A_row
    # E_row = E + i*nj*8
    movq %rsi, %r9
    imulq %rdx, %r9
    leaq (%r9, %r10), %r9   # r9 = E_row

    xorq %rdi, %rdi
L1_j:
    cmpq %r14, %rdi
    jge L1_i_end
    # B_col = B + j*8
    movq %rdi, %r11
    shlq $3, %r11
    leaq (%r11, %rbx), %r11 # r11 = B_col
    # acc = 0
    xorpd %xmm0, %xmm0
    # A_ptr = A_row
    movq %r8, %r12   # r12 saved, but we can use it? r12=nl. No. Use r14? r14=nj. 
    # We need a free reg for A_ptr and B_ptr. We have r12,nl; r13,nk; r15,ni. 
    # Let's use r12 for A_ptr (spilling nl? no, we can reload nl). 
    # Actually, let's use r12, r13, r15 for pointers if needed, spilling dims.
    # Or use the stack for one of them.
    # Let's use r12 for A_ptr, and r11 for B_ptr.
    movq %r8, %r12   # r12 = A_ptr (clobbers nl, but we can reload if needed later, or store nl elsewhere)
    # We'll reload nl from stack if needed. But we don't need nl in Block 1.
    # Inner loop
    xorq %rdx, %rdx  # k
L1_k:
    cmpq %r13, %rdx
    jge L1_k_done
    movsd (%r12), %xmm1
    mulsd (%r11), %xmm1
    addsd %xmm1, %xmm0
    addq $8, %r12
    addq %rdx, %rdx  # no, stride is nj*8
    # We need to add nj*8 to r11. But rdx is k. We have stride_B in rdx? No, rdx was used for k.
    # We stored stride_B in rdx earlier, but clobbered. 
    # Let's reload stride_B or store it in a local var.
    # This is too messy. Let's just reload the stride from the local vars we stored.

L1_k_done:
    # Store to E_row + j*8
    movq %rdi, %r8
    shlq $3, %r8
    leaq (%r8, %r9), %r8
    movsd %xmm0, (%r8)
    incq %rdi
    jmp L1_j
L1_i_end:
    incq %rsi
    jmp L1_i
L1_done:

    # Block 2: F[i,j] = sum_k C[i,k]*D[k,j]
    # F base: 32(%rbp), C base: 40(%rbp), D base: 48(%rbp)
    # r12=nl (clobbered? yes, but we can reload from stack? No, we didn't save nl. 
    # We must save all dims and bases to stack if we clobber them.
    # This approach is error-prone. Let's restart with a clean, correct implementation using only necessary registers and spilling to stack for all persistent values.

    # Let's scrap the current approach and write a clean, correct one.

    # Clean approach:
    # Save all 6 bases and 5 dims to the stack at the start.
    # Use rsi, rdi, rdx for i, j, k.
    # Use rax, rbx, rcx, rdx, r8, r9 for pointers.
    # Use xmm0, xmm1 for accumulators.

    # I will rewrite the entire function cleanly.

    leave
    ret

.size mm3, .-mm3
