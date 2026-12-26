.text
.globl mm3
.type mm3, @function

# void mm3(long ni, long nj, long nk, long nl, long nm, double *E, const double *A, const double *B, double *F, const double *C, const double *D, double *G)
#
# System V calling convention for x86-64:
#   rdi = ni
#   rsi = nj
#   rdx = nk
#   rcx = nl
#   r8  = nm
#   r9  = E
#   stack: A, B, F, C, D, G
#
# Memory layout (row-major):
#   A: ni x nk  (A[i][k] = A[i*nk + k])
#   B: nk x nj  (B[k][j] = B[k*nj + j])
#   C: nj x nm  (C[j][m] = C[j*nm + m])
#   D: nm x nl  (D[m][l] = D[m*nl + l])
#   E: ni x nj  (scratch, E[i][j] = E[i*nj + j])
#   F: nj x nl  (scratch, F[j][l] = F[j*nl + l])
#   G: ni x nl  (output, G[i][l] = G[i*nl + l])
#
# Computation:
#   E = A * B   (ni x nj)
#   F = C * D   (nj x nl)
#   G = E * F   (ni x nl)

mm3:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $48, %rsp        # space for 6 stack args + alignment
    
    # Save arguments from stack
    # A is at rbp+8+40+0? Let me think about this more carefully.
    # After push %rbp, rsp points to saved rbp
    # The original stack args start at rbp+8
    # But we pushed 6 more regs and sub 48, so let me use rbp to access the original stack
    # Original rbp was saved, original rsp was rbp at entry
    # At function entry (after push %rbp):
    #   rbp+0: saved rbp
    #   rbp+8: A (first stack arg)
    #   rbp+16: B
    #   rbp+24: F
    #   rbp+32: C
    #   rbp+40: D
    #   rbp+48: G
    # But wait, we pushed more regs after that. The stack frame is:
    #   rbp+0: saved rbp (original rsp value)
    #   rbp+8: saved rbx
    #   rbp+16: saved r12
    #   rbp+24: saved r13
    #   rbp+32: saved r14
    #   rbp+40: saved r15
    #   rbp+48: local space (48 bytes)
    #   rbp+56: A (was at original rsp+0... wait)
    #
    # Let me reconsider. At function entry:
    #   rsp points to first stack arg (A)
    #   We push %rbp: rsp -= 8, [rsp] = rbp
    #   Now original rbp is at rsp+0 (but we haven't saved it yet in terms of our new frame)
    #   Actually: mov %rsp, %rbp means rbp = new rsp, which points to saved old rbp
    #   So [rbp] = old rbp, [rbp+8] = A, [rbp+16] = B, etc.
    #   Then we push 6 regs: rsp -= 48
    #   Then sub $48, %rsp: rsp -= 48
    #   So now rbp is still pointing to the saved old rbp
    #   A is at rbp+8, B at rbp+16, F at rbp+24, C at rbp+32, D at rbp+40, G at rbp+48
    #
    # But we need to be careful: the pushes of rbx, r12-r15 happened after mov %rsp,%rbp
    # So the stack looks like:
    #   [rbp+0]  = saved rbp (old rsp)
    #   [rbp-8]  = saved rbx (first push)
    #   Wait no. After push %rbp, rsp = old_rbp_value - 8... no.
    #
    # Let me trace step by step:
    # Entry: rsp = S (points to A on stack)
    # push %rbp: rsp = S-8, [S-8] = rbp
    # mov %rsp, %rbp: rbp = S-8
    # Now: [rbp] = old rbp, [rbp+8] = [S] = A
    # push %rbx: rsp = S-16, [S-16] = rbx
    # push %r12: rsp = S-24, [S-24] = r12
    # push %r13: rsp = S-32, [S-32] = r13
    # push %r14: rsp = S-40, [S-40] = r14
    # push %r15: rsp = S-48, [S-48] = r15
    # sub $48, %rsp: rsp = S-96
    #
    # So rbp = S-8
    # A is at [rbp+8] = [S] ✓
    # B is at [rbp+16] = [S+8] ✓
    # F is at [rbp+24] = [S+16] ✓
    # C is at [rbp+32] = [S+24] ✓
    # D is at [rbp+40] = [S+32] ✓
    # G is at [rbp+48] = [S+40] ✓
    #
    # Good. Now load them into registers.

    mov     %rdi, %r12       # r12 = ni
    mov     %rsi, %r13       # r13 = nj
    mov     %rdx, %r14       # r14 = nk
    mov     %rcx, %r15       # r15 = nl
    # r8 = nm (still in r8)
    mov     56(%rbp), %r11   # Wait, r11 isn't saved. Let me use different regs.
    # Let me use:
    # r12 = ni, r13 = nj, r14 = nk, r15 = nl, r8 = nm
    # r9 = E (pointer)
    # Need: A, B, F, C, D, G pointers
    # Let me load them into rbx and other regs. But I've saved rbx.
    # I can use rbx now (it's saved on stack).
    
    mov     8(%rbp), %rbx     # rbx = A
    mov     16(%rbp), %r11    # r11 = B  (r11 is callee-saved? No, it's not. But we can use it temporarily)
    mov     24(%rbp), %r10    # r10 = F  (also not callee-saved)
    mov     32(%rbp), %r9     # r9 = C   (overwrites E! We need E too)
    # Wait, r9 was E. Let me save E first.
    
    # Let me redo the register allocation more carefully.
    # Saved regs available: rbx, r12, r13, r14, r15
    # Other non-callee-saved I can use: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11
    # But I need to preserve arguments until I load them.
    
    # Let me load all stack args first into temporary registers, then assign.
    
    # Re-do: load stack args
    mov     8(%rbp), %rax     # rax = A
    mov     16(%rbp), %rcx    # rcx = B
    mov     24(%rbp), %rdx    # rdx = F
    mov     32(%rbp), %rsi    # rsi = C
    mov     40(%rbp), %rdi    # rdi = D
    mov     48(%rbp), %r10    # r10 = G
    
    # Now: rax=A, rcx=B, rdx=F, rsi=C, rdi=D, r10=G
    # r8=nm, r12=ni, r13=nj, r14=nk, r15=nl
    # r9=E (still valid)
    
    # Store A, B, C, D, F, G in saved registers or keep in non-callee-saved
    # I'll use:
    # rbx = A
    # r11 = B
    # rsi = C (reuse)
    # rdi = D (reuse)
    # r10 = G
    # rdx = F
    # r8 = nm, r12=ni, r13=nj, r14=nk, r15=nl
    # r9 = E
    # rax = temp
    
    mov     %rax, %rbx        # rbx = A
    # r11 = B, rsi = C, rdi = D, rdx = F, r10 = G already set
    
    # Now do matrix multiply A*B -> E
    # A is ni x nk, B is nk x nj, E is ni x nj
    # For each i in [0,ni), j in [0,nj):
    #   E[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]
    # A[i][k] = A + i*nk + k
    # B[k][j] = B + k*nj + j
    # E[i][j] = E + i*nj + j
    
    # Triple loop: i, j, k
    
    # I'll implement straightforward triple loops.
    # Let's use registers:
    # Loop counters: use rax for i, rcx for j, rdx for k (but I need rdx for F pointer)
    # Let me use different loop vars.
    # I'll use: 
    #   r12 = ni (loop limit for i)
    #   r13 = nj (loop limit for j, also stride for E rows)
    #   r14 = nk (loop limit for k, also stride for A rows)
    #   r15 = nl (used later)
    #   r8 = nm (used later)
    #   
    # For the first multiply (A*B->E):
    #   i loop: i = 0 to ni-1
    #   j loop: j = 0 to nj-1
    #   k loop: k = 0 to nk-1
    #   
    # I'll use rax for i, rcx for j, rdx for k (temporarily)
    # But I need to preserve rdx (F pointer), rcx (B pointer), etc.
    # Let me save/restore or use different regs.
    
    # Strategy: use rax, rcx, rdx as loop counters, and save/restore the pointers I need.
    # Actually, let me reorganize. I'll save all pointers in memory or in regs I don't need for loops.
    
    # Let me use:
    #   rax = i counter
    #   rcx = j counter  
    #   rdx = k counter
    # And keep pointers in:
    #   rbx = A base
    #   r11 = B base
    #   r9 = E base
    #   rsi = C base (save for later)
    #   rdi = D base (save for later)
    #   rdx = F base (conflict with k counter!)
    #   r10 = G base
    #
    # Problem: I need rdx for both F pointer and k counter.
    # Let me put F pointer in a saved register. I have rbx, r12-r15 saved.
    # Let me assign:
    #   rbx = A
    #   r12 = E (was ni, but I can reload ni from memory if needed)
    #   Actually, let me save sizes to memory or use a different approach.
    
    # New plan: store sizes in local variables on the stack, or just reload them.
    # Since ni, nj, nk, nl, nm are small relative to the work, let me store them in the local space.
    
    # Local space is at rsp (after sub $48). Let me use:
    # [rsp+0]  = ni
    # [rsp+8]  = nj
    # [rsp+16] = nk
    # [rsp+24] = nl
    # [rsp+32] = nm
    # [rsp+40] = temp
    
    mov     %r12, (%rsp)      # ni
    mov     %r13, 8(%rsp)     # nj
    mov     %r14, 16(%rsp)    # nk
    mov     %r15, 24(%rsp)    # nl
    mov     %r8, 32(%rsp)     # nm
    
    # Now free up r12-r15 and r8 for other uses
    # Pointers:
    #   rbx = A
    #   r11 = B
    #   r9 = E
    #   rsi = C
    #   rdi = D
    #   r10 = G
    #   Need F pointer: let me use r12 for F
    mov     %rdx, %r12        # r12 = F
    
    # Sizes:
    #   ni = (%rsp)
    #   nj = 8(%rsp)
    #   nk = 16(%rsp)
    #   nl = 24(%rsp)
    #   nm = 32(%rsp)
    
    # === First matrix multiply: E = A * B ===
    # A: ni x nk, B: nk x nj, E: ni x nj
    # Loop i from 0 to ni-1:
    #   Loop j from 0 to nj-1:
    #     acc = 0
    #     Loop k from 0 to nk-1:
    #       acc += A[i*nk+k] * B[k*nj+j]
    #     E[i*nj+j] = acc
    
    # Use rax = i, rcx = j, rdx = k
    # A row pointer: rbx + i*nk
    # B col: for each k, B[k*nj + j]
    # E: r9 + i*nj + j
    
    mov     $0, %rax          # i = 0
