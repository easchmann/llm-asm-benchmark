```asm
    .text
    .globl mm3
    .type mm3, @function
    .p2align 4

# System V x86-64 calling convention:
#   %rdi = ni
#   %rsi = nj
#   %rdx = nk
#   %rcx = nl
#   %r8  = nm
#   %r9  = E
#   %al  = A
#   %r10 = B
#   %r11 = F
#   %r12 = C
#   %r13 = D
#   %r14 = G

mm3:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    # Prologue: save registers and set up
    # Args:
    #   %rdi = ni, %rsi = nj, %rdx = nk, %rcx = nl, %r8 = nm
    #   %r9 = E, %rax = A, %r10 = B, %r11 = F, %r12 = C, %r13 = D, %r14 = G
    
    # Move A (in %rax) to a callee-saved reg
    movq    %rax, %rbx    # rbx = A
    
    # We need to save the stack pointer for local use if needed
    # But we'll just use the registers.
    
    # Let's re-map for clarity:
    # ni = %rdi, nj = %rsi, nk = %rdx, nl = %rcx, nm = %r8
    # E = %r9, A = %rbx, B = %r10, F = %r11, C = %r12, D = %r13, G = %r14
    
    # We need more registers. Let's use the stack for temporaries or 
    # just carefully manage.
    
    # Actually, let's reload from the original parameter registers where possible
    # and use extra registers via the stack or by moving early.
    
    # Let's set up:
    # %rdi = ni
    # %rsi = nj  
    # %rdx = nk
    # %rcx = nl
    # %r8  = nm
    # %r9  = E
    # %rbx = A (moved from %rax)
    # %r10 = B
    # %r11 = F
    # %r12 = C
    # %r13 = D
    # %r14 = G
    
    # We need indices and pointers. Let's use:
    # %r15 = i (row of E/A/G)
    # %r14 is G, so we need another for G pointer... 
    # Let me restructure.
    
    # Save all args to callee-saved or stack.
    # Callee-saved: rbx, r12-r15
    # We have: rbx, r12, r13, r14, r15 available (rbx already used for A)
    
    # Let's store some values on stack if needed, or just be careful.
    
    # Phase 1: Compute E = A * B
    # E[i][j] = sum_k A[i][k] * B[k][j]
    # A is ni x nk, B is nk x nj, E is ni x nj
    
    # Phase 2: Compute F = C * D
    # F[i][j] = sum_k C[i][k] * D[k][j]
    # C is nj x nm, D is nm x nl, F is nj x nl
    
    # Phase 3: Compute G = E * F
    # G[i][j] = sum_k E[i][k] * F[k][j]
    # E is ni x nj, F is nj x nl, G is ni x nl

    # Let's implement phase by phase with scalar code for simplicity and correctness.
    
    # Phase 1: E = A * B
    # for i = 0 to ni-1:
    #   for j = 0 to nj-1:
    #     sum = 0
    #     for k = 0 to nk-1:
    #       sum += A[i][k] * B[k][j]
    #     E[i][j] = sum
    
    # A[i][k] = A + i*nk + k
    # B[k][j] = B + k*nj + j
    # E[i][j] = E + i*nj + j

    # Use xmm0 for sum
    # Use r15 for i, rcx for j? No, rcx = nl. Let's use different regs.
    
    # Let's use:
    # %r15 = i (outer loop for E)
    # %rcx was nl, but we need a loop var. Let me save nl somewhere else.
    
    # Actually, let me just be more careful with register allocation.
    
    # Let me re-do the register plan:
    # After saving:
    # %rdi = ni
    # %rsi = nj
    # %rdx = nk
    # %rcx = nl
    # %r8  = nm
    # %r9  = E
    # %rbx = A
    # %r10 = B
    # %r11 = F
    # %r12 = C
    # %r13 = D
    # %r14 = G
    # %r15 = spare
    
    # For loops I'll use:
    # Phase 1:
    #   i: %r15, j: %r14? No, r14 is G. Let me use memory or other regs.
    #   Actually, I can use %rax for one loop var since A is now in rbx.
    #   k: %r8? No, r8 is nm. Hmm.
    
    # Let me just store the sizes to stack and use free regs.
    
    # Actually, the simplest correct approach: use scalar operations, 
    # being careful about which registers hold what.
    
    # Let me store all matrix pointers and sizes in a consistent way:
    # I'll use:
    # %rbx = A
    # %r10 = B  
    # %r9  = E
    # %r12 = C
    # %r13 = D
    # %r11 = F
    # %r14 = G
    # %rdi = ni, %rsi = nj, %rdx = nk, %rcx = nl, %r8 = nm
    # %r15 = general purpose
    
    # For loop counters I'll use:
    # %rax (since A is in rbx now, rax is free)
    # %r14 can't be used (it's G)
    # Let me use %rax, %rcx, %rdx as needed but save/restore if they hold args.
    
    # Actually %rcx = nl and %rdx = nk are needed later. 
    # %rax is free (A moved to rbx).
    
    # Phase 1: E = A*B
    # i from 0 to ni-1: use %rax
    # j from 0 to nj-1: use %rcx (save nl? No, nl not needed until phase 2/3)
    #   Actually nl is needed in phase 3. nj is needed in phase 1 and 3.
    #   Let me save nl and nm to stack or use them carefully.
    
    # I'll just use simple scalar code and be very explicit.
    
    # Phase 1: Compute E = A * B
    # A[i][k] at A + (i*nk + k)*8
    # B[k][j] at B + (k*nj + j)*8
    # E[i][j] at E + (i*nj + j)*8
    
    # i loop: %rax
    # j loop: %rcx (we'll save nl elsewhere or reload... actually let's save nl to r14? No r14=G)
    
    # Let me just use the stack for saving. Or better, let me note that:
    # nl = %rcx, nm = %r8, nk = %rdx, nj = %rsi, ni = %rdi
    # These are all available. I just need loop variables.
    
    # I'll use %rax for i, and for j and k I'll use other registers or memory.
    
    # Simplest: triple nested loops with scalars.
    
    # Let me just write it out clearly.
    
    # Phase 1: E = A * B
    movl    %edi, %eax        # i = 0
    .Lp1_i_loop:
        cmpl  %edi, %eax      # if i >= ni
        jge   .Lp1_done
        # j loop
        xorl  %ecx, %ecx      # j = 0
        .Lp1_j_loop:
            cmpl  %esi, %ecx  # if j >= nj
            jge   .Lp1_i_next
            # k loop
            xorl  %edx, %edx  # k = 0
            # sum = 0
            xorps %xmm0, %xmm0
            .Lp1_k_loop:
                # A[i][k] = A + (i*nk + k)*8
                # B[k][j] = B + (k*nj + j)*8
                # Compute indices
                # a_idx = i*nk + k
                # b_idx = k*nj + j
                # Use mulq for index computation
                movl    %eax, %r15d
                imull   %edx, %r15d       # r15 = i*nk
                addl    %edx, %r15d       # r15 = i*nk + k
                leaq    (%rbx,%r15,8), %r15  # r15 = &A[i][k]
                
                movl    %ecx, %r8d        # save nj in r8 temporarily? No, r8=nm.
                # Let me use a different approach
                # b_idx = k*nj + j
                movl    %edx, %r8d
                imull   %esi, %r8d        # r8d = k*nj (temp, overwriting nm temporarily)
                addl    %ecx, %r8d        # r8d = k*nj + j
                leaq    (%r10,%r8,8), %r8  # r8 = &B[k][j]
                
                # Load and multiply
                movsd   (%r15), %xmm1
                movsd   (%r8), %xmm2
                mulsd   %xmm2, %xmm1
                addsd   %xmm1, %xmm0
                
                # k++
                incl    %edx
                cmpl    %edx, %dx         # if k >= nk
                jge     .Lp1_k_next
                jmp     .Lp1_k_loop
            .Lp1_k_next:
                # E[i][j] = sum
                # e_idx = i*nj + j
                movl    %eax, %r15d
                imull   %esi, %r15d       # r15 = i*nj
                addl    %ecx, %r15d       # r15 = i*nj + j
                leaq    (%r9,%r15,8), %r15
                movsd   %xmm0, (%r15)
                
                # j++
                incl    %ecx
                jmp     .Lp1_j_loop
        .Lp1_i_next:
            # i++
            incl    %eax
            jmp     .Lp1_i_loop
    .Lp1_done:
    
    # Phase 2: F = C * D
    # C[i][k] at C + (i*nm + k)*8
    # D[k][j] at D + (k*nl + j)*8
    # F[i][j] at F + (i*nl + j)*8
    # i from 0 to nj-1, j from 0 to nl-1, k from 0 to nm-1
    
    movl    %esi, %eax        # i = 0 (nj iterations)
    .Lp2_i_loop:
        cmpl  %esi, %eax
        jge   .Lp2_done
        xorl  %ecx, %ecx      # j = 0
        .Lp2_j_loop:
            cmpl  %ecx, %cx   # if j >= nl
            jge   .Lp2_i_next2
            xorl  %edx, %edx  # k = 0
            xorps %xmm0, %xmm0
            .Lp2_k_loop:
                # c_idx = i*nm + k
                movl    %eax, %r15d
                imull   %r8d, %r15d     # r15 = i*nm
                addl    %edx, %r15d     # r15 = i*nm + k
                leaq    (%r12,%r15,8), %r15  # r15 = &C[i][k]
                
                # d_idx = k*nl + j
                movl    %edx, %r8d
                imull   %ecx, %r8d      # r8d = k*nl
                addl    %ecx, %r8d      # r8d = k*nl + j
                leaq    (%r13,%r8,8), %r8   # r8 = &D[k][j]
                
                movsd   (%r15), %xmm1
                movsd   (%r8), %xmm2
                mulsd   %xmm2, %xmm1
                addsd   %xmm1, %xmm0
                
                incl    %edx
                cmpl    %r8, %dx        # if k >= nm
                jge     .Lp2_k_next
                jmp     .Lp2_k_loop
            .Lp2_k_next:
                # F[i][j] = sum
                # f_idx = i*nl + j
                movl    %eax, %r15d
                imull   %ecx, %r15d     # r15 = i*nl
                addl    %ecx, %r15d     # r15 = i*nl + j
                leaq    (%r11,%r15,8), %r15
                movsd   %xmm0, (%r15)
                
                incl    %ecx
                jmp     .Lp2_j_loop
        .Lp2_i_next2:
            incl    %eax
            jmp     .Lp2_i_loop
    .Lp2_done:
    
    # Phase 3: G = E * F
    # G[i][j] = sum_k E[i][k] * F[k][j]
    # E[i][k] at E + (i*nj + k)*8
    # F[k][j] at F + (k*nl + j)*8
    # G[i][j] at G + (i*nl + j)*8
    # i from 0 to ni-1, j from 0 to nl-1, k from 0 to nj-1
    
    movl    %edi, %eax        # i = 0 (ni iterations)
    .Lp3_i_loop:
        cmpl  %edi, %eax
        jge   .Lp3_done
        xorl  %ecx, %ecx      # j = 0
        .Lp3_j_loop:
            cmpl  %ecx, %cx   # if j >= nl
            jge   .Lp3_i_next3
            xorl  %edx, %edx  # k = 0
            xorps %xmm0, %xmm0
            .Lp3_k_loop:
                # e_idx = i*nj + k
                movl    %eax, %r15d
                imull   %esi, %r15d     # r15 = i*nj
                addl    %edx, %r15d     # r15 = i*nj + k
                leaq    (%r9,%r15,8), %r15   # r15 = &E[i][k]
                
                # f_idx = k*nl + j
                movl    %edx, %r8d
                imull   %ecx, %r8d      # r8d = k*nl
                addl    %ecx, %r8d      # r8d = k*nl + j
                leaq    (%r11,%r8,8), %r8   # r8 = &F[k][j]
                
                movsd   (%r15), %xmm1
                movsd   (%r8), %xmm2
                mulsd   %xmm2, %xmm1
                addsd   %xmm1, %xmm0
                
                incl    %edx
                cmpl    %esi, %dx       # if k >= nj
                jge     .Lp3_k_next
                jmp     .Lp3_k_loop
            .Lp3_k_next:
                # G[i][j] = sum
                # g_idx = i*nl + j
                movl    %eax, %r15d
                imull   %ecx, %r15d     # r15 = i*nl
                addl    %ecx, %r15d     # r15 = i*nl + j
                leaq    (%r14,%r15,8), %r15
                movsd   %xmm0, (%r15)
                
                incl    %ecx
                jmp     .Lp3_j_loop
        .Lp3_i_next3:
            incl    %eax
            jmp     .Lp3_i_loop
    .Lp3_done:
    
    # Epilogue
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm3, .-mm3
