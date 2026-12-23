    .text
    .globl mm3
    .type mm3, @function

mm3:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $32, %rsp

    # Save arguments to local variables
    # Original register args: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    # Stack args: [rsp+16+8]=A, etc. But after pushes, need to account for that.
    # 6 pushes = 48 bytes. sub $32 = 32 bytes. Total from original rsp = 80.
    # So from current rsp:
    # [rsp+88] = A, [rsp+96] = B, [rsp+104] = F, [rsp+112] = C, [rsp+120] = D, [rsp+128] = G
    
    # Save to local vars
    mov %rdi, -8(%rbp)    # ni
    mov %rsi, -16(%rbp)   # nj
    mov %rdx, -24(%rbp)   # nk
    mov %rcx, -32(%rbp)   # nl
    mov %r8,  -40(%rbp)   # nm
    mov %r9,  -48(%rbp)   # E
    mov 88(%rsp), -56(%rbp)  # A
    mov 96(%rsp), -64(%rbp)  # B
    mov 104(%rsp), -72(%rbp) # F
    mov 112(%rsp), -80(%rbp) # C
    mov 120(%rsp), -88(%rbp) # D
    mov 128(%rsp), -96(%rbp) # G

    # Load into working registers
    mov -8(%rbp), %r12     # r12 = ni
    mov -16(%rbp), %r13    # r13 = nj
    mov -24(%rbp), %r14    # r14 = nk
    mov -32(%rbp), %r15    # r15 = nl
    mov -40(%rbp), %rbx    # rbx = nm
    mov -48(%rbp), %r10    # r10 = E
    mov -56(%rbp), %rax    # rax = A
    mov -64(%rbp), %rdx    # rdx = B
    mov -72(%rbp), %rcx    # rcx = F
    mov -80(%rbp), %r8     # r8 = C
    mov -88(%rbp), %r9     # r9 = D
    mov -96(%rbp), %r11    # r11 = G

    # Phase 1: E = A * B
    # A: ni x nk, B: nk x nj, E: ni x nj
    # E[i][j] = sum_k A[i][k] * B[k][j]
    
    xor %r14, %r14        # i = 0
.phase1_i:
    cmp %r12, %r14
    jge .phase1_done
    # i = r14
    xor %r13, %r13        # j = 0
.phase1_j:
    cmp %r13, %r13
    # j loop
    xor %r13, %r13
    cmp %r13, %r13
    # Let me redo this more carefully.
    
    # i loop: r14 goes 0 to ni-1
    # j loop: use a temp register, say %r13 but I need nj. Let me use %r13 for j counter and compare to stored nj.
    # But r13 = nj. I need a separate counter.
    
    # Let me use %r13 as j counter and compare to a saved nj. But I stored nj in -16(%rbp).
    # Let me load nj into a separate reg. I'll use %r13 for nj and use a local for j counter.
    
    # Actually, let me use the following:
    # %r12 = ni, %r14 = nk, %r15 = nl, %rbx = nm
    # I'll use %r13 for nj (loaded once)
    # For loop counters, I'll use other regs or reload from memory.
    
    # Let me just use simple nested loops with the counters in registers I don't need for data.
    # I'll use: i in %r14 (but r14=nk, I need it). 
    # Let me use: i in %rax? No, rax=A.
    # Let me just use the approach of loading/storing counters.
    
    # For simplicity, I'll use:
    # i: I'll increment a counter, say use %r13 for i (but r13=nj). 
    # Let me save nj to memory and use r13 for i counter.
    
    # This is getting complicated. Let me just use a straightforward approach
    # with all counters on the stack or in dedicated regs.
    
    # I'll use:
    # %r12 = ni (constant throughout)
    # %r13 = nj (constant throughout) 
    # %r14 = nk (constant throughout)
    # %r15 = nl (constant throughout)
    # %rbx = nm (constant throughout)
    # And for counters, I'll use temporary regs that I save/restore.
    # Or I'll just use the fact that I can reuse regs that hold pointers in inner loops.
    
    # Let me use %rax for A pointer (but I need to compute A[i][k] = A + i*nk + k)
    # So I need ni, nk for indexing. I have those in r12, r14.
    
    # For the i loop, I'll use %r13 as the counter (temporarily, saving nj).
    # Actually, let me just use a different approach: use the index values directly.
    
    # Let me define:
    # Phase 1:
    # for i = 0 to ni-1:
    #   for j = 0 to nj-1:
    #     acc = 0.0
    #     for k = 0 to nk-1:
    #       acc += A[i*nk+k] * B[k*nj+j]
    #     E[i*nj+j] = acc
    
    # I'll use:
    # i: %r13 (save/restore nj around it, or just reload nj from -16(%rbp))
    # j: %r14 (save/restore nk around it, or reload from -24(%rbp))
    # k: %r15 (save/restore nl around it, or reload from -32(%rbp))
    
    # Since I have all constants in memory, I can just reload them.
    
    # Let me do this:
    
    mov $0, %r13          # i = 0
.phase1_i:
    cmp %r12, %r13
    jge .phase1_done
    mov $0, %r14          # j = 0
.phase1_j:
    cmp -16(%rbp), %r14   # compare j to nj
    jge .phase1_jdone
    # k loop
    xorps %xmm1, %xmm1    # acc = 0
    mov $0, %r15          # k = 0
