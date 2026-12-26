# GNU assembler, AT&T syntax, x86-64 Linux
# System V calling convention
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D,
#          double *G)
#
# Registers:
# %rdi  = ni
# %rsi  = nj
# %rdx  = nk
# %rcx  = nl
# %r8   = nm
# %r9   = E
# [16]  = A
# [24]  = B
# [32]  = F
# [40]  = C
# [48]  = D
# [56]  = G

.text
.globl mm3
.p2align 4

mm3:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load pointers from stack into callee-saved registers
    # On entry:
    #   [rsp+8] : ni
    #   [rsp+16]: nj
    #   [rsp+24]: nk
    #   [rsp+32]: nl
    #   [rsp+40]: nm
    #   [rsp+48]: E
    #   [rsp+56]: A
    #   [rsp+64]: B
    #   [rsp+72]: F
    #   [rsp+80]: C
    #   [rsp+88]: D
    #   [rsp+96]: G
    #
    # After 6 pushes (48 bytes), current rsp is 48 below entry rsp.
    # So entry rsp = current rsp + 48.
    # A is at entry rsp + 56 = current rsp + 48 + 56 = current rsp + 104
    # B is at entry rsp + 64 = current rsp + 48 + 64 = current rsp + 112
    # F is at entry rsp + 72 = current rsp + 48 + 72 = current rsp + 120
    # C is at entry rsp + 80 = current rsp + 48 + 80 = current rsp + 128
    # D is at entry rsp + 88 = current rsp + 48 + 88 = current rsp + 136
    # G is at entry rsp + 96 = current rsp + 48 + 96 = current rsp + 144
    
    movq  104(%rsp), %rbx   # A
    movq  112(%rsp), %r12   # B
    movq  120(%rsp), %r13   # F
    movq  128(%rsp), %r14   # C
    movq  136(%rsp), %r15   # D
    movq  144(%rsp), %rbp   # G

    # %rdi = ni
    # %rsi = nj
    # %rdx = nk
    # %rcx = nl
    # %r8  = nm
    # %r9  = E
    
    # Phase 1: E = A * B
    # Loops: i (0..ni), k (0..nk), j (0..nj)
    # E[i*nj + j] = sum_{k} A[i*nk + k] * B[k*nj + j]
    #
    # Registers:
    # %r10 = i
    # %r11 = k
    # %rax = j
    # %rcx = E_row_ptr
    # %r8  = A_row_ptr
    
    xorq %r10, %r10       # i = 0
    
.P1_outer:
    cmpq %r10, %rdi
    jge .P1_done
    
    # Calculate E row pointer: E + i*nj*8
    # imulq %rsi, %r10, %rcx  -> %rcx = i * nj
    imulq %rsi, %r10, %rcx
    shlq $3, %rcx
    addq %r9, %rcx       # %rcx = &E[i][0]
    
    # Calculate A row pointer: A + i*nk*8
    imulq %rdx, %r10, %r8
    shlq $3, %r8
    addq %rbx, %r8       # %r8 = &A[i][0]
    
    # Zero out E row
    # We need to zero nj doubles.
    movq %rsi, %rax      # j = 0 (count of elements remaining)
.P1_zero_loop:
    cmpq $4, %rax
    jl .P1_zero_rem
    xorps %xmm0, %xmm0
    movups %xmm0, (%rcx)
    movups %xmm0, 16(%rcx)
    addq $32, %rcx
    subq $8, %rax
    jmp .P1_zero_loop
.P1_zero_rem:
    testq %rax, %rax
    jz .P1_k_loop_start
    movsd $0.0, (%rcx)
    addq $8, %rcx
    decq %rax
    jmp .P1_zero_rem

.P1_k_loop_start:
    xorq %r11, %r11      # k = 0
