.globl mm3
.type mm3,@function
mm3:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load stack arguments (7th to 12th) into registers
    # Stack layout after 6 pushes: rsp -> saved r15, then r14, r13, r12, rbp, rbx
    # Original stack args at 56(%rsp) = A, 64(%rsp)=B, 72(%rsp)=F, 80(%rsp)=C, 88(%rsp)=D, 96(%rsp)=G
    movq    56(%rsp), %r10    # A
    movq    64(%rsp), %r11    # B
    movq    72(%rsp), %rbx    # F
    movq    80(%rsp), %rbp    # C
    movq    88(%rsp), %r12    # D
    movq    96(%rsp), %r13    # G

    # Registers now:
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    # r10=A, r11=B, rbx=F, rbp=C, r12=D, r13=G

    # ============================================================
    # First multiplication: A (ni x nk) * B (nk x nj) -> E (ni x nj)
    # ============================================================
    # Save registers needed for later multiplications
    pushq   %rcx            # nl
    pushq   %r8             # nm
    pushq   %rbx            # F
    pushq   %rbp            # C
    pushq   %r12            # D
    pushq   %r13            # G

    # Registers free for matmul1:
    # rdi=ni (M), rsi=nj (N), rdx=nk (K), r9=E (Z), r10=A (X), r11=B (Y)
    # We'll use: r14=i, r15=K, r12=stride_X (nk*8), r13=stride_Z (nj*8), r8=stride_Y (nj*8)
    movq    %rdx, %r15            # r15 = K (nk)
    movq    %rsi, %rax
    shlq    $3, %rax
    movq    %rax, %r13            # r13 = stride_Z = nj*8
    movq    %rax, %r8             # r8 = stride_Y = nj*8
    movq    %r15, %rax
    shlq    $3, %rax
    movq    %rax, %r12            # r12 = stride_X = nk*8

    # Row pointers
    movq    %r9, %rbp             # Z_row = E (we'll use rbp as Z_row pointer)
    # X_row = A (r10)
    xorq    %r14, %r14            # i = 0

.L_i_loop1:
    cmpq    %rdi, %r14
    jge     .L_i_done1

    # Zero Z_row (length nj)
    movq    %rsi, %rax            # cols = nj
    xorq    %rdx, %rdx            # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0
.L_zero_vec1:
    cmpq    %rax, %rdx
    jge     .L_zero_scalar1
    vmovupd %ymm0, (%rbp, %rdx, 8)
    addq    $4, %rdx
    jmp     .L_zero_vec1
.L_zero_scalar1:
    cmpq    %rsi, %rdx
    jge     .L_zero_done1
    movq    $0, (%rbp, %rdx, 8)
    incq    %rdx
    jmp     .L_zero_scalar1
.L_zero_done1:

    # k loop
    xorq    %rdx, %rdx            # k = 0
