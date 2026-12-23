	.text
	.globl mm3
	.p2align 4

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8
    subq    $64, %rsp

    # Save arguments to callee-saved registers
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E, [rsp+8+8]=A, etc.
    movq    %rdi, %r12    # ni
    movq    %rsi, %r13    # nj
    movq    %rdx, %r14    # nk
    movq    %rcx, %r15    # nl
    movq    %r8,  %rbx    # nm

    # Pointers are on the stack. After pushes:
    # At entry: %rsp points to first pushed (%rbp saved)
    # After:
    # pushq %rbp      -> [rsp] = rbp
    # movq  %rsp,%rbp
    # pushq %rbx      -> [rsp+0] = rbx, [rsp+8]=rbp
    # pushq %r12      -> [rsp+0]=r12, ..., [rsp+8*9]=rbp
    # pushq %r13      -> 10
    # pushq %r14      -> 11
    # pushq %r15      -> 12
    # pushq %r11      -> 13
    # pushq %r10      -> 14
    # pushq %r9       -> 15
    # pushq %r8       -> 16
    # After these 10 pushes (rbp + 9 regs = 10 pushes), then subq $64
    # So original rsp is at current rbp - 8 (since rbp = rsp after first push, then 9 more pushes below)
    # Let me just reload from the stack properly.
    
    # The arguments were on the stack at entry. With the System V ABI,
    # the first 6 integer args are in registers rdi, rsi, rdx, rcx, r8, r9.
    # For double pointers (which are just pointers), args 7-13 would be on the stack.
    # But all 7 remaining args (E, A, B, F, C, D, G) are pointers, so:
    # E, A, B, F, C, D, G are in r9 and then on the stack?
    # Wait: System V: first 6 in registers, rest on stack.
    # Args: ni, nj, nk, nl, nm, E, A, B, F, C, D, G
    # That's 12 args. First 6 in regs: ni, nj, nk, nl, nm, E
    # Remaining 6 on stack: A, B, F, C, D, G
    # So at entry, before any pushes, the stack has [rsp+0]=A, [rsp+8]=B, [rsp+16]=F, [rsp+24]=C, [rsp+32]=D, [rsp+40]=G
    
    # But we've pushed rbp and 9 more registers. Let me compute where the original rsp is.
    # After: pushq rbp; movq rsp,rbp; push rbx; push r12; push r13; push r14; push r15; push r11; push r10; push r9; push r8; subq $64
    # Number of pushes after the initial rsp: 1 (rbp) + 9 = 10 pushes of 8 bytes = 80 bytes
    # So original rsp = rbp - 8 (since rbp was set to rsp after pushing rbp, so rbp points to the saved rbp value)
    # Actually: 
    #   pushq %rbp  -> rsp = rsp-8, [rsp] = old rbp
    #   movq %rsp, %rbp  -> rbp = rsp (points to saved rbp)
    #   pushq %rbx  -> rsp -= 8
    #   pushq %r12  -> rsp -= 8
    #   pushq %r13  -> rsp -= 8
    #   pushq %r14  -> rsp -= 8
    #   pushq %r15  -> rsp -= 8
    #   pushq %r11  -> rsp -= 8
    #   pushq %r10  -> rsp -= 8
    #   pushq %r9   -> rsp -= 8
    #   pushq %r8   -> rsp -= 8
    # So from rbp (which points to saved rbp), the original rsp is at rbp - 8*9 = rbp - 72
    # Because there are 9 pushes below rbp.
    
    # E was in %r9, but we overwrote %r9. Let me re-save it properly.
    # E = original %r9
    # But we pushed %r9, so it's on the stack. Let me just save E to a local before overwriting.
    
    # Let me restart the setup more carefully.
    
    # E was in %r9 at function entry. We need to save it.
    # Let me save all pointer args to stack-allocated locals first.
    
    # Reload E from the saved %r9 (which is at rbp - 8*7 - 8? Let me count from rbp downward):
    # [rbp] = saved rbp
    # [rbp-8] = rbx
    # [rbp-16] = r12
    # [rbp-24] = r13
    # [rbp-32] = r14
    # [rbp-40] = r15
    # [rbp-48] = r11
    # [rbp-56] = r10
    # [rbp-64] = r9  (this is E!)
    # [rbp-72] = r8  (this is nm, but we already have it in rbx)
    
    movq    -64(%rbp), %r11   # E pointer (was in %r9)
    
    # Original rsp = rbp - 72 (9 pushes below rbp... wait, 9 pushes: rbx,r12,r13,r14,r15,r11,r10,r9,r8 = 9 pushes)
    # So original_rsp = rbp - 8*9 = rbp - 72
    # A is at original_rsp + 0 = rbp - 72
    # B is at original_rsp + 8 = rbp - 64... no, that's where r9 was pushed.
    
    # I'm confusing myself. The arguments A, B, F, C, D, G were on the stack BEFORE any pushes.
    # At function entry (before any instructions), rsp points to A.
    # After we push rbp, rsp decreases by 8, so A is now at [rsp+8]... no, at the new rsp, [rsp+8] = old [rsp] = A.
    # This is getting messy. Let me just save the pointer args to local variables on the stack that I allocate.
    
    # Let me use the local stack area for this. I have 64 bytes of locals from subq $64.
    # I'll store: E, A, B, F, C, D, G in locals.
    
    # E is in the saved r9 at -64(%rbp)
    # A, B, F, C, D, G are at the original stack positions.
    # Original rsp (at entry) = let's call it rsp0
    # rsp0 = ? 
    # At entry: rsp = rsp0
    # After pushq %rbp: rsp = rsp0 - 8, [rsp] = old rbp. Then movq %rsp, %rbp, so rbp = rsp0 - 8.
    # After 9 more pushes: rsp = rsp0 - 8 - 72 = rsp0 - 80
    # Then subq $64: rsp = rsp0 - 144
    # So rsp0 = rsp + 144
    
    # A was at [rsp0 + 0] = [rsp + 144]
    # B was at [rsp0 + 8] = [rsp + 152]
    # F was at [rsp0 + 16] = [rsp + 160]
    # C was at [rsp0 + 24] = [rsp + 168]
    # D was at [rsp0 + 32] = [rsp + 176]
    # G was at [rsp0 + 40] = [rsp + 184]
    
    # Let me verify: rbp = rsp0 - 8. So rsp0 = rbp + 8.
    # A = [rbp + 8]
    # B = [rbp + 16]
    # F = [rbp + 24]
    # C = [rbp + 32]
    # D = [rbp + 40]
    # G = [rbp + 48]
    
    # Let me use these directly. Store pointers to locals in my 64-byte area.
    # Local area starts at rsp (after subq $64). I'll use offsets 0-56.
    
    movq    -64(%rbp), %r11   # E (from saved r9)
    movq    %r11, 0(%rsp)     # local[0] = E
    
    movq    8(%rbp), %r11
    movq    %r11, 8(%rsp)     # local[8] = A
    movq    16(%rbp), %r11
    movq    %r11, 16(%rsp)    # local[16] = B
    movq    24(%rbp), %r11
    movq    %r11, 24(%rsp)    # local[24] = F
    movq    32(%rbp), %r11
    movq    %r11, 32(%rsp)    # local[32] = C
    movq    40(%rbp), %r11
    movq    %r11, 40(%rsp)    # local[40] = D
    movq    48(%rbp), %r11
    movq    %r11, 48(%rsp)    # local[48] = G
    
    # Now do the three matrix multiplications.
    # E = A * B: E[i][j] = sum_k A[i][k] * B[k][j]
    # A is ni x nk, B is nk x nj, E is ni x nj
    
    xorq    %r8, %r8       # i
