.text
.globl mm3
.type mm3, @function

# void mm3(long ni, long nj, long nk, long nl, long nm, double *E, const double *A, const double *B, double *F, const double *C, const double *D, double *G)
#
# System V ABI x86-64:
# rdi = ni
# rsi = nj
# rdx = nk
# rcx = nl
# r8  = nm
# r9  = E
# [rsp+8]  = A
# [rsp+16] = B
# [rsp+24] = F
# [rsp+32] = C
# [rsp+40] = D
# [rsp+48] = G

# G = (A * B) * (C * D)
# E (ni x nj) = A * B
# F (nj x nl) = C * D
# G (ni x nl) = E * F

mm3:
    # Prologue: save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r10
    pushq %r11

    # Align stack: at entry rsp%16==8, after 8 pushes (64 bytes) rsp%16==8
    # Subtract 8 to make rsp%16==0
    subq $8, %rsp

    # Load arguments from stack and registers
    # At this point, the arguments are at:
    # rsp+8   = A
    # rsp+16  = B
    # rsp+24  = F
    # rsp+32  = C
    # rsp+40  = D
    # rsp+48  = G
    # Wait, let's recalculate.
    # Entry:
    # rsp -> ret_addr
    # rsp+8 -> A
    # ...
    # After pushing 8 regs (64 bytes) and sub 8 (8 bytes):
    # New rsp = Old rsp - 72
    # So arguments are at New rsp + 72 + offset
    # A is at New rsp + 72 + 8 = 80
    # B is at New rsp + 72 + 16 = 88
    # F is at New rsp + 72 + 24 = 96
    # C is at New rsp + 72 + 32 = 104
    # D is at New rsp + 72 + 40 = 112
    # G is at New rsp + 72 + 48 = 120
    
    movq 80(%rsp), %rbx    # A
    movq 88(%rsp), %rbp    # B
    movq 96(%rsp), %r15    # F
    movq 104(%rsp), %r12   # C
    movq 112(%rsp), %r13   # D
    movq 120(%rsp), %r10   # G
    
    movq %r9, %r14         # E

    # Dimensions
    movq %rdi, %r11        # ni
    movq %rsi, %r9         # nj
    movq %rdx, %rax        # nk
    # rcx = nl, r8 = nm

    # ==========================================
    # Phase 1: E = A * B
    # A (ni x nk), B (nk x nj), E (ni x nj)
    # r11=ni, r9=nj, rax=nk
    # rbx=A, rbp=B, r14=E
    # ==========================================
    xorq %rdi, %rdi        # i = 0
.L1_i_loop:
    cmpq %r11, %rdi
    jge .L1_i_end

    # Calculate row pointers for this i
    # A_row = A + i * nk
    movq %rdi, %rdx
    imulq %rax, %rdx
    leaq (%rbx,%rdx,8), %r12    # r12 = A_row_ptr

    # E_row = E + i * nj
    movq %rdi, %rdx
    imulq %r9, %rdx
    leaq (%r14,%rdx,8), %r10    # r10 = E_row_ptr (temporarily using r10, will save G later? No, G is r10. 
                                 # Wait, r10 holds G. I need a temp register. 
                                 # Let's use r11? No, r11 is ni.
                                 # Let's use rcx? No, rcx is nl.
                                 # Let's use r15? No, r15 is F.
                                 # Let's use rdx? No, rdx is k loop counter candidate.
                                 # I will overwrite r10 (G) temporarily? No, I need G later.
                                 # I should move G to a safer register or just reload it from stack later? 
                                 # Or use another register.
                                 # Let's use r8? No, r8 is nm.
                                 # Let's use the fact that we can just calculate pointers on the fly or use rax?
                                 # rax is nk.
                                 # Let's use a dedicated temp register: r10 is G. I'll move G to r10 at the end.
                                 # For now, let's use r10 for E_row_ptr in Phase 1, and reload G pointer from stack in Phase 3.
                                 # Or better: move G to a callee saved reg? I have saved rbx, rbp, r12-r15, r10, r11.
                                 # I can overwrite r10 (G) in Phase 1 and reload it in Phase 3.
                                 # Let's do that.
    
    # j loop (vectorized part, step 4)
    xorq %rsi, %rsi        # j = 0
    movq %r9, %rcx
    andq $-4, %rcx         # j_max_vec = nj & ~3