.P1_k_loop:
    cmpq %r11, %rdx
    jge .P1_i_next
    
    # Load A[i][k]
    # Address: %r8 + k*8
    # Note: %r8 is &A[i][0]. We need to load A[i][k].
    # %r8 holds the base of the row.
    movsd (%r8, %r11, 8), %xmm4
    # %xmm4 holds a = A[i][k]
    
    # B row pointer: B + k*nj*8
    imulq %rsi, %r11, %r12
    shlq $3, %r12
    addq %r12, %r12      # Wait, %r12 is B base. We need a temp for offset.
    # Let's use a different approach for B pointer.
    # We don't want to clobber %r12 (B base).
    # We need a temp register. Let's use %rax? No, %rax is j.
    # Let's use %rcx? No, %rcx is E row.
    # Let's use %r8? No, %r8 is A row.
    # We can use %rax temporarily? But we need %rax for j.
    # We can compute B offset in a scratch register.
    # We have %rdx (nk) available? No, it's used in cmp.
    # We have %r11 (k) but we need it for the loop counter.
    # We can use %r10 (i)? No, we need i.
    # Let's save %rax (j) and use it as temp?
    # Or, we can calculate B offset in a register we can sacrifice.
    # In Phase 1, %rcx (nl) is not used. But we are using %rcx for E row.
    # Let's use a local variable on stack? No.
    # Let's use %rax as temp for B offset, then restore j.
    # But j is always 0 at the start of the inner loop.
    # So we can just use %rax to calculate B offset, then reset %rax to 0 for j.
    
    # Let's re-allocate:
    # We will use %rax for j.
    # We need to calculate B_offset = k * nj * 8.
    # We can do this without clobbering %rax if we use another register.
    # But we are running low on GPRs.
    # Let's clobber %rax to calculate B_offset, then set %rax=0.
    
    # imulq %rsi, %r11, %rax  # %rax = k * nj
    # shlq $3, %rax           # %rax = k * nj * 8
    # addq %r12, %rax         # %rax = &B[k][0]
    # movq %rax, %r12         # No, %r12 is B base. We need B ptr in a separate reg.
    # Let's use %r11 for B ptr? No, %r11 is k.
    # Let's use %rcx for B ptr? No, %rcx is E row.
    # Let's use %r8 for B ptr? No, %r8 is A row.
    #
    # We have a register conflict.
    # We need:
    # - %r10: i
    # - %r11: k
    # - %rax: j
    # - %rcx: E_row
    # - %r8: A_row
    # - %r12: B_base
    #
    # We need a 6th GPR for B_row.
    # We can use %r9? No, %r9 is E base.
    # We can use %r14? No, %r14 is C base (needed in Phase 2).
    # We can use %r15? No, %r15 is D base.
    # We can use %rbp? No, %rbp is G base.
    #
    # We must clobber one of the base pointers or use stack.
    # Or, we can compute B_row in %r11 (k) and then increment k manually?
    # No, that's messy.
    #
    # Let's use %rax to hold B_row during the inner loop, and use a different register for j.
    # But we only have %r10, %r11, %rax.
    #
    # Solution: Use %r11 to hold B_row pointer, and use a register for k counter.
    # But k counter is needed for the loop condition and A index.
    #
    # Alternative:
    # Load A[i][k] into xmm4.
    # Calculate B_row = B_base + k*nj*8.
    # We can use %rax to calculate B_row, store it in a memory location? No.
    #
    # Let's reuse %rax for B_row, and use %r10 for j?
    # But %r10 is i.
    #
    # Let's swap roles:
    # %r10 = i
    # %r11 = k
    # %rax = j
    # %rcx = E_row
    # %r8  = A_row
    # %r12 = B_base
    #
    # We need B_row. Let's calculate it in %r11? No.
    # Let's calculate it in %rax, then save it in %r11? No, %r11 is k.
    #
    # Okay, let's use a scratch GPR by clobbering a base pointer that is not needed in this phase.
    # In Phase 1, C, D, F, G are not needed.
    # We can clobber %r14 (C), %r15 (D), %r13 (F), %rbp (G).
    # Let's use %r14 as B_row.
    
    # So:
    # %r14 = B_row
    
    imulq %rsi, %r11, %r14
    shlq $3, %r14
    addq %r12, %r14      # %r14 = &B[k][0]
    
    # Inner loop over j
    movq %rsi, %rax      # j = 0
.P1_j_loop:
    cmpq $4, %rax
    jl .P1_j_rem
    
    # Vector ops
    # Load B_vec from %r14 + j*8
    vmovupd (%r14, %rax, 8), %ymm1
    # Load E_vec from %rcx + j*8
    vmovupd (%rcx, %rax, 8), %ymm2
    # Multiply: E_vec += a * B_vec
    # a is in %xmm4
    vbroadcastsd %xmm4, %ymm3
    vmulpd %ymm1, %ymm3, %ymm1
    vaddpd %ymm2, %ymm1, %ymm2
    vmovupd %ymm2, (%rcx, %rax, 8)
    
    addq $4, %rax
    jmp .P1_j_loop

.P1_j_rem:
    testq %rax, %rax
    jz .P1_k_next
    # Load B[j]
    movsd (%r14, %rax, 8), %xmm1
    # Load E[j]
    movsd (%rcx, %rax, 8), %xmm2
    # E[j] += a * B[j]
    # a is in %xmm4
    mulsd %xmm1, %xmm4   # %xmm4 = a * b
    addsd %xmm4, %xmm2   # %xmm2 = e + a*b
    movsd %xmm2, (%rcx, %rax, 8)
    
    addq $1, %rax
    jmp .P1_j_rem

