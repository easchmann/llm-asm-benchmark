.text
.globl mm3
.p2align 4

mm3:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load pointers from stack
    # After 6 pushes, %rsp points to the saved %r15.
    # Original %rsp is at %rsp + 48.
    # Arguments on stack (at original %rsp + 16..56):
    # A: orig+16 -> current+16-48? No.
    # Let's trace carefully.
    # Call: caller pushes args, then pushes return addr. %rsp points to return addr.
    # Args: ni, nj, nk, nl, nm, E (regs rdi, rsi, rdx, rcx, r8, r9)
    # Stack: [16]=A, [24]=B, [32]=F, [40]=C, [48]=D, [56]=G
    # We push 6 registers (48 bytes).
    # New %rsp = Old %rsp - 48.
    # So Old %rsp = New %rsp + 48.
    # A is at New %rsp + 48 + 16 = New %rsp + 64.
    # B is at New %rsp + 72.
    # F is at New %rsp + 80.
    # C is at New %rsp + 88.
    # D is at New %rsp + 96.
    # G is at New %rsp + 104.
    
    movq 64(%rsp), %rbx    # A
    movq 72(%rsp), %r12    # B
    movq 80(%rsp), %r13    # F
    movq 88(%rsp), %r14    # C
    movq 96(%rsp), %r15    # D
    movq 104(%rsp), %rbp   # G

    # %rdi = ni
    # %rsi = nj
    # %rdx = nk
    # %rcx = nl
    # %r8  = nm
    # %r9  = E

    # --- Phase 1: E = A * B ---
    # Reordered loops: i, k, j
    # E[i][j] += A[i][k] * B[k][j]
    
    xorq %r10, %r10          # i = 0
.L1_outer:
    cmpq %rdi, %r10
    jge .L1_done

    # Calculate row pointers
    imulq %rsi, %r10, %rax   # i * nj
    shlq $3, %rax
    addq %r9, %rax           # E_row = E + i*nj*8
    movq %rax, %r11          # Save E row pointer in r11

    imulq %rdx, %r10, %r12   # i * nk
    shlq $3, %r12
    addq %rbx, %r12          # A_row = A + i*nk*8 (using r12 as temp, overwriting B base? No, B base is r12! 
                             # Wait, r12 is B base. I need a temp. 
                             # Let's use r14 or r15 for A_row? r14 is C base, r15 is D base. 
                             # I can use rax for A_row? I used rax for E_row calculation. 
                             # Let's use r14 for A_row temporarily.
    
    # Correct register usage:
    # r9=E, rbx=A, r12=B, r13=F, r14=C, r15=D, rbp=G
    # r10=i, r11=j/k?, rax=k/j?, 
    # Let's stick to:
    # r10 = i
    # r11 = k (middle)
    # rax = j (inner)
    # Temp regs: r14, r15, rbx, r12, r13, rbp, r8, rcx, rdx, rsi, rdi
    
    # Recalculate E_row and A_row safely
    imulq %rsi, %r10, %rax
    shlq $3, %rax
    addq %r9, %rax
    movq %rax, %r11          # r11 = E row ptr

    imulq %rdx, %r10, %r14   # Use r14 for A row ptr (clobbering C base, ok in phase 1)
    shlq $3, %r14
    addq %rbx, %r14          # r14 = A row ptr

    # Zero E row
    # Use r15 as temp ptr for zeroing
    movq %rsi, %rax          # count = nj
    movq %r11, %r15          # ptr = E_row
.L1_zero:
    testq %rax, %rax
    jz .L1_k_start
    movsd $0.0, (%r15)
    addq $8, %r15
    decq %rax
    jnz .L1_zero