.phase1_k:
    cmp -24(%rbp), %r15   # compare k to nk
    jge .phase1_kdone
    # A[i*nk + k]
    lea (%r13, %r14, 8), %rax  # i*nk -- wait, r14=j not nk. I'm confused.
    
    # Let me use:
    # i in %r13
    # j in %r14  
    # k in %r15
    # nk in -24(%rbp), nj in -16(%rbp)
    
    # A[i][k] = A + i*nk + k. i is in r13, nk from memory.
    # I need to compute i*nk. Let me load nk into a reg.
    
    # This is getting messy with all the register pressure. Let me just use a simpler
    # approach: compute base pointers.
    
    # For row i of A: base_A = A + i*nk
    # For row i of E: base_E = E + i*nj
    # For col j of B: B[k][j] = B + k*nj + j, so for fixed j, stride is nj.
    
    # Let me compute:
    # row_A = rax + r13 * r14(nk)  -- but r14 is j. I need nk in a reg.
    
    # OK let me just load nk into a register I'll clobber.
    
    # I'll use %rax for temporary computation since I can reload A.
    
    # Let me redo this more carefully. I'll just write it out.
    
    # Actually, for clarity and correctness, let me just use a very simple approach
    # where I compute each index with lea and use scalar loads.
    
    # Phase 1:
    mov $0, %r13              # i
.phase1_i:
    cmp %r12, %r13            # i < ni?
    jge .phase1_done
    mov $0, %r14              # j
.phase1_j:
    cmp -16(%rbp), %r14       # j < nj?
    jge .phase1_jdone
    # acc = 0
    xorps %xmm1, %xmm1
    mov $0, %r15              # k
.phase1_k:
    cmp -24(%rbp), %r15       # k < nk?
    jge .phase1_kdone
    # load A[i*nk + k]
    mov -24(%rbp), %rax       # nk
    imul %r13, %rax           # rax = i*nk
    add %r15, %rax            # rax = i*nk + k
    mov -56(%rbp), %rcx       # A
    movsd (%rcx, %rax, 8), %xmm2
    # load B[k*nj + j]
    mov -16(%rbp), %rax       # nj
    imul %r15, %rax           # rax = k*nj
    add %r14, %rax            # rax = k*nj + j
    mov -64(%rbp), %rcx       # B
    movsd (%rcx, %rax, 8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1        # acc += A*B
    inc %r15
    jmp .phase1_k
.phase1_kdone:
    # store E[i*nj + j]
    mov -16(%rbp), %rax       # nj
    imul %r13, %rax           # rax = i*nj
    add %r14, %rax            # rax = i*nj + j
    mov -48(%rbp), %rcx       # E
    movsd %xmm1, (%rcx, %rax, 8)
    inc %r14
    jmp .phase1_j
.phase1_jdone:
    inc %r13
    jmp .phase1_i
.phase1_done:

    # Phase 2: F = C * D
    # C: nj x nm, D: nm x nl, F: nj x nl
    # F[i][j] = sum_k C[i][k] * D[k][j]
    
    mov $0, %r13              # i (0 to nj-1)
.phase2_i:
    cmp -16(%rbp), %r13       # i < nj?
    jge .phase2_done
    mov $0, %r14              # j (0 to nl-1)
.phase2_j:
    cmp -32(%rbp), %r14       # j < nl?
    jge .phase2_jdone
    xorps %xmm1, %xmm1
    mov $0, %r15              # k (0 to nm-1)
.phase2_k:
    cmp -40(%rbp), %r15       # k < nm?
    jge .phase2_kdone
    # C[i*nm + k]
    mov -40(%rbp), %rax       # nm
    imul %r13, %rax
    add %r15, %rax
    mov -80(%rbp), %rcx       # C
    movsd (%rcx, %rax, 8), %xmm2
    # D[k*nl + j]
    mov -32(%rbp), %rax       # nl
    imul %r15, %rax
    add %r14, %rax
    mov -88(%rbp), %rcx       # D
    movsd (%rcx, %rax, 8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    inc %r15
    jmp .phase2_k
.phase2_kdone:
    # F[i*nl + j]
    mov -32(%rbp), %rax       # nl
    imul %r13, %rax
    add %r14, %rax
    mov -72(%rbp), %rcx       # F
    movsd %xmm1, (%rcx, %rax, 8)
    inc %r14
    jmp .phase2_j
.phase2_jdone:
    inc %r13
    jmp .phase2_i
.phase2_done:

    # Phase 3: G = E * F
    # E: ni x nj, F: nj x nl, G: ni x nl
    # G[i][j] = sum_k E[i][k] * F[k][j]
    
    mov $0, %r13              # i (0 to ni-1)
.phase3_i:
    cmp %r12, %r13            # i < ni?
    jge .phase3_done
    mov $0, %r14              # j (0 to nl-1)
.phase3_j:
    cmp -32(%rbp), %r14       # j < nl?
    jge .phase3_jdone
    xorps %xmm1, %xmm1
    mov $0, %r15              # k (0 to nj-1)
.phase3_k:
    cmp -16(%rbp), %r15       # k < nj?
    jge .phase3_kdone
    # E[i*nj + k]
    mov -16(%rbp), %rax       # nj
    imul %r13, %rax
    add %r15, %rax
    mov -48(%rbp), %rcx       # E
    movsd (%rcx, %rax, 8), %xmm2
    # F[k*nl + j]
    mov -32(%rbp), %rax       # nl
    imul %r15, %rax
    add %r14, %rax
    mov -72(%rbp), %rcx       # F
    movsd (%rcx, %rax, 8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    inc %r15
    jmp .phase3_k
.phase3_kdone:
    # G[i*nl + j]
    mov -32(%rbp), %rax       # nl
    imul %r13, %rax
    add %r14, %rax
    mov -96(%rbp), %rcx       # G
    movsd %xmm1, (%rcx, %rax, 8)
    inc %r14
    jmp .phase3_j
.phase3_jdone:
    inc %r13
    jmp .phase3_i
.phase3_done:

    # Epilogue
    add $32, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size mm3, .-mm3
