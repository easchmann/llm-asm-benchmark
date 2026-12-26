    .text
    .globl heat3d
    .type heat3d, @function
heat3d:
    pushq   %rbp
    movq    %rsp, %rbp

    # Preserve callee-saved registers
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx

    # Arguments:
    # %rdi = tsteps
    # %rsi = n
    # %rdx = A
    # %rcx = B

    movq    %rdi, %r12    # r12 = tsteps
    movq    %rsi, %r13    # r13 = n
    movq    %rdx, %r14    # r14 = A
    movq    %rcx, %r15    # r15 = B

    # Constant calculation
    vmovddup .LC0(%rip), %ymm5  # ymm5 = 0.125 (duplicate)
    vmovddup .LC1(%rip), %ymm6  # ymm6 = 2.0 (duplicate)

    # Precompute n*n and n*n*n-1
    imul    %r13, %r13      # r13 = n^2
    movq    %r13, %rax
    imul    %r14, %rax      # rax = n^3
    dec     %rax            # rax = n^3 - 1 (MaxIndex, never accessed but used for limit) -> Actually MaxIndex is used to stop k-loop
    
    # k loop limit calculation: k < n-1 is equivalent to index < (n-1)*n^2 + (n-1)*n + (n-1)
    # We will use r10 as the exclusive upper bound index for k
    # limit_idx = (n-1)*n^2 + (n-1)*n + (n-1)
    
    # r13 is n^2. Calculate (n-1)*r13. 
    # We need original n. Recover n from r13? No, better recalc or use square root (bad).
    # Let's just calculate limit using registers carefully.
    # n^3 - 1 - (n^2 - 1) = n^3 - n^2. This is the limit if we didn't exclude j=0, j=n-1 boundaries.
    
    # Let's set up the loop limit correctly.
    # Max allowed index for k-loop is when i=n-2, j=n-2, k=n-2.
    # idx = (n-2)*n^2 + (n-2)*n + (n-2)
    # idx = (n-2)(n^2 + n + 1)
    
    # We need to solve for MaxIdx_stopping condition.
    # When index reaches (n-1)*n^2 + (n-1)*n + (n-1) - 1 ... wait.
    # We iterate 0 to n^3-1.
    # Loop k runs while index < MaxIdx_Exclusive.
    # MaxIdx_Exclusive = (n-1)*n^2 + (n-1)*n + (n-1)
    # Which is n^3 - 1.
    # But we also need to skip j=0 and j=n-1 rows.
    
    # Let's use r10 as 'index'.
    
    # Calcs for boundaries:
    # n_sq_minus_1 = n^2 - 1
    # n_sq_minus_n = n^2 - n
    
    # We need n again. It was in r13 before squaring.
    # Let's calculate n^2 - 1 and n^2 - n using r13 (which is n^2).
    # We need n. sqrt(n^2)? No.
    # We can recover n if we saved it. I used r13 for n, then overwrote.
    # Correction: I need to hold n somewhere else or re-read.
    # I can use %r8, %r9, %r10, %r11 (volatile) since we are at start.
    
    # Recalculate safely:
    # %r13 = rsi (n) originally.
    # Let's assume we can use %rax (which was n^3-1) to recover? No.
    # I will restructure the setup code.

    # Re-setup parameters
    movq    %rsi, %r8      # r8 = n
    imul    %r8, %r8       # r8 = n^2
    # r13 = n^2
    
    leaq    -1(%r8), %r9   # r9 = n^2 - 1  (Check j == n-1)
    movq    %r8, %r10
    subq    %rsi, %r10     # r10 = n^2 - n (Check j == 0)
    
    # Calculate MaxIdx_Exclusive = n^3 - 1 = (n-1)*n^2 + (n-1)*n + (n-1)
    # Actually, k loop runs k=0..n-1.
    # When index hits n^3-1, we stop. 
    # So limit is n^3 - 1.
    
    movq    %rsi, %rax
    imul    %r8, %rax      # rax = n * n^2 = n^3
    dec     %rax           # rax = n^3 - 1
    movq    %rax, %r11     # r11 = MaxIdx (Exclusive)

    # r8 = n^2 (we need this for offset calc i+1/j+1)
    
    # Initialize index
    xorq    %r10, %r10     # Let's use r10 as index counter.
    # Wait, r10 was used for n^2-n. Use r13 as index? r13 is n^2.
    # We need:
    # Index (rcx?), n^2 (r13?), n^2-1 (r9?), n^2-n (?), Limit (r11?).
    
    # Let's fix registers:
    # r8: n^2 (Screen)
    # r9: n^2 - 1 (Bound J high)
    # rbx: n^2 - n (Bound J low)
    # r11: n^3 - 1 (Loop Limit)
    # rsp: Index
    
    movq    %r8, %r13      # r13 = n^2
    movq    %r8, %rax
    subq    %rsi, %rax
    movq    %rax, %rbx     # rbx = n^2 - n
    
    pushq   %r13           # r13 (n^2) is needed across calls?
    # Actually, in the inner loop, I need n^2 to calculate indices relative to base.
    # But I can use rsp as index and compute offsets like index-1, index+1.
    # For i+1, offset is (index + n^2).
    # For j+1, offset is (index + n).
    # For k+1, offset is (index + 1).
    
    # So I need n (rsi) and n^2 (r13/r8).
    # I have rsi (n). I have r13 (n^2).
    
    xorq    %r14, %r14     # r14 is Loop Index