.L1_outer:
    # i = rax
    mov     %rax, %rcx        # j = 0
.L1_mid:
    # j = rcx
    xorpd   %xmm0, %xmm0      # acc = 0
    mov     $0, %rdx          # k = 0
    # A row base = rbx + i*nk
    mov     (%rsp), %r14      # nk
    imul    %r14, %rax        # rax = i*nk (temporary, will restore)
    lea     (%rbx,%r14,%rax), %r13  # r13 = A + i*nk (A row pointer)
    # Wait, I'm using rax for both i and the multiply. Let me be more careful.
    # Let me save i in a temp.
    # Actually let me restructure.
    
    # Let me redo this more carefully with explicit register usage.
    
    # I'll restart the implementation section.
    
    jmp .L_start_first_mult

.L_start_first_mult:
    # First mult: E = A * B
    # Pointers: rbx=A, r11=B, r9=E, r12=F (not used yet)
    # Sizes on stack
    
    mov     $0, %rax          # i = 0
.L2_i:
    cmp     (%rsp), %rax      # compare i with ni
    jge     .L2_done_i
    mov     $0, %rcx          # j = 0
.L2_j:
    cmp     8(%rsp), %rcx     # compare j with nj
    jge     .L2_done_j
    xorpd   %xmm0, %xmm0      # acc = 0
    mov     $0, %rdx          # k = 0
    # Compute A row base: A + i*nk
    mov     (%rsp), %r8       # ni (temp, we'll reload)
    # Actually, let me precompute i*nk
    mov     16(%rsp), %r8     # nk
    imul    %rax, %r8         # r8 = i*nk
    lea     (%rbx,%r8), %r13  # r13 = A row base
    
    mov     $0, %rdx          # k = 0