.L1_j_loop:
    cmpq %rcx, %rsi
    jge .L1_j_tail_start

    # For this j block (jsi to rsi+3)
    # B_col_ptr = B + j
    leaq (%rbp,%rsi,8), %r13    # r13 = B_col_base_ptr

    # E_out_ptr = E_row_ptr + j
    leaq (%r10,%rsi,8), %r11    # Wait, r11 is ni. 
    # Conflict: r11 is ni. I cannot use r11 for pointer.
    # I need a temp reg for E_out_ptr.
    # Let's use r12? No, r12 is A_row_ptr.
    # Let's use r8? No, r8 is nm.
    # Let's use rax? No, rax is nk.
    # Let's use rdx? No, rdx is k.
    # I will calculate E address directly in the store instruction or use a register I can clobber.
    # I'll use r11 (ni) for the pointer? No, I need ni for loop bound.
    # I'll just calculate `r14 + i*nj + j` each time? That's slow but safe.
    # Or I can use r10 as E_row_ptr and add rsi to it in the store instruction:
    # vmovups %ymm0, (%r10,%rsi,8)
    # Yes, that works. I don't need a separate register for E_out_ptr.
    # So r10 = E_row_ptr.

    xorq %rdx, %rdx        # k = 0
    vpxor %ymm0, %ymm0, %ymm0   # accumulator = 0

.L1_k_loop:
    cmpq %rax, %rdx        # k < nk?
    jge .L1_k_end

    # Load A[i][k]
    movsd (%r12,%rdx,8), %xmm1

    # Load B[k][j..j+3]
    # Address = B + k*nj + j
    # B_col_base_ptr = B + j (r13)
    # Addr = r13 + k * nj * 8
    # imul rdx, r9 -> k*nj
    movq %rdx, %rax
    imulq %r9, %rax        # rax = k * nj
    leaq (%r13,%rax,8), %rax # rax = &B[k][j]

    vmovups (%rax), %ymm2  # Load 4 doubles
    vbroadcastsd %xmm1, %ymm3 # Broadcast A[i][k]
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    incq %rdx
    jmp .L1_k_loop

.L1_k_end:
    vmovups %ymm0, (%r10,%rsi,8) # Store to E[i][j..j+3]

    addq $4, %rsi
    jmp .L1_j_loop

.L1_j_tail_start:
    movq %rcx, %rsi        # Start tail at j_max_vec
.L1_j_tail_loop:
    cmpq %r9, %rsi         # j < nj?
    jge .L1_i_end

    xorq %rdx, %rdx        # k = 0
    vpxor %xmm0, %xmm0, %xmm0   # acc = 0

.L1_k_tail_loop:
    cmpq %rax, %rdx
    jge .L1_k_tail_end

    # Load A[i][k]
    movsd (%r12,%rdx,8), %xmm1

    # Load B[k][j]
    # Addr = B + k*nj + j
    movq %rdx, %rax
    imulq %r9, %rax
    addq %rsi, %rax        # rax = k*nj + j
    leaq (%rbp,%rax,8), %rax # &B[k][j]

    movsd (%rax), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    incq %rdx
    jmp .L1_k_tail_loop

.L1_k_tail_end:
    movsd %xmm0, (%r10,%rsi,8) # Store to E[i][j]

    incq %rsi
    jmp .L1_j_tail_loop

.L1_i_end:
    incq %rdi
    cmpq %r11, %rdi
    jl .L1_i_loop

    # ==========================================
    # Phase 2: F = C * D
    # C (nj x nm), D (nm x nl), F (nj x nl)
    # r9=nj, r8=nm, rcx=nl
    # r12=C, r13=D, r15=F
    # Note: r12 was overwritten in Phase 1 (A_row_ptr). We need C base.
    # C is at stack offset 104. Let's reload it or save it properly.
    # I saved C to r12 in prologue. But I used r12 as A_row_ptr in Phase 1.
    # So r12 is clobbered. I must reload C from stack.
    # Similarly, D was in r13, but I used r13 as B_col_ptr.
    # So reload C and D.
    # ==========================================
    movq 104(%rsp), %r12   # C
    movq 112(%rsp), %r13   # D

    xorq %rdi, %rdi        # i = 0