.L1_k_start:
    xorq %r12, %r12          # k = 0 (Note: r12 is B base! Clobbered. Need to reload or use other reg)
    # I am clobbering r12 (B base). I must use a different register for k.
    # Let's use rax for k? No, rax is used for counts.
    # Let's use r15 for k? r15 is D base.
    # Let's use r8 for k? r8 is nm.
    # Let's use rcx for k? rcx is nl.
    # Let's use rdx for k? rdx is nk.
    # Let's use rsi for k? rsi is nj.
    # Let's use rdi for k? rdi is ni.
    # I have no free GP register for k without clobbering base pointers or limits.
    # I must be careful. 
    # In Phase 1, I need:
    # E base (r9), A base (rbx), B base (r12).
    # Limits: ni (rdi), nj (rsi), nk (rdx).
    # I can use r10 for i.
    # I can use r11 for k.
    # I can use rax for j.
    # Then r14, r15, r13, rbp are free for temp pointers.
    
    # Restart Phase 1 with:
    # i -> r10
    # k -> r11
    # j -> rax
    # E_row -> r14
    # A_row -> r15
    # B_row -> r13 (temp, clobbers F base, ok)
    
    # Recalculate pointers
    imulq %rsi, %r10, %r14
    shlq $3, %r14
    addq %r9, %r14           # r14 = E row

    imulq %rdx, %r10, %r15
    shlq $3, %r15
    addq %rbx, %r15          # r15 = A row

    # Zero E row
    movq %rsi, %rax
    movq %r14, %r13          # r13 = zero ptr
.L1_zero_v2:
    testq %rax, %rax
    jz .L1_k_start_v2
    movsd $0.0, (%r13)
    addq $8, %r13
    decq %rax
    jnz .L1_zero_v2

.L1_k_start_v2:
    xorq %r11, %r11          # k = 0
.L1_k_loop:
    cmpq %rdx, %r11
    jge .L1_i_next

    # Load A[i][k]
    movsd (%r15, %r11, 8), %xmm4
    vbroadcastsd %xmm4, %ymm4

    # Calculate B row pointer: B + k*nj*8
    imulq %rsi, %r11, %r13
    shlq $3, %r13
    addq %r12, %r13          # r13 = B row ptr

    # Inner loop j
    xorq %rax, %rax          # j = 0
