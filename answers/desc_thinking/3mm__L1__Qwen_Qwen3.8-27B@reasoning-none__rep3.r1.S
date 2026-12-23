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
    push %r10
    push %r11
    sub $0, %rsp

    # Arguments:
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # rcx = nl
    # r8  = nm
    # r9  = E
    # [rsp+40] = A
    # [rsp+48] = B
    # [rsp+56] = F
    # [rsp+64] = C
    # [rsp+72] = D
    # [rsp+80] = G

    mov 40(%rsp), %rax      # A
    mov 48(%rsp), %rbx      # B
    mov 56(%rsp), %rcx      # F (clobbers rcx which had nl, but we save nl)
    mov 64(%rsp), %r10      # C
    mov 72(%rsp), %r11      # D
    mov 80(%rsp), %r8       # wait, r8 = nm, and G is at [rsp+80]
    # Let me redo. After 8 pushes, the stack is:
    # rsp+0: r11
    # rsp+8: r10
    # rsp+16: r15
    # rsp+24: r14
    # rsp+32: r13
    # rsp+40: r12
    # rsp+48: rbx
    # rsp+56: rbp
    # rsp+64: A (first stack arg)
    # rsp+72: B
    # rsp+80: F
    # rsp+88: C
    # rsp+96: D
    # rsp+104: G

    # Let me start over with a cleaner approach

    # Actually, let me just save all arguments to memory and use local variables

mm3:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %r10
    push %r11
    sub $16, %rsp

    # At this point, stack layout (from rsp):
    # [rsp+16] = r11
    # [rsp+24] = r10
    # [rsp+32] = r15
    # [rsp+40] = r14
    # [rsp+48] = r13
    # [rsp+56] = r12
    # [rsp+64] = rbx
    # [rsp+72] = rbp
    # [rsp+80] = A
    # [rsp+88] = B
    # [rsp+96] = F
    # [rsp+104] = C
    # [rsp+112] = D
    # [rsp+120] = G

    # Save all args to local slots
    mov %rdi, -8(%rbp)      # ni
    mov %rsi, -16(%rbp)     # nj
    mov %rdx, -24(%rbp)     # nk
    mov %rcx, -32(%rbp)     # nl
    mov %r8,  -40(%rbp)     # nm
    mov %r9,  -48(%rbp)     # E
    mov 80(%rsp), -56(%rbp)  # A
    mov 88(%rsp), -64(%rbp)  # B
    mov 96(%rsp), -72(%rbp)  # F
    mov 104(%rsp), -80(%rbp) # C
    mov 112(%rsp), -88(%rbp) # D
    mov 120(%rsp), -96(%rbp) # G

    # Load working registers
    mov -8(%rbp), %r12      # ni
    mov -16(%rbp), %r13     # nj
    mov -24(%rbp), %r14     # nk
    mov -32(%rbp), %r15     # nl
    mov -40(%rbp), %rbx     # nm
    mov -48(%rbp), %r10     # E
    mov -56(%rbp), %r11     # A
    mov -64(%rbp), %rax     # B
    mov -72(%rbp), %rcx     # F
    mov -80(%rbp), %r8      # C
    mov -88(%rbp), %r9      # D
    mov -96(%rbp), %r11     # wait, r11 already used for A

    # I have a conflict. Let me use different registers.
    # I'll use:
    # r12 = ni
    # r13 = nj
    # r14 = nk
    # r15 = nl
    # rbx = nm
    # r10 = E
    # r11 = A
    # rax = B
    # rcx = F
    # r8  = C
    # r9  = D
    # But I need G too. Let me use rdi for G (clobbered, that's ok)
    
    mov -96(%rbp), %rdi     # G

    # Now:
    # r12 = ni, r13 = nj, r14 = nk, r15 = nl, rbx = nm
    # r10 = E, r11 = A, rax = B, rcx = F, r8 = C, r9 = D, rdi = G

    # Phase 1: E = A * B
    # for i = 0..ni-1:
    #   for j = 0..nj-1:
    #     for k = 0..nk-1:
    #       E[i*nj+j] += A[i*nk+k] * B[k*nj+j]

    xor %rsi, %rsi          # i = 0
.p1_i:
    cmp %r12, %rsi
    jge .p1_done
    xor %rdx, %rdx          # j = 0
.p1_j:
    cmp %r13, %rdx
    jge .p1_jdone
    xorps %xmm1, %xmm1      # acc = 0
    xor %r10, %r10          # k = 0  -- wait, r10 = E. I need a different reg.
    
    # I'll use rsi for i, rdx for j, and rax for k? No, rax = B.
    # Let me use: i in rsi, j in rdx, k in r8? No, r8 = C.
    # I need 3 counter registers. I have: rsi, rdx, and... I can use r10 temporarily? No, it holds E.
    # Let me save E, A, B, F, C, D, G to memory and use all general registers freely.

    # Actually, a cleaner approach: save all pointers to the stack and use general purpose registers for counters and computation.

    # Let me restart with a cleaner strategy:
    # Save all to stack, use rdi, rsi, rdx, rcx, r8-r11, r12-r15 for loops and temp.
    # Pointers are on stack, loaded as needed.

    # I'll just use the local memory slots for everything.

    # Let me write it out carefully.

    # I'll use these registers:
    # rsi = i counter
    # rdx = j counter  
    # r10 = k counter
    # rax, rcx = temp for index computation
    # r11 = base A, r8 = base B, etc. loaded each iteration or kept

    # For efficiency, I'll precompute base pointers for each row.

    # Phase 1: E = A * B
    mov $0, %rsi            # i