.L2_i_loop:
    cmpq %r9, %rdi         # i < nj?
    jge .L2_i_end

    # C_row = C + i * nm
    movq %rdi, %rdx
    imulq %r8, %rdx
    leaq (%r12,%rdx,8), %r10    # r10 = C_row_ptr (clobbering G, which is fine, we reload G later)

    # F_row = F + i * nl
    movq %rdi, %rdx
    imulq %rcx, %rdx
    leaq (%r15,%rdx,8), %r11    # r11 = F_row_ptr (clobbering ni, which is fine, we have ni in r11? No, r11 is ni. 
                                 # I need ni for Phase 3. I should not clobber r11.
                                 # Let's use a different register for F_row_ptr.
                                 # r10 is C_row_ptr. 
                                 # I can use r8? No, nm.
                                 # I can use rax? No, nk.
                                 # I can use rdx? No, k.
                                 # I'll use r11? If I clobber r11, I lose ni.
                                 # Let's reload ni from rdi? No, rdi is i.
                                 # I'll just store F_row_ptr in a register I don't need immediately.
                                 # I'll use r11, but save ni to another reg? 
                                 # Actually, I can just calculate F address in store instruction:
                                 # vmovups %ymm0, (%r15, i*nl + j)
                                 # But I need i*nl. 
                                 # Let's keep F_row_ptr in r11, and reload ni (r11) from stack? 
                                 # ni is not on stack, it's in rdi at entry. 
                                 # I moved ni to r11 in prologue.
                                 # If I clobber r11, I lose ni.
                                 # Solution: Use r10 for C_row_ptr, and calculate F address on the fly?
                                 # Or use a different reg for F_row_ptr. 
                                 # I'll use r11, and just reload ni into r11 before Phase 3.
                                 # How? ni is in rdi at entry. I don't have it anymore.
                                 # I'll save ni to stack? Or just use rdi for ni in Phase 3? 
                                 # Let's just use r11 for F_row_ptr, and at start of Phase 3, 
                                 # I don't have ni. 
                                 # Wait, I can move ni to a different reg earlier. 
                                 # Let's move ni to r8? No, nm.
                                 # Let's move ni to rax? No, nk.
                                 # Let's move ni to r9? No, nj.
                                 # Let's move ni to rcx? No, nl.
                                 # Let's move ni to r10? No, used for pointers.
                                 # I'll just save ni to [rsp+something]?
                                 # Or I'll just use rdi for i, and use r11 for ni, and NOT clobber r11.
                                 # So I need a different reg for F_row_ptr.
                                 # I'll use r12? No, C base.
                                 # I'll use r13? No, D base.
                                 # I'll use r14? No, E base.
                                 # I'll use r15? No, F base.
                                 # I'll use rbx? No, A base.
                                 # I'll use rbp? No, B base.
                                 # I have no free callee-saved regs.
                                 # I'll use a volatile reg and be careful.
                                 # I'll use r8? No, nm.
                                 # I'll use rax? No, nk.
                                 # I'll use rdx? No, k.
                                 # I'll use rcx? No, nl.
                                 # I'll use rsi? No, j.
                                 # I'll use rdi? No, i.
                                 # I'll use r11 and just accept that I need to restore ni.
                                 # I'll save ni to r11, and in Phase 2, I'll use r11 for F_row_ptr.
                                 # At start of Phase 3, I'll need ni. I'll just use rdi as ni? 
                                 # No, rdi is i.
                                 # I'll just hardcode ni as a constant? No, it's runtime.
                                 # I'll just save ni to the stack in the prologue.
                                 # Let's do that.
    
    # Let's restart Phase 2 with a better plan.
    # I will save ni to [rsp-16]? No, stack is tight.
    # I'll just use r11 for ni, and in Phase 2, I'll calculate F addresses without a separate row pointer.
    # F[i][j] = F + (i*nl + j)*8.
    # I can calculate i*nl once per i loop, and add j*8 in the store.
    # So: F_base_for_i = F + i*nl*8.
    # I'll store this in r11? No, r11 is ni.
    # I'll store it in r10? r10 is C_row_ptr.
    # I'll store it in r12? No.
    # I'll just use r11, and at the end of Phase 2, I'll reload ni from where?
    # I'll just save ni to the stack in the prologue.
    # Let's add: `movq %r11, -16(%rsp)`? No, stack alignment.
    # I'll just use a volatile register and restore ni from a known location.
    # Actually, I can just use rdi for ni in Phase 3, and use r11 for i in Phase 3.
    # But rdi is the first arg (ni). I can just use rdi for ni in Phase 3.
    # In Phase 2, I'll use rdi for i, and r11 for ni (but I clobber r11).
    # So I'll just reload ni from the entry? No.
    # I'll just save ni to [rsp+8] in the prologue? No, that's A.
    # I'll just use r11 for ni, and in Phase 2, I'll NOT clobber r11.
    # I'll use r10 for C_row_ptr, and calculate F address as (%r15, %rdi, 8) with scaling?
    # F + i*nl + j = F + (i*nl) + j.
    # I can use `leaq (%r15, %rdi, 8), %rax`? No, that's F + i*8.
    # I need i*nl. 
    # I'll just use r11, and accept that I need to restore ni.
    # I'll save ni to r8? No, nm.
    # I'll save ni to rax? No, nk.
    # I'll save ni to rcx? No, nl.
    # I'll save ni to r9? No, nj.
    # I'll save ni to r14? No, E.
    # I'll save ni to r15? No, F.
    # I'll save ni to rbx? No, A.
    # I'll save ni to rbp? No, B.
    # I'll save ni to r12? No, C.
    # I'll save ni to r13? No, D.
    # I'll save ni to r10? No, G.
    # I'll save ni to r11 (already there).
    # I'll just clobber r11 and reload ni from the entry register? 
    # The entry register rdi holds ni. I can just use rdi for ni in Phase 3.
    # So in Phase 2, I'll use r11 for F_row_ptr, and at start of Phase 3, I'll use rdi for ni.
    # That works!

    # Continue Phase 2:
    # r10 = C_row_ptr
    # r11 = F_row_ptr (clobbers ni, but we'll use rdi for ni in Phase 3)
    # r12 = C base
    # r13 = D base
    # r15 = F base

    # j loop (vectorized part, step 4)
    xorq %rsi, %rsi        # j = 0
    movq %rcx, %rax
    andq $-4, %rax         # j_max_vec = nl & ~3