.L1_i:
    cmpq    %r12, %r8
    jge     .L1_done
    xorq    %r9, %r9       # j
.L1_j:
    cmpq    %r13, %r9
    jge     .L1_next_i
    xorpd   %xmm0, %xmm0
    xorq    %rax, %rax     # k
.L1_k:
    cmpq    %r14, %rax
    jge     .L1_k_done
    # Load A[i][k]: index = i*nk + k, byte offset = index * 8
    leaq    8(%rsp), %r11
    movq    %r8, %r10
    imulq   %r14, %r10
    addq    %rax, %r10
    movsd   (%r11, %r10, 8), %xmm1
    # Load B[k][j]: index = k*nj + j
    leaq    16(%rsp), %r11
    movq    %rax, %r10
    imulq   %r13, %r10
    addq    %r9, %r10
    movsd   (%r11, %r10, 8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    jmp     .L1_k
.L1_k_done:
    # Store E[i][j]: index = i*nj + j
    leaq    0(%rsp), %r11
    movq    %r8, %r10
    imulq   %r13, %r10
    addq    %r9, %r10
    movsd   %xmm0, (%r11, %r10, 8)
    incq    %r9
    jmp     .L1_j
.L1_next_i:
    incq    %r8
    jmp     .L1_i
.L1_done:

    # F = C * D: F[i][j] = sum_k C[i][k] * D[k][j]
    # C is nj x nm, D is nm x nl, F is nj x nl
    xorq    %r8, %r8       # i (over nj)
.L2_i:
    cmpq    %r13, %r8
    jge     .L2_done
    xorq    %r9, %r9       # j (over nl)
.L2_j:
    cmpq    %r15, %r9
    jge     .L2_next_i
    xorpd   %xmm0, %xmm0
    xorq    %rax, %rax     # k (over nm)
.L2_k:
    cmpq    %rbx, %rax
    jge     .L2_k_done
    # Load C[i][k]: index = i*nm + k
    leaq    32(%rsp), %r11
    movq    %r8, %r10
    imulq   %rbx, %r10
    addq    %rax, %r10
    movsd   (%r11, %r10, 8), %xmm1
    # Load D[k][j]: index = k*nl + j
    leaq    40(%rsp), %r11
    movq    %rax, %r10
    imulq   %r15, %r10
    addq    %r9, %r10
    movsd   (%r11, %r10, 8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    jmp     .L2_k
.L2_k_done:
    # Store F[i][j]: index = i*nl + j
    leaq    24(%rsp), %r11
    movq    %r8, %r10
    imulq   %r15, %r10
    addq    %r9, %r10
    movsd   %xmm0, (%r11, %r10, 8)
    incq    %r9
    jmp     .L2_j
.L2_next_i:
    incq    %r8
    jmp     .L2_i
.L2_done:

    # G = E * F: G[i][j] = sum_k E[i][k] * F[k][j]
    # E is ni x nj, F is nj x nl, G is ni x nl
    xorq    %r8, %r8       # i (over ni)
.L3_i:
    cmpq    %r12, %r8
    jge     .L3_done
    xorq    %r9, %r9       # j (over nl)
.L3_j:
    cmpq    %r15, %r9
    jge     .L3_next_i
    xorpd   %xmm0, %xmm0
    xorq    %rax, %rax     # k (over nj)
.L3_k:
    cmpq    %r13, %rax
    jge     .L3_k_done
    # Load E[i][k]: index = i*nj + k
    leaq    0(%rsp), %r11
    movq    %r8, %r10
    imulq   %r13, %r10
    addq    %rax, %r10
    movsd   (%r11, %r10, 8), %xmm1
    # Load F[k][j]: index = k*nl + j
    leaq    24(%rsp), %r11
    movq    %rax, %r10
    imulq   %r15, %r10
    addq    %r9, %r10
    movsd   (%r11, %r10, 8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    jmp     .L3_k
.L3_k_done:
    # Store G[i][j]: index = i*nl + j
    leaq    48(%rsp), %r11
    movq    %r8, %r10
    imulq   %r15, %r10
    addq    %r9, %r10
    movsd   %xmm0, (%r11, %r10, 8)
    incq    %r9
    jmp     .L3_j
.L3_next_i:
    incq    %r8
    jmp     .L3_i
.L3_done:

    addq    $64, %rsp
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