.p1_i:
    cmp %r12, %rsi
    jge .p1_done
    # For this i, compute base_A = A + i*nk
    mov -56(%rbp), %rax     # A
    imul %r14, %rax, %rax   # rax = i * nk -- wait, rax = A, need to multiply index
    # Let me do: index = i * nk
    mov %rsi, %rax
    imul %r14, %rax         # rax = i * nk
    lea (%r11, %rax, 8), %r11  # r11 = A + i*nk -- but r11 holds A base. Let me use a different reg.

    # I think I'm overcomplicating. Let me just use straightforward index computation each time.
    # It's slower but correct.

    mov $0, %rsi            # i
.p1_i:
    cmp %r12, %rsi
    jge .p1_done
    mov $0, %rdx            # j
.p1_j:
    cmp %r13, %rdx
    jge .p1_jdone
    xorps %xmm1, %xmm1      # acc = 0.0
    mov $0, %r10            # k
.p1_k:
    cmp %r14, %r10
    jge .p1_kdone
    # idx_a = i * nk + k
    mov %rsi, %rax
    imul %r14, %rax
    add %r10, %rax
    mov -56(%rbp), %rcx     # A
    movsd (%rcx, %rax, 8), %xmm2
    # idx_b = k * nj + j
    mov %r10, %rax
    imul %r13, %rax
    add %rdx, %rax
    mov -64(%rbp), %rcx     # B
    movsd (%rcx, %rax, 8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    inc %r10
    jmp .p1_k
.p1_kdone:
    # store to E[i*nj + j]
    mov %rsi, %rax
    imul %r13, %rax
    add %rdx, %rax
    mov -48(%rbp), %rcx     # E
    movsd %xmm1, (%rcx, %rax, 8)
    inc %rdx
    jmp .p1_j
.p1_jdone:
    inc %rsi
    jmp .p1_i
.p1_done:

    # Phase 2: F = C * D
    # C: nj x nm, D: nm x nl, F: nj x nl
    mov $0, %rsi            # i (0 to nj-1)
.p2_i:
    cmp %r13, %rsi
    jge .p2_done
    mov $0, %rdx            # j (0 to nl-1)
.p2_j:
    cmp %r15, %rdx
    jge .p2_jdone
    xorps %xmm1, %xmm1
    mov $0, %r10            # k (0 to nm-1)
.p2_k:
    cmp %rbx, %r10
    jge .p2_kdone
    # idx_c = i * nm + k
    mov %rsi, %rax
    imul %rbx, %rax
    add %r10, %rax
    mov -80(%rbp), %rcx     # C
    movsd (%rcx, %rax, 8), %xmm2
    # idx_d = k * nl + j
    mov %r10, %rax
    imul %r15, %rax
    add %rdx, %rax
    mov -88(%rbp), %rcx     # D
    movsd (%rcx, %rax, 8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    inc %r10
    jmp .p2_k
.p2_kdone:
    # store to F[i*nl + j]
    mov %rsi, %rax
    imul %r15, %rax
    add %rdx, %rax
    mov -72(%rbp), %rcx     # F
    movsd %xmm1, (%rcx, %rax, 8)
    inc %rdx
    jmp .p2_j
.p2_jdone:
    inc %rsi
    jmp .p2_i
.p2_done:

    # Phase 3: G = E * F
    # E: ni x nj, F: nj x nl, G: ni x nl
    mov $0, %rsi            # i (0 to ni-1)
.p3_i:
    cmp %r12, %rsi
    jge .p3_done
    mov $0, %rdx            # j (0 to nl-1)
.p3_j:
    cmp %r15, %rdx
    jge .p3_jdone
    xorps %xmm1, %xmm1
    mov $0, %r10            # k (0 to nj-1)
.p3_k:
    cmp %r13, %r10
    jge .p3_kdone
    # idx_e = i * nj + k
    mov %rsi, %rax
    imul %r13, %rax
    add %r10, %rax
    mov -48(%rbp), %rcx     # E
    movsd (%rcx, %rax, 8), %xmm2
    # idx_f = k * nl + j
    mov %r10, %rax
    imul %r15, %rax
    add %rdx, %rax
    mov -72(%rbp), %rcx     # F
    movsd (%rcx, %rax, 8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    inc %r10
    jmp .p3_k
.p3_kdone:
    # store to G[i*nl + j]
    mov %rsi, %rax
    imul %r15, %rax
    add %rdx, %rax
    mov -96(%rbp), %rcx     # G
    movsd %xmm1, (%rcx, %rax, 8)
    inc %rdx
    jmp .p3_j
.p3_jdone:
    inc %rsi
    jmp .p3_i
.p3_done:

    # Epilogue
    add $16, %rsp
    pop %r11
    pop %r10
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size mm3, .-mm3