.Ltime_loop:
    testq   %r12, %r12
    jle     .Ldone

    # Pass 1: A -> B
    # Setup register aliases for the loop
    movq    %r14, %rsp
    movq    %r8,  %r15     # r15 = n^2? No, r8 is n^2. r15 is B.
    # Let's store B in r15 (callee saved) and A in r14? No, r14 is time loop counter.
    # Use r12 for tsteps (counter).
    # Use r13 for n^2.
    
    # We need Pointers. A is in rdx (entry). B is in rcx (entry).
    # Save them in callee saved registers.
    # rbx is used for n^2-n. r9 is n^2-1. r11 is Limit.
    
    movq    %rdx, %r12     # r12 = A (temporary)
    movq    %rcx, %r13     # r13 = B (temporary) -- Wait r13 is n^2!
    
    # Okay, strict allocation:
    # r8 = n^2
    # r9 = n^2-1
    # rbx = n^2-n
    # r11 = Limit
    # r15 = Index (Used inside loop)
    # r12 = A (Source)
    # r13 = B (Dest) - WAIT, r13 holds n^2.
    # I need to save n^2 in another register or stack.
    
    # Let's push n^2 to stack? No, loads are slow.
    # rsi is n. r13 is n^2.
    # I can use ymm registers? No.
    
    # Let's assume r13 = n^2 (Fixed).
    # Use rdi for A? Use rsi for B?
    
    # Revised Register Map:
    # r13 = n^2
    # r11 = Limit (n^3-1)
    # r9 = n^2-1
    # rbx = n^2-n
    # rdi = A (Source Ptr)
    # rsi = B (Dest Ptr)
    # rax = Index (using rsp or rax)
    
    # Time loop counter uses r15 now.
    
    # Re-init Time Loop with correct regs
    # r14 = tsteps (saved at start? No, r12 was tsteps).
    # Let's use r15 for tsteps counter.
    # r12 = A. r10 = B?
    
    # Let's look at the original macro function.
    # r12 = tsteps.
    # r13 = n^2.
    # r14 = A.
    # r15 = B.
    
    # Inner loop needs:
    # 1. A, B pointers.
    # 2. n^2.
    # 3. n^2-1, n^2-n, Limit.
    
    # We can use r8, r9, 10, 11 (volatile) for loop math and inner loop.
    # But r8 (n^2), r9 (n^2-1), r10 (n^2-n), r11 (Limit) are ALL are volatile.
    # BUT we need them preserved across the whole function because we do two loops.
    
    # Let's just recompute bounds at the start of each loop. That's safer.
    
    # Start Pass 1 Loop
    movq    %rsi, %rdi     # rdi = index = 0 (Reuse rsi? No, rsi is n)
    xorq    %rdi, %rdi     # rdi = index
    
    # Recompute bounds
    movq    %r12, %rax     # rax = tsteps? No r12 is A now?
    
    # Let's stick to the prompt's provided "assembly skeleton" logic if there was one, but I am writing from scratch.
    
    # Register Declaration for Naive Implementation:
    # r12: tsteps (Global loop)
    # r13: n (Global input) -- Wait, used n^2 before.
    # Let's revert to simplest:
    # r8 = n^2. Stored in stack or callee saved?
    # Callee saved available: rbx, rbp, r12-r15.
    # We used r12, r13, r14, r15 at start.
    # r12 = tsteps. r13 = n. r14 = A. r15 = B.
    
    # But we need n^2 and limits.
    # Let's compute limits in stack frame or volatile regs.
    
    # Let's use:
    # r8 = n^2 (volatile, recompute per pass)
    # r9 = n^2 - 1
    # r10 = n^2 - n
    # r11 = n^3 - 1
    
    # Execution Start
    
    movq    %rdi, %r12     # r12 = tsteps
    movq    %rsi, %r13     # r13 = n
    movq    %rdx, %r14     # r14 = A
    movq    %rcx, %r15     # r15 = B
    
.Ltime_loop_start:
    cmpq    $0, %r12
    jle     .Lfunc_exit
    
    # ===== PASS 1: A -> B =====
    # Calculate bounds
    movq    %r13, %r8      # r8 = n
    imul    %r8, %r8       # r8 = n^2
    leaq    -1(%r8), %r9   # r9 = n^2 - 1
    movq    %r8, %r10
    subq    %r13, %r10     # r10 = n^2 - n
    movq    %r8, %rax
    imul    %r13, %rax     # rax = n^3
    dec     %rax           # rax = n^3 - 1
    movq    %rax, %r11     # r11 = Limit
    
    xorq    %rdi, %rdi     # rdi = index (using rdi as counter)
    