.L2_k:
    cmp     16(%rsp), %rdx    # compare k with nk
    jge     .L2_done_k
    # A[i][k] = A_row_base + k*8
    # B[k][j] = B + k*nj + j
    mov     8(%rsp), %r8      # nj
    imul    %rdx, %r8         # r8 = k*nj
    lea     (%r11,%r8), %r14  # r14 = B + k*nj
    lea     (%r14,%rcx,8), %r14  # r14 = B + k*nj + j
    lea     (%r13,%rdx,8), %r13  # r13 = A + i*nk + k
    
    movsd   (%r13), %xmm1     # xmm1 = A[i][k]
    movsd   (%r14), %xmm2     # xmm2 = B[k][j]
    mulsd   %xmm2, %xmm1      # xmm1 = A[i][k] * B[k][j]
    addsd   %xmm1, %xmm0      # acc += ...
    inc     %rdx
    jmp     .L2_k
.L2_done_k:
    # Store E[i][j] = acc
    mov     8(%rsp), %r8      # nj
    imul    %rax, %r8         # r8 = i*nj
    lea     (%r9,%r8), %r13   # r13 = E + i*nj
    lea     (%r13,%rcx,8), %r13  # r13 = E + i*nj + j
    movsd   %xmm0, (%r13)
    
    inc     %rcx
    jmp     .L2_j
.L2_done_j:
    inc     %rax
    jmp     .L2_i