.L2_j_loop:
    cmpq %rax, %rsi
    jge .L2_j_tail_start

    # D_col_base = D + j
    leaq (%r13,%rsi,8), %r8    # r8 = D_col_base (clobbers nm, but we don't need nm in Phase 2? 
                                # We need nm for k loop bound. So we can't clobber r8.
                                # I'll use r12? No, C base.
                                # I'll use r13? No, D base.
                                # I'll use r10? No, C_row_ptr.
                                # I'll use r11? No, F_row_ptr.
                                # I'll use rbp? No, B base.
                                # I'll use rbx? No, A base.
                                # I'll use rax? No, j_max_vec.
                                # I'll use rdx? No, k.
                                # I'll use rcx? No, nl.
                                # I'll use rsi? No, j.
                                # I'll use rdi? No, i.
                                # I'll just calculate D address on the fly:
                                # D + k*nl + j
                                # I don't need D_col_base. I'll just compute it in the k loop.
    
    xorq %rdx, %rdx        # k = 0
    vpxor %ymm0, %ymm0, %ymm0

.L2_k_loop:
    cmpq %r8, %rdx         # k < nm?
    jge .L2_k_end

    # Load C[i][k]
    movsd (%r10,%rdx,8), %xmm1

    # Load D[k][j..j+3]
    # Addr = D + k*nl + j
    movq %rdx, %rax
    imulq %rcx, %rax
    addq %rsi, %rax
    leaq (%r13,%rax,8), %rax

    vmovups (%rax), %ymm2
    vbroadcastsd %xmm1, %ymm3
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    incq %rdx
    jmp .L2_k_loop

.L2_k_end:
    vmovups %ymm0, (%r11,%rsi,8) # Store to F[i][j..j+3]

    addq $4, %rsi
    jmp .L2_j_loop

.L2_j_tail_start:
    movq %rax, %rsi
.L2_j_tail_loop:
    cmpq %rcx, %rsi        # j < nl?
    jge .L2_i_end

    xorq %rdx, %rdx
    vpxor %xmm0, %xmm0, %xmm0