.L1_j_loop:
    # Check remainder
    subq %rax, %rsi, %r15    # temp remainder in r15? No, r15 is A row. 
                             # Use rbp for remainder? rbp is G base.
                             # Use r8? nm.
                             # Use rcx? nl.
                             # Use rdx? nk.
                             # Use rdi? ni.
                             # Let's use r14? E row.
                             # I can calculate rem = nj - j using a temp register.
                             # Let's use r8 for remainder.
                             
    movq %rsi, %r8
    subq %rax, %r8           # rem = nj - j
    cmpq $4, %r8
    jl .L1_j_tail

    vmovupd (%r13, %rax, 8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vmovupd (%r14, %rax, 8), %ymm6
    vaddpd %ymm6, %ymm5, %ymm6
    vmovupd %ymm6, (%r14, %rax, 8)
    
    addq $4, %rax
    jmp .L1_j_loop

.L1_j_tail:
    testq %r8, %r8
    jz .L1_k_next
.L1_j_scalar:
    movsd (%r13, %rax, 8), %xmm5
    vmulsd %xmm4, %xmm5, %xmm5
    movsd (%r14, %rax, 8), %xmm6
    vaddsd %xmm5, %xmm6, %xmm6
    movsd %xmm6, (%r14, %rax, 8)
    incq %rax
    decq %r8
    jnz .L1_j_scalar

.L1_k_next:
    incq %r11
    jmp .L1_k_loop

.L1_i_next:
    incq %r10
    jmp .L1_outer
.L1_done:

    # --- Phase 2: F = C * D ---
    # Reordered loops: i, k, j
    # F[i][j] += C[i][k] * D[k][j]
    # i (0..nj), k (0..nm), j (0..nl)
    
    # Registers:
    # i -> r10
    # k -> r11
    # j -> rax
    # F_row -> r14
    # C_row -> r15
    # D_row -> r13 (temp)
    # Limits: nj (rsi), nm (r8), nl (rcx)
    # Bases: C (r14), D (r15), F (r13) -> Wait, r14 is C base, r15 is D base, r13 is F base.
    # I will clobber r14, r15, r13 with row pointers. I need to be careful not to overwrite bases needed later.
    # In Phase 2, I need C base, D base, F base.
    # I will use:
    # r14 = C_row
    # r15 = D_row
    # r13 = F_row
    # This clobbers the base pointers stored in r14, r15, r13.
    # I must reload them? No, I can just compute offsets from the bases.
    # But if I overwrite r14 with C_row, I lose C base.
    # I need C base to compute C_row? No, C_row = C_base + i*nm*8.
    # So I need C_base first.
    # Let's use rax for temp base?
    
    # Safe approach:
    # Load C base into r12? No, r12 is B base (still valid from phase 1, but not needed in phase 2).
    # Let's reuse r12 for C base in Phase 2.
    # Let's reuse rbp for D base in Phase 2? No, rbp is G base.
    # Let's reuse rbx for D base? rbx is A base.
    
    # Let's re-map Phase 2:
    # C base -> r12 (free)
    # D base -> rbx (free)
    # F base -> r13 (free, but r13 was F base, so ok)
    # Wait, r13 is F base.
    # So:
    # r12 = C
    # rbx = D
    # r13 = F
    
    # Row ptrs:
    # r14 = F_row
    # r15 = C_row
    # rax = D_row? No, rax is j.
    # Let's use r8 for D_row? r8 is nm limit.
    # Let's use rcx for D_row? rcx is nl limit.
    # Let's use rdi for D_row? rdi is ni limit.
    # Let's use r10 for i.
    # Let's use r11 for k.
    # Let's use r14 for F_row.
    # Let's use r15 for C_row.
    # Let's use r13 for D_row? No, r13 is F base.
    # Let's use rbp for D_row? rbp is G base.
    
    # I will use r8 (nm) as temp for D_row? No, I need nm for limit.
    # I can reload nm? No.
    # I can use r12 for C_row? No, r12 is C base.
    
    # Let's use a different strategy.
    # I will keep bases in registers that are not used for row pointers.
    # Phase 2 Bases: C, D, F.
    # Phase 2 Limits: nj, nm, nl.
    # Phase 2 Loop vars: i, k, j.
    
    # Available GP regs: rax, rbx, rcx, rdx, rsi, rdi, r8, r9, r10, r11, r12, r13, r14, r15, rbp, rsp.
    # r9 = E (not needed)
    # r10 = i
    # r11 = k
    # rax = j
    # rsi = nj
    # r8 = nm
    # rcx = nl
    # rdx = nk (not needed)
    # rdi = ni (not needed)
    
    # Free regs: rbx, r12, r13, r14, r15, rbp, r9.
    # Assign:
    # r12 = C base
    # rbx = D base
    # r13 = F base
    # r14 = F row
    # r15 = C row
    # rbp = D row
    # r9 = Zero ptr
    
    movq %r14, %r12          # Move C base to r12
    movq %r15, %rbx          # Move D base to rbx
    # r13 is already F base
    
    xorq %r10, %r10          # i = 0
.L2_outer:
    cmpq %rsi, %r10
    jge .L2_done

    # F_row = F + i*nl*8
    imulq %rcx, %r10, %rax
    shlq $3, %rax
    addq %r13, %rax
    movq %rax, %r14

    # C_row = C + i*nm*8
    imulq %r8, %r10, %rax
    shlq $3, %rax
    addq %r12, %rax
    movq %rax, %r15

    # Zero F row
    movq %rcx, %rax          # count = nl
    movq %r14, %r9           # ptr
.L2_zero:
    testq %rax, %rax
    jz .L2_k_start
    movsd $0.0, (%r9)
    addq $8, %r9
    decq %rax
    jnz .L2_zero

.L2_k_start:
    xorq %r11, %r11          # k = 0
.L2_k_loop:
    cmpq %r8, %r11
    jge .L2_i_next

    # Load C[i][k]
    movsd (%r15, %r11, 8), %xmm4
    vbroadcastsd %xmm4, %ymm4

    # D_row = D + k*nl*8
    imulq %rcx, %r11, %rax
    shlq $3, %rax
    addq %rbx, %rax
    movq %rax, %rbp          # rbp = D row

    # Inner loop j
    xorq %rax, %rax          # j = 0
.L2_j_loop:
    movq %rcx, %r8           # temp rem
    subq %rax, %r8
    cmpq $4, %r8
    jl .L2_j_tail

    vmovupd (%rbp, %rax, 8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vmovupd (%r14, %rax, 8), %ymm6
    vaddpd %ymm6, %ymm5, %ymm6
    vmovupd %ymm6, (%r14, %rax, 8)
    
    addq $4, %rax
    jmp .L2_j_loop

.L2_j_tail:
    testq %r8, %r8
    jz .L2_k_next
.L2_j_scalar:
    movsd (%rbp, %rax, 8), %xmm5
    vmulsd %xmm4, %xmm5, %xmm5
    movsd (%r14, %rax, 8), %xmm6
    vaddsd %xmm5, %xmm6, %xmm6
    movsd %xmm6, (%r14, %rax, 8)
    incq %rax
    decq %r8
    jnz .L2_j_scalar

.L2_k_next:
    incq %r11
    jmp .L2_k_loop

.L2_i_next:
    incq %r10
    jmp .L2_outer
.L2_done:

    # --- Phase 3: G = E * F ---
    # Reordered loops: i, k, j
    # G[i][j] += E[i][k] * F[k][j]
    # i (0..ni), k (0..nj), j (0..nl)
    
    # Bases:
    # E -> r9
    # F -> r13 (still F base? No, I didn't clobber r13 in phase 2. r13 was F base and I used it for F_row calculation? 
    # In Phase 2, I used r14 for F_row. r13 remained F base. Correct.)
    # G -> rbp (clobbered in Phase 2 for D_row. Need to reload G base?)
    # G base was in rbp. I overwrote it.
    # I must reload G base from stack or save it earlier.
    # Let's reload G base from stack.
    # G is at 104(%rsp).
    
    movq 104(%rsp), %rbp     # Reload G base

    # Row ptrs:
    # r14 = G row
    # r15 = E row
    # r12 = F row
    # Zero ptr: r9? No, r9 is E base.
    # Use r12 for Zero ptr? No, r12 is F row.
    # Use rbx? Free.
    
    xorq %r10, %r10          # i = 0
.L3_outer:
    cmpq %rdi, %r10
    jge .L3_done

    # G_row = G + i*nl*8
    imulq %rcx, %r10, %rax
    shlq $3, %rax
    addq %rbp, %rax
    movq %rax, %r14

    # E_row = E + i*nj*8
    imulq %rsi, %r10, %rax
    shlq $3, %rax
    addq %r9, %rax
    movq %rax, %r15

    # Zero G row
    movq %rcx, %rax          # count = nl
    movq %r14, %rbx          # ptr
.L3_zero:
    testq %rax, %rax
    jz .L3_k_start
    movsd $0.0, (%rbx)
    addq $8, %rbx
    decq %rax
    jnz .L3_zero

.L3_k_start:
    xorq %r11, %r11          # k = 0
.L3_k_loop:
    cmpq %rsi, %r11
    jge .L3_i_next

    # Load E[i][k]
    movsd (%r15, %r11, 8), %xmm4
    vbroadcastsd %xmm4, %ymm4

    # F_row = F + k*nl*8
    imulq %rcx, %r11, %rax
    shlq $3, %rax
    addq %r13, %rax
    movq %rax, %r12          # r12 = F row

    # Inner loop j
    xorq %rax, %rax          # j = 0
.L3_j_loop:
    movq %rcx, %r8           # temp rem
    subq %rax, %r8
    cmpq $4, %r8
    jl .L3_j_tail

    vmovupd (%r12, %rax, 8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vmovupd (%r14, %rax, 8), %ymm6
    vaddpd %ymm6, %ymm5, %ymm6
    vmovupd %ymm6, (%r14, %rax, 8)
    
    addq $4, %rax
    jmp .L3_j_loop

.L3_j_tail:
    testq %r8, %r8
    jz .L3_k_next
.L3_j_scalar:
    movsd (%r12, %rax, 8), %xmm5
    vmulsd %xmm4, %xmm5, %xmm5
    movsd (%r14, %rax, 8), %xmm6
    vaddsd %xmm5, %xmm6, %xmm6
    movsd %xmm6, (%r14, %rax, 8)
    incq %rax
    decq %r8
    jnz .L3_j_scalar

.L3_k_next:
    incq %r11
    jmp .L3_k_loop

.L3_i_next:
    incq %r10
    jmp .L3_outer
.L3_done:

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