.L2_done_i:
    
    # === Second matrix multiply: F = C * D ===
    # C: nj x nm, D: nm x nl, F: nj x nl
    # Pointers: rsi=C, rdi=D, r12=F
    # Sizes: nj=8(%rsp), nm=32(%rsp), nl=24(%rsp)
    
    mov     $0, %rax          # j = 0
.L3_j:
    cmp     8(%rsp), %rax     # compare j with nj
    jge     .L3_done_j
    mov     $0, %rcx          # l = 0
.L3_l:
    cmp     24(%rsp), %rcx    # compare l with nl
    jge     .L3_done_l
    xorpd   %xmm0, %xmm0      # acc = 0
    # Compute C row base: C + j*nm
    mov     32(%rsp), %r8     # nm
    imul    %rax, %r8         # r8 = j*nm
    lea     (%rsi,%r8), %r13  # r13 = C row base
    
    mov     $0, %rdx          # m = 0
.L3_m:
    cmp     32(%rsp), %rdx    # compare m with nm
    jge     .L3_done_m
    # C[j][m] = C_row_base + m*8
    # D[m][l] = D + m*nl + l
    mov     24(%rsp), %r8     # nl
    imul    %rdx, %r8         # r8 = m*nl
    lea     (%rdi,%r8), %r14  # r14 = D + m*nl
    lea     (%r14,%rcx,8), %r14  # r14 = D + m*nl + l
    lea     (%r13,%rdx,8), %r13  # r13 = C + j*nm + m
    
    movsd   (%r13), %xmm1     # xmm1 = C[j][m]
    movsd   (%r14), %xmm2     # xmm2 = D[m][l]
    mulsd   %xmm2, %xmm1      # xmm1 = C[j][m] * D[m][l]
    addsd   %xmm1, %xmm0      # acc += ...
    inc     %rdx
    jmp     .L3_m
.L3_done_m:
    # Store F[j][l] = acc
    mov     24(%rsp), %r8     # nl
    imul    %rax, %r8         # r8 = j*nl
    lea     (%r12,%r8), %r13  # r13 = F + j*nl
    lea     (%r13,%rcx,8), %r13  # r13 = F + j*nl + l
    movsd   %xmm0, (%r13)
    
    inc     %rcx
    jmp     .L3_l
.L3_done_l:
    inc     %rax
    jmp     .L3_j
.L3_done_j:
    
    # === Third matrix multiply: G = E * F ===
    # E: ni x nj, F: nj x nl, G: ni x nl
    # Pointers: r9=E, r12=F, r10=G
    # Sizes: ni=(%rsp), nj=8(%rsp), nl=24(%rsp)
    
    mov     $0, %rax          # i = 0
.L4_i:
    cmp     (%rsp), %rax      # compare i with ni
    jge     .L4_done_i
    mov     $0, %rcx          # l = 0
.L4_l:
    cmp     24(%rsp), %rcx    # compare l with nl
    jge     .L4_done_l
    xorpd   %xmm0, %xmm0      # acc = 0
    # Compute E row base: E + i*nj
    mov     8(%rsp), %r8      # nj
    imul    %rax, %r8         # r8 = i*nj
    lea     (%r9,%r8), %r13   # r13 = E row base
    
    mov     $0, %rdx          # j = 0
.L4_j:
    cmp     8(%rsp), %rdx     # compare j with nj
    jge     .L4_done_j
    # E[i][j] = E_row_base + j*8
    # F[j][l] = F + j*nl + l
    mov     24(%rsp), %r8     # nl
    imul    %rdx, %r8         # r8 = j*nl
    lea     (%r12,%r8), %r14  # r14 = F + j*nl
    lea     (%r14,%rcx,8), %r14  # r14 = F + j*nl + l
    lea     (%r13,%rdx,8), %r13  # r13 = E + i*nj + j
    
    movsd   (%r13), %xmm1     # xmm1 = E[i][j]
    movsd   (%r14), %xmm2     # xmm2 = F[j][l]
    mulsd   %xmm2, %xmm1      # xmm1 = E[i][j] * F[j][l]
    addsd   %xmm1, %xmm0      # acc += ...
    inc     %rdx
    jmp     .L4_j
.L4_done_j:
    # Store G[i][l] = acc
    mov     24(%rsp), %r8     # nl
    imul    %rax, %r8         # r8 = i*nl
    lea     (%r10,%r8), %r13  # r13 = G + i*nl
    lea     (%r13,%rcx,8), %r13  # r13 = G + i*nl + l
    movsd   %xmm0, (%r13)
    
    inc     %rcx
    jmp     .L4_l
.L4_done_l:
    inc     %rax
    jmp     .L4_i
.L4_done_i:
    
    # Epilogue
    add     $48, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.size mm3, .-mm3