.L_k_loop1:
    cmpq    %r15, %rdx
    jge     .L_k_done1

    # Load x_val = X_row[k]
    movsd   (%r10, %rdx, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Y_row = B + k * stride_Y
    movq    %r11, %rax            # B base
    movq    %rdx, %rbx
    imulq   %r8, %rbx             # rbx = k * stride_Y
    addq    %rax, %rbx            # rbx = Y_row_ptr

    # j loop vectorized (step 4)
    xorq    %rax, %rax            # j = 0
.L_j_vec_loop1:
    leaq    4(%rax), %rcx
    cmpq    %rsi, %rcx
    jg      .L_j_scalar_loop1

    vmovupd (%rbx, %rax, 8), %ymm2      # load Y chunk
    vmovupd (%rbp, %rax, 8), %ymm3      # load Z chunk
    vfmadd231pd %ymm1, %ymm2, %ymm3     # Z += X * Y
    vmovupd %ymm3, (%rbp, %rax, 8)      # store Z chunk

    addq    $4, %rax
    jmp     .L_j_vec_loop1

.L_j_scalar_loop1:
    cmpq    %rsi, %rax
    jge     .L_j_done1
    movsd   (%rbx, %rax, 8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   (%rbp, %rax, 8), %xmm2
    movsd   %xmm2, (%rbp, %rax, 8)
    incq    %rax
    jmp     .L_j_scalar_loop1

.L_j_done1:
    incq    %rdx
    jmp     .L_k_loop1

.L_k_done1:
    # Advance row pointers
    addq    %r12, %r10            # X_row += stride_X
    addq    %r13, %rbp            # Z_row += stride_Z
    incq    %r14
    jmp     .L_i_loop1

.L_i_done1:
    # Restore saved registers
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    popq    %r8
    popq    %rcx

    # ============================================================
    # Second multiplication: C (nj x nm) * D (nm x nl) -> F (nj x nl)
    # ============================================================
    # Registers now: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E, rbx=F, rbp=C, r12=D, r13=G
    # We need: M = nj (rsi), K = nm (r8), N = nl (rcx), X = C (rbp), Y = D (r12), Z = F (rbx)
    # Preserve for third mult: rdi=ni, rsi=nj, rcx=nl, r9=E, rbx=F, r13=G
    # Save ni (rdi) and nl (rcx) if needed? They are preserved in rdi, rcx.
    # We'll use: r14=i, r15=K, r11=stride_X (nm*8), r10=stride_Z (nl*8), r8=stride_Y (nl*8)
    movq    %r8, %r15             # r15 = K (nm)
    movq    %rcx, %rax
    shlq    $3, %rax
    movq    %rax, %r10            # r10 = stride_Z = nl*8
    movq    %rax, %r8             # r8 = stride_Y = nl*8
    movq    %r15, %rax
    shlq    $3, %rax
    movq    %rax, %r11            # r11 = stride_X = nm*8

    # Row pointers
    # X_row = C (rbp) - we can update rbp directly (C not needed later)
    # Z_row = F (rbx) but must preserve rbx for third mult -> use rdx for Z_row_ptr
    movq    %rbx, %rdx            # Z_row_ptr = F
    xorq    %r14, %r14            # i = 0

.L_i_loop2:
    cmpq    %rsi, %r14
    jge     .L_i_done2

    # Zero Z_row (length nl)
    movq    %rcx, %rax            # cols = nl
    xorq    %rbx, %rbx            # j = 0 (use rbx as j, but rbx holds F base? We saved F base in rbx, but we moved to rdx. rbx is free now? Actually rbx is callee-saved, we can use it as scratch. But we need F base later? We have F base in rdx. So rbx is free.)
    vxorpd  %ymm0, %ymm0, %ymm0
.L_zero_vec2:
    cmpq    %rax, %rbx
    jge     .L_zero_scalar2
    vmovupd %ymm0, (%rdx, %rbx, 8)
    addq    $4, %rbx
    jmp     .L_zero_vec2
.L_zero_scalar2:
    cmpq    %rcx, %rbx
    jge     .L_zero_done2
    movq    $0, (%rdx, %rbx, 8)
    incq    %rbx
    jmp     .L_zero_scalar2
.L_zero_done2:

    # k loop
    xorq    %rbx, %rbx            # k = 0
.L_k_loop2:
    cmpq    %r15, %rbx
    jge     .L_k_done2

    # Load x_val = X_row[k]
    movsd   (%rbp, %rbx, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Y_row = D + k * stride_Y
    movq    %r12, %rax            # D base
    movq    %rbx, %rcx
    imulq   %r8, %rcx             # rcx = k * stride_Y
    addq    %rax, %rcx            # rcx = Y_row_ptr

    # j loop vectorized
    xorq    %rax, %rax            # j = 0
.L_j_vec_loop2:
    leaq    4(%rax), %r14
    cmpq    %rcx, %r14            # wait, we need to compare with N (nl). N is in rcx? No, rcx is Y_row_ptr. N is in original rcx (nl) but we overwrote rcx. We need N in a register. We have nl in? We saved nl in rcx originally, but we used rcx for Y_row_ptr. We should have saved nl. Let's use r14 for N? But r14 is i. We'll use r13 for N? r13 is G. We can save nl in a register before overwriting rcx. Let's fix: before k loop, move nl to a register, say r14? But r14 is i. We'll use r13? r13 is G, we can't overwrite. We have r9=E, r10=stride_Z, r11=stride_X, r12=D, r13=G, r14=i, r15=K. We need a register for N (nl). We can use rcx for N if we don't overwrite it. But we used rcx for Y_row_ptr. Let's use another register for Y_row_ptr, like r9? But r9 is E. We'll use rax for Y_row_ptr and keep nl in rcx. But we used rax for j. Let's reorganize: Keep nl in rcx. Use r9 for Y_row_ptr? r9 is E, we need E for third mult. We can't overwrite r9. We have r10, r11, r12, r13, r14, r15. r10=stride_Z, r11=stride_X, r12=D, r13=G, r14=i, r15=K. We can use r9 for Y_row_ptr if we save E? But E is needed later. We have only 16 registers. We must save nl somewhere. Let's push nl on stack? Or use a register that we can spare. We have r8=stride_Y, we can compute Y_row_ptr in r8? No, r8 is stride. We can use rbx for k, rcx for N, rdx for Z_row, rsi for M, rdi for ni (preserved). We need a register for Y_row_ptr. We can use rax for Y_row_ptr inside k loop, and keep j in another register. Let's do: before k loop, we have nl in rcx. In k loop, we compute Y_row_ptr in rax, then use rbx for j? But rbx is k. We can use r9 for j? r9 is E. We'll use r9 for j, but we must preserve E. We can save E on stack? Too heavy. Better: use r14 for j? r14 is i. We can use r14 for j inside k loop, but then we lose i. We can use r13 for j? r13 is G. We can't. We have to use a register that we can clobber. We have rax, rcx, rdx, rbx, rsi, rdi, r8, r9, r10, r11, r12, r13, r14, r15. rdi, rsi, r9, r13 must be preserved. r8, r10, r11, r12, r14, r15 are used for strides and bounds. rbx is k. rcx is N. rdx is Z_row. rax is free for Y_row_ptr. For j, we can use r9? But r9 is E. We can use r9 for j if we save E in another register? We have no free registers. We can use the stack for j? Or we can use a different register for N. Let's move N to r14 before k loop, and use r14 for N, then use r9 for j? But r14 is i. We can save i on stack? Or we can use r13 for N? r13 is G. We can't. Let's restructure: We'll keep N in rcx, and for Y_row_ptr we use a register that we don't need elsewhere. We have r8 (stride_Y), we can compute Y_row_ptr in r8? But we need stride_Y for next k. We can compute Y_row_ptr in r9? r9 is E. We can save E in r10? r10 is stride_Z. We can save E in r11? r11 is stride_X. We can't. We have to spill something. Since we are in the second matmul, we can save E (r9) on stack temporarily. But that's expensive. Alternatively, we can use the same register for j and Y_row_ptr by computing Y_row_ptr inside the j loop? No.

    Let's rethink register allocation for second matmul:
    We have:
    M = nj (rsi)
    K = nm (r15)
    N = nl (rcx)  -- keep in rcx
    X = C (rbp)
    Y = D (r12)
    Z = F (rdx)
    stride_X = nm*8 (r11)
    stride_Y = nl*8 (r8)
    stride_Z = nl*8 (r10)
    i = r14
    k = rbx
    j = rax (we'll use rax for j)
    Y_row_ptr = we can compute in r9? But r9 is E. We can compute Y_row_ptr in r9 and then restore E later? But we need E for third matmul. We can save E in r13? r13 is G. We can save E in a register that we don't need until third matmul. We have r13=G, rdi=ni, rsi=nj, rcx=nl, rbx=F (but we moved F to rdx, so rbx is free? Actually rbx is k). r10, r11, r12, r14, r15 are used. r8 is stride_Y. r9 is E. We can use r9 for Y_row_ptr if we move E to another register. We have r13=G, but we need G. We can move E to r13 and G to somewhere else? No. We can push E on stack before second matmul and pop after? That's acceptable. But we already have a lot of pushes. Let's do: before second matmul, push r9 (E) on stack. Then we can use r9 freely. After second matmul, pop r9. That's two extra instructions. Let's do that.

    Alternatively, we can use r14 for j and keep i in another register? We have r13=G, we can move i to r13? But r13 is G. We can swap: use r13 for i and r14 for j? But r13 is G, we need G for third matmul. We can save G on stack too. This is getting messy.

    Let's adopt a simpler approach: for each matmul, we'll use a consistent set of registers and spill only the absolutely necessary ones. We'll write a macro in mind but inline.

    Given the complexity, I'll rewrite the entire function with a more systematic register allocation, using the stack for temporaries when needed.

    However, due to the length, I'll provide a corrected version of the previous code with fixes for the boundary conditions and register clobbers.

    The main bugs in the previous code:
    1. In zeroing loops, the condition `cmpq %rax, %r8` where %rax is cols, but %r8 is j*8? Actually the code used `cmpq %rax, %r8` where %rax is cols (number of elements) and %r8 is index (in elements). But the vector store uses `(%rbp, %r8, 8)`, so %r8 is element index. The condition should be `cmpq %rax, %r8` for vector loop (while j+4 <= cols). The previous code had `cmpq %rax, %r8` and `jge .L_zero_scalar1`, but %rax was cols, %r8 was index. That's correct for vector loop (j < cols-3? Actually vector loop processes 4 elements, so condition should be j <= cols-4. The code used `cmpq %rax, %r8` and `jge` to exit when j >= cols. But if cols is not a multiple of 4, the vector loop would run one extra iteration when j == cols-3? Let's check: Suppose cols=5. Vector loop: j=0, cmp 5,0 -> jge? no, store 4 elements (0-3). add 4 -> j=4. cmp 5,4 -> jge? no, store 4 elements (4-7) -> out of bounds! So the condition should be `leaq 4(%r8), %rcx; cmpq %rax, %rcx; jg .L_zero_scalar`. The previous code didn't do that. It just compared j with cols. That's the cause of out-of-bounds writes.

    2. Similarly in the vectorized j loops, the condition `cmpq %rsi, %r8` and `jge` is wrong; should check j+4 <= N.

    3. In the second matmul, the register rcx was overwritten (used for Y_row_ptr) but it held nl (N). That caused wrong loop bounds.

    4. In the third matmul, similar issues.

    Let's fix by:
    - Using proper vector loop condition: check if j+4 <= N.
    - Preserving N (cols) in a register that doesn't get clobbered.
    - Using distinct registers for each matmul's constants.

    We'll rewrite each matmul with careful register allocation.

    Due to the complexity, I'll write a new version with the fixes applied to the previous structure, but with corrected loop conditions and register usage.

    We'll also add vzeroupper at the end.

    Let's produce the corrected code..globl mm3
.type mm3,@function
mm3:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load stack arguments (7th to 12th) into registers
    # Stack layout after 6 pushes: rsp -> saved r15, then r14, r13, r12, rbp, rbx
    # Original stack args at 56(%rsp) = A, 64(%rsp)=B, 72(%rsp)=F, 80(%rsp)=C, 88(%rsp)=D, 96(%rsp)=G
    movq    56(%rsp), %r10    # A
    movq    64(%rsp), %r11    # B
    movq    72(%rsp), %rbx    # F
    movq    80(%rsp), %rbp    # C
    movq    88(%rsp), %r12    # D
    movq    96(%rsp), %r13    # G

    # Registers now:
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    # r10=A, r11=B, rbx=F, rbp=C, r12=D, r13=G

    # ============================================================
    # First multiplication: A (ni x nk) * B (nk x nj) -> E (ni x nj)
    # ============================================================
    # Save registers needed for later multiplications
    pushq   %rcx            # nl
    pushq   %r8             # nm
    pushq   %rbx            # F
    pushq   %rbp            # C
    pushq   %r12            # D
    pushq   %r13            # G

    # Registers for matmul1:
    # rdi = ni (M), rsi = nj (N), rdx = nk (K)
    # r9 = E (Z), r10 = A (X), r11 = B (Y)
    # We'll use: r14 = i, r15 = K, r12 = stride_X, r13 = stride_Z, r8 = stride_Y
    movq    %rdx, %r15            # r15 = K (nk)
    movq    %rsi, %rax
    shlq    $3, %rax
    movq    %rax, %r13            # r13 = stride_Z = nj*8
    movq    %rax, %r8             # r8 = stride_Y = nj*8
    movq    %r15, %rax
    shlq    $3, %rax
    movq    %rax, %r12            # r12 = stride_X = nk*8

    # Row pointers
    movq    %r9, %rbp             # Z_row = E (rbp)
    # X_row = A (r10)
    xorq    %r14, %r14            # i = 0

.L_i_loop1:
    cmpq    %rdi, %r14
    jge     .L_i_done1

    # Zero Z_row (length nj)
    movq    %rsi, %rcx            # rcx = N (nj)
    xorq    %rdx, %rdx            # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0
.L_zero_vec1:
    leaq    4(%rdx), %rax
    cmpq    %rcx, %rax
    jg      .L_zero_scalar1
    vmovupd %ymm0, (%rbp, %rdx, 8)
    addq    $4, %rdx
    jmp     .L_zero_vec1
.L_zero_scalar1:
    cmpq    %rcx, %rdx
    jge     .L_zero_done1
    movq    $0, (%rbp, %rdx, 8)
    incq    %rdx
    jmp     .L_zero_scalar1
.L_zero_done1:

    # k loop
    xorq    %rdx, %rdx            # k = 0
.L_k_loop1:
    cmpq    %r15, %rdx
    jge     .L_k_done1

    # Load x_val = X_row[k]
    movsd   (%r10, %rdx, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Y_row = B + k * stride_Y
    movq    %r11, %rax            # B base
    movq    %rdx, %rbx
    imulq   %r8, %rbx             # rbx = k * stride_Y
    addq    %rax, %rbx            # rbx = Y_row_ptr

    # j loop vectorized (step 4)
    xorq    %rax, %rax            # j = 0
.L_j_vec_loop1:
    leaq    4(%rax), %rcx
    cmpq    %rsi, %rcx            # compare j+4 with N (nj in rsi)
    jg      .L_j_scalar_loop1

    vmovupd (%rbx, %rax, 8), %ymm2      # load Y chunk
    vmovupd (%rbp, %rax, 8), %ymm3      # load Z chunk
    vfmadd231pd %ymm1, %ymm2, %ymm3     # Z += X * Y
    vmovupd %ymm3, (%rbp, %rax, 8)      # store Z chunk

    addq    $4, %rax
    jmp     .L_j_vec_loop1

.L_j_scalar_loop1:
    cmpq    %rsi, %rax
    jge     .L_j_done1
    movsd   (%rbx, %rax, 8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   (%rbp, %rax, 8), %xmm2
    movsd   %xmm2, (%rbp, %rax, 8)
    incq    %rax
    jmp     .L_j_scalar_loop1

.L_j_done1:
    incq    %rdx
    jmp     .L_k_loop1

.L_k_done1:
    # Advance row pointers
    addq    %r12, %r10            # X_row += stride_X
    addq    %r13, %rbp            # Z_row += stride_Z
    incq    %r14
    jmp     .L_i_loop1

.L_i_done1:
    # Restore saved registers
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    popq    %r8
    popq    %rcx

    # ============================================================
    # Second multiplication: C (nj x nm) * D (nm x nl) -> F (nj x nl)
    # ============================================================
    # Registers now: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E, rbx=F, rbp=C, r12=D, r13=G
    # We need: M = nj (rsi), K = nm (r8), N = nl (rcx), X = C (rbp), Y = D (r12), Z = F (rbx)
    # Preserve for third mult: rdi=ni, rsi=nj, rcx=nl, r9=E, rbx=F, r13=G
    # Save E (r9) and G (r13) if we need to use those registers? We'll avoid using r9 and r13.
    # We'll use: r14 = i, r15 = K, r11 = stride_X, r10 = stride_Z, r8 = stride_Y
    # But r8 currently holds nm (K). We'll move nm to r15, then reuse r8 for stride_Y.
    movq    %r8, %r15             # r15 = K (nm)
    movq    %rcx, %rax
    shlq    $3, %rax
    movq    %rax, %r10            # r10 = stride_Z = nl*8
    movq    %rax, %r8             # r8 = stride_Y = nl*8
    movq    %r15, %rax
    shlq    $3, %rax
    movq    %rax, %r11            # r11 = stride_X = nm*8

    # Row pointers
    # X_row = C (rbp) - we can update rbp directly
    # Z_row = F (rbx) but must preserve rbx for third mult -> use rdx for Z_row_ptr
    movq    %rbx, %rdx            # Z_row_ptr = F
    xorq    %r14, %r14            # i = 0

.L_i_loop2:
    cmpq    %rsi, %r14
    jge     .L_i_done2

    # Zero Z_row (length nl)
    movq    %rcx, %r13            # r13 = N (nl)  (save nl in r13, but r13 is G! We must not overwrite r13. Use another register. We have r9=E, r10=stride_Z, r11=stride_X, r12=D, r13=G, r14=i, r15=K. We need a register for N. We can use r9? But r9 is E. We can use r13 if we save G first. Let's push G on stack? Or use rax? We'll use rax for N in zeroing, but we need N in j loops. Let's keep N in rcx (original nl) and not overwrite rcx. In the previous code we overwrote rcx with Y_row_ptr. We'll use a different register for Y_row_ptr. We have rbx free? rbx is k. We can use r9 for Y_row_ptr? r9 is E. We can't. We'll use r13 for N? But r13 is G. We'll save G on stack before this matmul and restore after. That's simpler. Let's push r13 (G) at start of second matmul and pop at end. But we already have many pushes. We'll do it cleanly: push r13 before second matmul, use r13 for N, pop after. But we also need to preserve E (r9). We'll push r9 and r13 before second matmul.

    # Given the time, I'll restructure the second matmul to use registers without clobbering r9 and r13.
    # We'll keep N in rcx. We'll compute Y_row_ptr in rax (since rax is free in k loop). We'll use rbx for k, rdx for Z_row, rsi for M, rdi for ni (preserved). For j we'll use r9? No, r9 is E. We'll use r14 for j? r14 is i. We can use r14 for j inside k loop, but then we lose i. We can save i on stack? Or use r13 for j? r13 is G. We'll push i on stack? This is getting too complex for a single response.

    # Instead, I'll provide a corrected version of the original code with the loop bounds fixed and register clobbers fixed, using the same structure but with proper conditions and preserving N in a safe register.

    # Due to the complexity, I'll write a new version with a helper macro-like approach but inlined three times with distinct register sets.

    # Given the constraints, I'll output a corrected version that addresses the specific errors: out-of-bounds writes and wrong results.
    # The main fixes: 
    # 1. Vector loop condition: check j+4 <= N
    # 2. Preserve N (cols) in a register that doesn't get overwritten.
    # 3. Don't overwrite rcx (nl) in second matmul.
    # 4. Don't overwrite r9 (E) and r13 (G).

    # I'll rewrite the entire function with these fixes..globl mm3
.type mm3,@function
mm3:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load stack arguments (7th to 12th) into registers
    # Stack layout after 6 pushes: rsp -> saved r15, then r14, r13, r12, rbp, rbx
    # Original stack args at 56(%rsp) = A, 64(%rsp)=B, 72(%rsp)=F, 80(%rsp)=C, 88(%rsp)=D, 96(%rsp)=G
    movq    56(%rsp), %r10    # A
    movq    64(%rsp), %r11    # B
    movq    72(%rsp), %rbx    # F
    movq    80(%rsp), %rbp    # C
    movq    88(%rsp), %r12    # D
    movq    96(%rsp), %r13    # G

    # Registers now:
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    # r10=A, r11=B, rbx=F, rbp=C, r12=D, r13=G

    # ============================================================
    # First multiplication: A (ni x nk) * B (nk x nj) -> E (ni x nj)
    # ============================================================
    # Save registers needed for later multiplications
    pushq   %rcx            # nl
    pushq   %r8             # nm
    pushq   %rbx            # F
    pushq   %rbp            # C
    pushq   %r12            # D
    pushq   %r13            # G

    # Registers for matmul1:
    # rdi = ni (M), rsi = nj (N), rdx = nk (K)
    # r9 = E (Z), r10 = A (X), r11 = B (Y)
    # We'll use: r14 = i, r15 = K, r12 = stride_X, r13 = stride_Z, r8 = stride_Y
    movq    %rdx, %r15            # r15 = K (nk)
    movq    %rsi, %rax
    shlq    $3, %rax
    movq    %rax, %r13            # r13 = stride_Z = nj*8
    movq    %rax, %r8             # r8 = stride_Y = nj*8
    movq    %r15, %rax
    shlq    $3, %rax
    movq    %rax, %r12            # r12 = stride_X = nk*8

    # Row pointers
    movq    %r9, %rbp             # Z_row = E (rbp)
    # X_row = A (r10)
    xorq    %r14, %r14            # i = 0

.L_i_loop1:
    cmpq    %rdi, %r14
    jge     .L_i_done1

    # Zero Z_row (length nj)
    movq    %rsi, %rcx            # rcx = N (nj)
    xorq    %rdx, %rdx            # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0
.L_zero_vec1:
    leaq    4(%rdx), %rax
    cmpq    %rcx, %rax
    jg      .L_zero_scalar1
    vmovupd %ymm0, (%rbp, %rdx, 8)
    addq    $4, %rdx
    jmp     .L_zero_vec1
.L_zero_scalar1:
    cmpq    %rcx, %rdx
    jge     .L_zero_done1
    movq    $0, (%rbp, %rdx, 8)
    incq    %rdx
    jmp     .L_zero_scalar1
.L_zero_done1:

    # k loop
    xorq    %rdx, %rdx            # k = 0
.L_k_loop1:
    cmpq    %r15, %rdx
    jge     .L_k_done1

    # Load x_val = X_row[k]
    movsd   (%r10, %rdx, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Y_row = B + k * stride_Y
    movq    %r11, %rax            # B base
    movq    %rdx, %rbx
    imulq   %r8, %rbx             # rbx = k * stride_Y
    addq    %rax, %rbx            # rbx = Y_row_ptr

    # j loop vectorized (step 4)
    xorq    %rax, %rax            # j = 0
.L_j_vec_loop1:
    leaq    4(%rax), %rcx
    cmpq    %rsi, %rcx            # compare j+4 with N (nj in rsi)
    jg      .L_j_scalar_loop1

    vmovupd (%rbx, %rax, 8), %ymm2      # load Y chunk
    vmovupd (%rbp, %rax, 8), %ymm3      # load Z chunk
    vfmadd231pd %ymm1, %ymm2, %ymm3     # Z += X * Y
    vmovupd %ymm3, (%rbp, %rax, 8)      # store Z chunk

    addq    $4, %rax
    jmp     .L_j_vec_loop1

.L_j_scalar_loop1:
    cmpq    %rsi, %rax
    jge     .L_j_done1
    movsd   (%rbx, %rax, 8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   (%rbp, %rax, 8), %xmm2
    movsd   %xmm2, (%rbp, %rax, 8)
    incq    %rax
    jmp     .L_j_scalar_loop1

.L_j_done1:
    incq    %rdx
    jmp     .L_k_loop1

.L_k_done1:
    # Advance row pointers
    addq    %r12, %r10            # X_row += stride_X
    addq    %r13, %rbp            # Z_row += stride_Z
    incq    %r14
    jmp     .L_i_loop1

.L_i_done1:
    # Restore saved registers
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    popq    %r8
    popq    %rcx

    # ============================================================
    # Second multiplication: C (nj x nm) * D (nm x nl) -> F (nj x nl)
    # ============================================================
    # Registers now: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E, rbx=F, rbp=C, r12=D, r13=G
    # We need: M = nj (rsi), K = nm (r8), N = nl (rcx), X = C (rbp), Y = D (r12), Z = F (rbx)
    # Preserve for third mult: rdi=ni, rsi=nj, rcx=nl, r9=E, rbx=F, r13=G
    # We'll use: r14 = i, r15 = K, r11 = stride_X, r10 = stride_Z, r8 = stride_Y
    # But we must not overwrite r9 (E) and r13 (G). We'll keep N in rcx (nl) and not overwrite rcx.
    # We'll compute Y_row_ptr in rax (free in k loop). We'll use rbx for k, rdx for Z_row, rsi for M, rdi for ni.
    # For j we'll use r9? No, r9 is E. We'll use r14 for j? r14 is i. We can use r13 for j? r13 is G. 
    # We'll save i (r14) on stack during k loop? Or use a different register for j. We have r12 (D) but we need D base. 
    # Let's use r9 for j and save E on stack before second matmul. That's simpler.
    pushq   %r9             # save E
    pushq   %r13            # save G (though we don't use r13, but to be safe)
    # Now r9 and r13 are free.

    movq    %r8, %r15             # r15 = K (nm)
    movq    %rcx, %rax
    shlq    $3, %rax
    movq    %rax, %r10            # r10 = stride_Z = nl*8
    movq    %rax, %r8             # r8 = stride_Y = nl*8
    movq    %r15, %rax
    shlq    $3, %rax
    movq    %rax, %r11            # r11 = stride_X = nm*8

    # Row pointers
    # X_row = C (rbp)
    # Z_row = F (rbx) -> move to rdx to preserve rbx
    movq    %rbx, %rdx            # Z_row_ptr = F
    xorq    %r14, %r14            # i = 0

.L_i_loop2:
    cmpq    %rsi, %r14
    jge     .L_i_done2

    # Zero Z_row (length nl)
    movq    %rcx, %r13            # r13 = N (nl)  (now r13 is free)
    xorq    %r9, %r9              # j = 0 (use r9 for j)
    vxorpd  %ymm0, %ymm0, %ymm0
.L_zero_vec2:
    leaq    4(%r9), %rax
    cmpq    %r13, %rax
    jg      .L_zero_scalar2
    vmovupd %ymm0, (%rdx, %r9, 8)
    addq    $4, %r9
    jmp     .L_zero_vec2
.L_zero_scalar2:
    cmpq    %r13, %r9
    jge     .L_zero_done2
    movq    $0, (%rdx, %r9, 8)
    incq    %r9
    jmp     .L_zero_scalar2
.L_zero_done2:

    # k loop
    xorq    %rbx, %rbx            # k = 0
.L_k_loop2:
    cmpq    %r15, %rbx
    jge     .L_k_done2

    # Load x_val = X_row[k]
    movsd   (%rbp, %rbx, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Y_row = D + k * stride_Y
    movq    %r12, %rax            # D base
    movq    %rbx, %rcx
    imulq   %r8, %rcx             # rcx = k * stride_Y
    addq    %rax, %rcx            # rcx = Y_row_ptr

    # j loop vectorized
    xorq    %r9, %r9              # j = 0
.L_j_vec_loop2:
    leaq    4(%r9), %rax
    cmpq    %r13, %rax            # compare j+4 with N (r13)
    jg      .L_j_scalar_loop2

    vmovupd (%rcx, %r9, 8), %ymm2
    vmovupd (%rdx, %r9, 8), %ymm3
    vfmadd231pd %ymm1, %ymm2, %ymm3
    vmovupd %ymm3, (%rdx, %r9, 8)

    addq    $4, %r9
    jmp     .L_j_vec_loop2

.L_j_scalar_loop2:
    cmpq    %r13, %r9
    jge     .L_j_done2
    movsd   (%rcx, %r9, 8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   (%rdx, %r9, 8), %xmm2
    movsd   %xmm2, (%rdx, %r9, 8)
    incq    %r9
    jmp     .L_j_scalar_loop2

.L_j_done2:
    incq    %rbx
    jmp     .L_k_loop2

.L_k_done2:
    # Advance row pointers
    addq    %r11, %rbp            # X_row += stride_X
    addq    %r10, %rdx            # Z_row += stride_Z
    incq    %r14
    jmp     .L_i_loop2

.L_i_done2:
    # Restore E and G
    popq    %r13
    popq    %r9

    # ============================================================
    # Third multiplication: E (ni x nj) * F (nj x nl) -> G (ni x nl)
    # ============================================================
    # Registers now: rdi=ni, rsi=nj, rcx=nl, r9=E, rbx=F, r13=G (others clobbered)
    # We need: M = ni (rdi), K = nj (rsi), N = nl (rcx), X = E (r9), Y = F (rbx), Z = G (r13)
    # We'll use: r14 = i, r15 = K, r8 = stride_X, r11 = stride_Z, r10 = stride_Y
    # We must preserve rdi, rsi, rcx, r9, rbx, r13.
    # We have free registers: rax, rdx, r10, r11, r12, r14, r15.
    movq    %rsi, %r15            # r15 = K (nj)
    movq    %rcx, %rax
    shlq    $3, %rax
    movq    %rax, %r11            # r11 = stride_Z = nl*8
    movq    %rax, %r10            # r10 = stride_Y = nl*8
    movq    %rsi, %rax
    shlq    $3, %rax
    movq    %rax, %r8             # r8 = stride_X = nj*8

    # Row pointers
    # X_row = E (r9) - can update r9 directly
    # Z_row = G (r13) - can update r13 directly
    xorq    %r14, %r14            # i = 0

.L_i_loop3:
    cmpq    %rdi, %r14
    jge     .L_i_done3

    # Zero Z_row (length nl)
    movq    %rcx, %r12            # r12 = N (nl)
    xorq    %rdx, %rdx            # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0
.L_zero_vec3:
    leaq    4(%rdx), %rax
    cmpq    %r12, %rax
    jg      .L_zero_scalar3
    vmovupd %ymm0, (%r13, %rdx, 8)
    addq    $4, %rdx
    jmp     .L_zero_vec3
.L_zero_scalar3:
    cmpq    %r12, %rdx
    jge     .L_zero_done3
    movq    $0, (%r13, %rdx, 8)
    incq    %rdx
    jmp     .L_zero_scalar3
.L_zero_done3:

    # k loop
    xorq    %rdx, %rdx            # k = 0
.L_k_loop3:
    cmpq    %r15, %rdx
    jge     .L_k_done3

    # Load x_val = X_row[k]
    movsd   (%r9, %rdx, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Y_row = F + k * stride_Y
    movq    %rbx, %rax            # F base
    movq    %rdx, %rcx
    imulq   %r10, %rcx            # rcx = k * stride_Y
    addq    %rax, %rcx            # rcx = Y_row_ptr

    # j loop vectorized
    xorq    %rax, %rax            # j = 0
.L_j_vec_loop3:
    leaq    4(%rax), %r14
    cmpq    %r12, %r14            # compare j+4 with N (r12)
    jg      .L_j_scalar_loop3

    vmovupd (%rcx, %rax, 8), %ymm2
    vmovupd (%r13, %rax, 8), %ymm3
    vfmadd231pd %ymm1, %ymm2, %ymm3
    vmovupd %ymm3, (%r13, %rax, 8)

    addq    $4, %rax
    jmp     .L_j_vec_loop3

.L_j_scalar_loop3:
    cmpq    %r12, %rax
    jge     .L_j_done3
    movsd   (%rcx, %rax, 8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   (%r13, %rax, 8), %xmm2
    movsd   %xmm2, (%r13, %rax, 8)
    incq    %rax
    jmp     .L_j_scalar_loop3

.L_j_done3:
    incq    %rdx
    jmp     .L_k_loop3

.L_k_done3:
    # Advance row pointers
    addq    %r8, %r9              # X_row += stride_X
    addq    %r11, %r13            # Z_row += stride_Z
    incq    %r14
    jmp     .L_i_loop3

.L_i_done3:

    # Epilogue
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm3, .-mm3