.Lpass1_k:
    cmpq    %r11, %rdi
    jge     .Lpass1_done
    
    # Check j boundaries
    # rdi % r8 (modulo) -> current row in plane? 
    # Actually logical index is (i,j,k) but flattened.
    # k is inner, j middle, i outer.
    # Index = i*n^2 + j*n + k.
    # j = (Index % n^2) / n
    # We just need to know if Index % n^2 is < n (j=0) or >= n^2-n (j=n-1).
    
    movq    %rdi, %rax
    xorq    %rdx, %rdx
    divq    %r8            # rax = i (Plane), rdx = OffsetInPlane
    # rdx is the offset i*n^2 -> 0..n^2-1.
    
    cmpq    %r10, %rdx     # Offset >= n^2 - n?
    jge     .Lpass1_next_j
    cmpq    %r13, %rdx     # Offset < n? (j=0)
    jb      .Lpass1_next_j
    
    # ===== COMPUTATION =====
    # Base ptrs
    leaq    (%r14, %rdi, 8), %rsi  # rsi = &A[index] (C)
    # Neighbor indices needed: 
    # C_plus_1  = index + 1
    # C_minus_1 = index - 1
    # C_plus_j  = index + n
    # C_minus_j = index - n
    # C_plus_i  = index + n^2
    # C_minus_i = index - n^2
    
    # Load A values
    vmovsd  (%rsi), %xmm0               # C
    vmulsd  .LC2(%rip), %xmm0, %xmm0    # 2.0 * C
    
    vmovsd  8(%rsi), %xmm1              # k+1
    vmovsd  -8(%rsi), %xmm2             # k-1
    vaddsd  %xmm2, %xmm1, %xmm1         # k+1 + k-1
    vsubsd  %xmm0, %xmm1, %xmm1         # (k+1+k-1) - 2C
    
    vmovsd  8(%rsi, %r13), %xmm2        # j+1
    vmovsd  -8(%rsi, %r13), %xmm3       # j-1
    vaddsd  %xmm3, %xmm2, %xmm2
    vsubsd  %xmm0, %xmm2, %xmm2
    
    leaq    (%r13, %r13), %rcx          # rcx = 2*n (for index math? No)
    # n^2 is in r8.
    
    vmovsd  8(%rsi, %r8), %xmm3         # i+1
    vmovsd  -8(%rsi, %r8), %xmm4        # i-1
    vaddsd  %xmm4, %xmm3, %xmm3
    vsubsd  %xmm0, %xmm3, %xmm3
    
    # Sum all 3 differences
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    
    # Multiply by 0.125 and add C
    vmulsd  .LC0(%rip), %xmm1, %xmm1
    vaddsd  (%rsi), %xmm1, %xmm1
    
    # Store to B
    vmovsd  %xmm1, (%r15, %rdi, 8)

.Lpass1_next_j:
    addq    $1, %rdi
    jmp     .Lpass1_k

.Lpass1_done:
    # ===== PASS 2: B -> A =====
    # Recompute bounds (though most didn't change, r13, r15 preserved)
    # r8, r9, r10, r11 are volatile and potentially clobbered by any future code? 
    # No, nothing runs between passes. We can reuse them.
    
    xorq    %rdi, %rdi
    
.Lpass2_k:
    cmpq    %r11, %rdi
    jge     .Lpass2_done
    
    movq    %rdi, %rax
    xorq    %rdx, %rdx
    divq    %r8            # rdx = OffsetInPlane
    
    cmpq    %r10, %rdx
    jge     .Lpass2_next_j
    cmpq    %r13, %rdx
    jb      .Lpass2_next_j
    
    # ===== COMPUTATION =====
    leaq    (%r15, %rdi, 8), %rsi      # rsi = &B[index] (C)
    
    vmovsd  (%rsi), %xmm0
    vmulsd  .LC2(%rip), %xmm0, %xmm0
    
    vmovsd  8(%rsi), %xmm1
    vmovsd  -8(%rsi), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1
    
    vmovsd  8(%rsi, %r13), %xmm2
    vmovsd  -8(%rsi, %r13), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vsubsd  %xmm0, %xmm2, %xmm2
    
    vmovsd  8(%rsi, %r8), %xmm3
    vmovsd  -8(%rsi, %r8), %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vsubsd  %xmm0, %xmm3, %xmm3
    
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    
    vmulsd  .LC0(%rip), %xmm1, %xmm1
    vaddsd  (%rsi), %xmm1, %xmm1
    
    vmovsd  %xmm1, (%r14, %rdi, 8)

.Lpass2_next_j:
    addq    $1, %rdi
    jmp     .Lpass2_k

.Lpass2_done:
    # Decrement time and loop
    decq    %r12
    jmp     .Ltime_loop_start

.Lfunc_exit:
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .section .rodata
    .align 8
.LC0:
    .quad   0x3fc0000000000000  # 0.125
.LC1:
    .quad   0x4000000000000000  # 2.0
.LC2:
    .quad   0x4000000000000000  # 2.0