.P1_k_next:
    incq %r11
    # Update A_row? No, A_row is %r8 + k*8. We use %r11 as index.
    # We don't need to update %r8.
    jmp .P1_k_loop

.P1_i_next:
    incq %r10
    jmp .P1_outer

.P1_done:
    # Phase 2: F = C * D
    # Loops: i (0..nj), k (0..nm), j (0..nl)
    # F[i*nl + j] = sum_{k} C[i*nm + k] * D[k*nl + j]
    #
    # Registers:
    # %r10 = i
    # %r11 = k
    # %rax = j
    # %rdx = F_row (using %rdx as temp since nk is no longer needed)
    # %r10? No, %r10 is i.
    # We need C_row. Let's use %r14 as C_row (C base is %r14? No, %r14 was C base. We clobbered it in Phase 1? No, we used %r14 as B_row. So %r14 is clobbered. But we don't need B_row anymore. We can use %r14 for C_row.)
    # Wait, %r14 was C base. We used it as B_row. So C base is lost?
    # No, we loaded C base into %r14. Then we used %r14 as B_row. So we overwrote C base.
    # We need to reload C base or save it.
    # We saved C base in %r14. We overwrote it.
    # We must reload C base or use a different register.
    # Let's reload C base into %r14.
    movq 128(%rsp), %r14  # Reload C base
    
    # Also reload D base? No, %r15 is D base. We didn't clobber it.
    
    xorq %r10, %r10      # i = 0
.P2_outer:
    cmpq %r10, %rsi
    jge .P2_done
    
    # F row: F + i*nl*8
    # Use %rdx as temp
    imulq %rcx, %r10, %rdx
    shlq $3, %rdx
    addq %r13, %rdx      # %rdx = &F[i][0]
    
    # C row: C + i*nm*8
    # Use %r14 as C_row
    imulq %r8, %r10, %r14
    shlq $3, %r14
    addq %r14, %r14      # Wait, %r14 is C base. We need C_base + offset.
    # Correction:
    imulq %r8, %r10, %rax
    shlq $3, %rax
    addq %r14, %rax      # %rax = &C[i][0]
    
    # Zero F row
    movq %rcx, %r11      # Use %r11 as j counter for zeroing? No, %r11 is k.
    # Let's use %rax as j counter for zeroing.
    # But we just used %rax for C_row.
    # Let's save C_row in %r11? No, %r11 is k.
    # Let's save C_row in %rcx? No, %rcx is nl.
    # Let's save C_row in %r10? No, %r10 is i.
    #
    # We have a register pressure issue.
    # Let's use %r8 as temp for C_row.
    # %r8 is nm. We need nm for the k loop limit.
    # We can clobber %r8? No.
    #
    # Let's use %r9 as C_row. %r9 is E base. Not needed in Phase 2.
    imulq %r8, %r10, %r9
    shlq $3, %r9
    addq %r14, %r9       # %r9 = &C[i][0]
    
    # Zero F row
    movq %rcx, %rax      # j = 0
.P2_zero_loop:
    cmpq $4, %rax
    jl .P2_zero_rem
    xorps %xmm0, %xmm0
    movups %xmm0, (%rdx)
    movups %xmm0, 16(%rdx)
    addq $32, %rdx
    subq $8, %rax
    jmp .P2_zero_loop
.P2_zero_rem:
    testq %rax, %rax
    jz .P2_k_loop_start
    movsd $0.0, (%rdx)
    addq $8, %rdx
    decq %rax
    jmp .P2_zero_rem

.P2_k_loop_start:
    xorq %r11, %r11      # k = 0
.P2_k_loop:
    cmpq %r11, %r8
    jge .P2_i_next
    
    # Load C[i][k]
    movsd (%r9, %r11, 8), %xmm4  # %xmm4 = c
    
    # D row: D + k*nl*8
    # Use %r14 as D_row (C base was in %r14, but we don't need it anymore? No, we need C base for future i? No, C row is fixed for this i. D row changes with k.)
    # We can use %r14 as D_row.
    imulq %rcx, %r11, %r14
    shlq $3, %r14
    addq %r15, %r14      # %r14 = &D[k][0]
    
    # F row: %rdx
    
    movq %rcx, %rax      # j = 0