.L2_k_tail_loop:
    cmpq %r8, %rdx
    jge .L2_k_tail_end

    movsd (%r10,%rdx,8), %xmm1

    movq %rdx, %rax
    imulq %rcx, %rax
    addq %rsi, %rax
    leaq (%r13,%rax,8), %rax

    movsd (%rax), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    incq %rdx
    jmp .L2_k_tail_loop

.L2_k_tail_end:
    movsd %xmm0, (%r11,%rsi,8)

    incq %rsi
    jmp .L2_j_tail_loop

.L2_i_end:
    incq %rdi
    cmpq %r9, %rdi
    jl .L2_i_loop

    # ==========================================
    # Phase 3: G = E * F
    # E (ni x nj), F (nj x nl), G (ni x nl)
    # ni is in rdi (from entry, not clobbered)
    # nj is in r9
    # nl is in rcx
    # E is in r14
    # F is in r15
    # G is in r10 (but r10 was clobbered, so reload from stack)
    # ==========================================
    movq 120(%rsp), %r10   # Reload G

    xorq %rdx, %rdx        # i = 0 (using rdx for i? No, rdx is k. Let's use r12 for i)
    # I'll use r12 for i, r13 for j, rdx for k.
    # r12 = i
    # r13 = j
    # rdx = k
    
    movq %rdi, %r12        # i = 0 (rdi is ni? No, rdi is i counter? No, rdi is ni. 
                           # Wait, rdi is the first arg (ni). I haven't clobbered rdi.
                           # So rdi = ni.
                           # I'll use r12 for i counter.
                           # I'll use r13 for j counter.
                           # I'll use rdx for k counter.
                           # I'll use rsi for something? 
                           # Let's use r12 for i, rsi for j, rdx for k.
    
    xorq %r12, %r12        # i = 0
.L3_i_loop:
    cmpq %rdi, %r12        # i < ni?
    jge .L3_i_end

    # E_row = E + i * nj
    movq %r12, %rdx
    imulq %r9, %rdx
    leaq (%r14,%rdx,8), %r11    # r11 = E_row_ptr (clobbering F_row_ptr, which is fine)

    # G_row = G + i * nl
    movq %r12, %rdx
    imulq %rcx, %rdx
    leaq (%r10,%rdx,8), %r13    # r13 = G_row_ptr

    xorq %rsi, %rsi        # j = 0
    movq %rcx, %rax
    andq $-4, %rax         # j_max_vec

.L3_j_loop:
    cmpq %rax, %rsi
    jge .L3_j_tail_start

    xorq %rdx, %rdx        # k = 0
    vpxor %ymm0, %ymm0, %ymm0

.L3_k_loop:
    cmpq %r9, %rdx         # k < nj?
    jge .L3_k_end

    # Load E[i][k]
    movsd (%r11,%rdx,8), %xmm1

    # Load F[k][j..j+3]
    # Addr = F + k*nl + j
    movq %rdx, %rax
    imulq %rcx, %rax
    addq %rsi, %rax
    leaq (%r15,%rax,8), %rax

    vmovups (%rax), %ymm2
    vbroadcastsd %xmm1, %ymm3
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    incq %rdx
    jmp .L3_k_loop

.L3_k_end:
    vmovups %ymm0, (%r13,%rsi,8) # Store to G[i][j..j+3]

    addq $4, %rsi
    jmp .L3_j_loop

.L3_j_tail_start:
    movq %rax, %rsi
.L3_j_tail_loop:
    cmpq %rcx, %rsi        # j < nl?
    jge .L3_i_end

    xorq %rdx, %rdx
    vpxor %xmm0, %xmm0, %xmm0

.L3_k_tail_loop:
    cmpq %r9, %rdx
    jge .L3_k_tail_end

    movsd (%r11,%rdx,8), %xmm1

    movq %rdx, %rax
    imulq %rcx, %rax
    addq %rsi, %rax
    leaq (%r15,%rax,8), %rax

    movsd (%rax), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    incq %rdx
    jmp .L3_k_tail_loop

.L3_k_tail_end:
    movsd %xmm0, (%r13,%rsi,8)

    incq %rsi
    jmp .L3_j_tail_loop

.L3_i_end:
    incq %r12
    cmpq %rdi, %r12
    jl .L3_i_loop

    # Epilogue
    addq $8, %rsp
    popq %r11
    popq %r10
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size mm3, .-mm3