.P2_j_loop:
    cmpq $4, %rax
    jl .P2_j_rem
    
    vmovupd (%r14, %rax, 8), %ymm1
    vmovupd (%rdx, %rax, 8), %ymm2
    vbroadcastsd %xmm4, %ymm3
    vmulpd %ymm1, %ymm3, %ymm1
    vaddpd %ymm2, %ymm1, %ymm2
    vmovupd %ymm2, (%rdx, %rax, 8)
    
    addq $4, %rax
    jmp .P2_j_loop

.P2_j_rem:
    testq %rax, %rax
    jz .P2_k_next
    movsd (%r14, %rax, 8), %xmm1
    movsd (%rdx, %rax, 8), %xmm2
    mulsd %xmm1, %xmm4   # %xmm4 = c * d
    addsd %xmm4, %xmm2
    movsd %xmm2, (%rdx, %rax, 8)
    
    addq $1, %rax
    jmp .P2_j_rem

.P2_k_next:
    incq %r11
    jmp .P2_k_loop

.P2_i_next:
    incq %r10
    jmp .P2_outer

.P2_done:
    # Phase 3: G = E * F
    # Loops: i (0..ni), k (0..nj), j (0..nl)
    # G[i*nl + j] = sum_{k} E[i*nj + k] * F[k*nl + j]
    #
    # Registers:
    # %r10 = i
    # %r11 = k
    # %rax = j
    # %rdx = G_row
    # %r9  = E_row (E base is %r9)
    # %r13 = F_base
    # %rbp = G_base
    
    xorq %r10, %r10      # i = 0
.P3_outer:
    cmpq %r10, %rdi
    jge .P3_done
    
    # G row: G + i*nl*8
    imulq %rcx, %r10, %rdx
    shlq $3, %rdx
    addq %rbp, %rdx      # %rdx = &G[i][0]
    
    # E row: E + i*nj*8
    imulq %rsi, %r10, %r9
    shlq $3, %r9
    addq %r9, %r9        # Wait, %r9 is E base. We need E_base + offset.
    # Correction:
    imulq %rsi, %r10, %rax
    shlq $3, %rax
    addq %r9, %rax       # %rax = &E[i][0]
    
    # Zero G row
    movq %rcx, %r11      # Use %r11 as j counter for zeroing? No, %r11 is k.
    # Let's use %rax as j counter for zeroing.
    # But we just used %rax for E_row.
    # Let's save E_row in %r14? %r14 is free.
    movq %rax, %r14      # %r14 = E_row
    
    movq %rcx, %rax      # j = 0
.P3_zero_loop:
    cmpq $4, %rax
    jl .P3_zero_rem
    xorps %xmm0, %xmm0
    movups %xmm0, (%rdx)
    movups %xmm0, 16(%rdx)
    addq $32, %rdx
    subq $8, %rax
    jmp .P3_zero_loop
.P3_zero_rem:
    testq %rax, %rax
    jz .P3_k_loop_start
    movsd $0.0, (%rdx)
    addq $8, %rdx
    decq %rax
    jmp .P3_zero_rem

.P3_k_loop_start:
    xorq %r11, %r11      # k = 0
.P3_k_loop:
    cmpq %r11, %rsi
    jge .P3_i_next
    
    # Load E[i][k]
    movsd (%r14, %r11, 8), %xmm4  # %xmm4 = e
    
    # F row: F + k*nl*8
    # Use %r14 as F_row? No, %r14 is E_row.
    # Use %r9 as F_row? %r9 is E base.
    # Use %r12 as F_row? %r12 is B base (free).
    imulq %rcx, %r11, %r12
    shlq $3, %r12
    addq %r13, %r12      # %r12 = &F[k][0]
    
    # G row: %rdx
    
    movq %rcx, %rax
.P3_j_loop:
    cmpq $4, %rax
    jl .P3_j_rem
    
    vmovupd (%r12, %rax, 8), %ymm1
    vmovupd (%rdx, %rax, 8), %ymm2
    vbroadcastsd %xmm4, %ymm3
    vmulpd %ymm1, %ymm3, %ymm1
    vaddpd %ymm2, %ymm1, %ymm2
    vmovupd %ymm2, (%rdx, %rax, 8)
    
    addq $4, %rax
    jmp .P3_j_loop

.P3_j_rem:
    testq %rax, %rax
    jz .P3_k_next
    movsd (%r12, %rax, 8), %xmm1
    movsd (%rdx, %rax, 8), %xmm2
    mulsd %xmm1, %xmm4
    addsd %xmm4, %xmm2
    movsd %xmm2, (%rdx, %rax, 8)
    
    addq $1, %rax
    jmp .P3_j_rem

.P3_k_next:
    incq %r11
    jmp .P3_k_loop

.P3_i_next:
    incq %r10
    jmp .P3_outer

.P3_done:
    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
