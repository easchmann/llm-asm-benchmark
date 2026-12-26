```asm
    .text
    .globl trmm
    .type trmm, @function
trmm:
    # Arguments:
    # %rdi = m
    # %rsi = n
    # %rdx = alpha (in %xmm0 actually per System V for float args)
    # Wait, System V: first 6 integer args in RDI, RSI, RDX, RCX, R8, R9
    # But alpha is double, so it's in XMM0.
    # A is in RCX (4th arg)
    # B is in R8 (5th arg)
    
    # Let's re-read the calling convention carefully.
    # void trmm(long m, long n, double alpha, const double *A, double *B)
    # 1st: m (long) -> RDI
    # 2nd: n (long) -> RSI
    # 3rd: alpha (double) -> XMM0
    # 4th: A (ptr) -> RDX
    # 5th: B (ptr) -> RCX

    pushq   %rbp
    movq    %rsp, %rbp
    subq    $16, %rsp    # Save space for local vars / alignment

    # Save callee-saved registers we will use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12        # m
    movq    %rsi, %r13        # n
    movq    %r15, %r15        # placeholder
    movq    %rdx, %r14        # A pointer
    movq    %rcx, %r15        # B pointer

    # alpha is in %xmm0, save it
    movsd   %xmm0, -8(%rsp)
    # We also need to save %xmm0? No, it's caller saved. But we'll use other XMMs.

    movq    $0, %rbx          # i = 0

.Li_loop:
    cmpq    %r12, %rbx
    jge     .Ldone

    movq    $0, %r10          # c = 0

.Lc_loop:
    cmpq    %r13, %r10
    jge     .Lc_done

    # Calculate index of B[i, c]
    # B is m x n, row-major. B[i][c] is at i*n + c
    leaq    (%rbx, %r13, 1), %rax   # i * n
    addq    %r10, %rax              # i * n + c
    addq    %r15, %rax              # &B[i][c]

    # Load B[i, c] into %xmm0
    vmovsd  (%rax), %xmm0

    # Inner loop over j from i+1 to m-1
    # A is unit lower triangular. We compute B_new = alpha * A^T * B
    # (A^T * B)[i, c] = sum_{j=0}^{i} A[i, j] * B[j, c]  (since A^T[j, i] = A[i, j])
    # Wait, let's look at the formula: B_new = alpha * A^T * B
    # Let C = A^T * B. C[i, c] = sum_{k=0}^{m-1} A^T[i, k] * B[k, c]
    # A^T is upper triangular with 1s on diagonal. A^T[i, k] = A[k, i]
    # So C[i, c] = sum_{k=0}^{m-1} A[k, i] * B[k, c]
    # Since A is unit lower triangular, A[k, i] is non-zero only if k >= i.
    # For k < i, A[k, i] = 0 (because A is lower triangular, so above diagonal is 0).
    # For k = i, A[i, i] = 1.
    # For k > i, A[k, i] is the stored value.
    
    # So C[i, c] = A[i, i] * B[i, c] + sum_{k=i+1}^{m-1} A[k, i] * B[k, c]
    #             = 1 * B[i, c] + sum_{k=i+1}^{m-1} A[k, i] * B[k, c]
    
    # My previous code was doing:
    # start with B[i, c]
    # then add A[j, i] * B[j, c] for j from i+1 to m-1
    # This matches the formula above. So the logic was correct.
    # Why did it fail?
    # Let's re-check the register assignments.
    # Previous code:
    # movq %rdi, %r12  (m)
    # movq %rsi, %r13  (n)
    # movq %rdx, %r14  (A) -> CORRECT
    # movq %rcx, %r15  (B) -> CORRECT
    
    # Ah, I see. In the previous code:
    # movq    %rdx, %r14        # A
    # movq    %rcx, %r15        # B
    # This is correct for System V.
    
    # Let's re-examine the inner loop logic in the previous code.
    # j = i+1
    # Load A[j, i]. A is m x m. A[j][i] is at j*m + i.
    # Load B[j, c]. B is m x n. B[j][c] is at j*n + c.
    # Multiply and add to accumulator.
    
    # Is there an issue with the order of operations or the indices?
    # C[i, c] = B[i, c] + sum_{j=i+1}^{m-1} A[j, i] * B[j, c]
    # Then multiply by alpha.
    
    # Let's test m=2, n=2.
    # A = [[1, 0], [a, 1]] (unit lower triangular)
    # A^T = [[1, a], [0, 1]]
    # B = [[b00, b01], [b10, b11]]
    # A^T * B = [[b00 + a*b10, b01 + a*b11], [b10, b11]]
    # B_new = alpha * (A^T * B)
    
    # For i=0:
    # C[0,0] = B[0,0] + sum_{j=1}^{1} A[j,0] * B[j,0] = b00 + a*b10. Correct.
    # C[0,1] = B[0,1] + sum_{j=1}^{1} A[j,0] * B[j,1] = b01 + a*b11. Correct.
    
    # For i=1:
    # C[1,0] = B[1,0] + sum_{j=2}^{1} ... = b10. Correct.
    # C[1,1] = B[1,1]. Correct.
    
    # So the algorithm is correct. Why did it produce huge errors?
    # "max abs err 4.39455e+212" suggests it's reading garbage memory or writing to wrong places.
    
    # Let's look at the previous code's address calculation again.
    # B index = i*n + c.
    # movq %r13, %rax       # n
    # imulq %rbx, %rax      # i * n
    # addq %r10, %rax       # + c
    # addq %r15, %rax       # + B
    # This looks correct.
    
    # A index = j*m + i.
    # movq %r12, %rax       # m
    # imulq %r8, %rax       # j * m
    # addq %rbx, %rax       # + i
    # addq %r14, %rax       # + A
    # This looks correct.
    
    # Wait! I used `vmovsd` in the previous code. `vmovsd` is 256-bit encoding but moves 64-bit?
    # No, `vmovsd` with 32-bit VEX prefix moves 64-bit double.
    # But `vmovsd` in AT&T syntax: `vmovsd src, dest`.
    # If I use `vmovsd (%rax), %xmm0`, it should work.
    
    # Is it possible that `alpha` wasn't loaded correctly?
    # `movsd %xmm0, -8(%rsp)` saves it.
    # `movsd -8(%rsp), %xmm1` loads it.
    # `vmulsd %xmm1, %xmm0, %xmm0` multiplies.
    # This seems fine.
    
    # Let's check the stack alignment.
    # push rbp (8)
    # sub 16 (16)
    # push rbx, r12, r13, r14, r15 (5*8=40)
    # Total offset from entry: 8 + 16 + 40 = 64.
    # 64 is divisible by 16. So stack is aligned.
    
    # Let's look at the error message again.
    # size 1x1: pass.
    # size 5x7: fail B: 35/35 wrong.
    # If i=0, j goes from 1 to 4.
    # If i=1, j goes from 2 to 4.
    
    # Could it be that A is not where I think it is?
    # System V:
    # RDI: 1st arg (m)
    # RSI: 2nd arg (n)
    # RDX: 3rd arg (alpha) -> WAIT.
    # For `double alpha`, it goes in XMM0.
    # But RDX is the 3rd *integer* register slot.
    # If the first two are integers (long m, long n), they are in RDI, RSI.
    # The third argument is a double. In System V, floating point arguments are passed in XMM0-7.
    # So alpha is in XMM0.
    # What about RDX? RDX is the 3rd *general purpose* argument register.
    # But if the 3rd argument is a float, does it also take a GP register? No.
    # So A is the 4th argument.
    # The 1st GP arg is m (RDI).
    # The 2nd GP arg is n (RSI).
    # The 3rd arg is alpha (XMM0). No GP register used?
    # Actually, the calling convention says:
    # "Integer and pointer arguments are passed in RDI, RSI, RDX, RCX, R8, R9 in that order."
    # "Floating point arguments are passed in XMM0, XMM1, ... in that order."
    # They are independent streams.
    # So:
    # Arg 1: m (int) -> RDI
    # Arg 2: n (int) -> RSI
    # Arg 3: alpha (float) -> XMM0
    # Arg 4: A (ptr) -> RDX
    # Arg 5: B (ptr) -> RCX
    
    # So RDX holds A, RCX holds B.
    # My previous code:
    # movq %rdx, %r14 # A
    # movq %rcx, %r15 # B
    # This is correct.
    
    # So why did it fail?
    # Let's look at the 1x1 case.
    # m=1, n=1.
    # i=0.
    # j loop: j starts at 1. j < m (1)? No. Loop doesn't run.
    # Result: B[0,0] = alpha * B[0,0].
    # This passed.
    
    # So the base case works. The inner loop is the problem.
    # Let's trace m=2, n=1.
    # A = [1, 0; a, 1]
    # B = [b0; b1]
    # Result should be [alpha*(b0 + a*b1); alpha*b1]
    
    # i=0:
    #   c=0:
    #     Load B[0,0] = b0.
    #     j=1:
    #       Load A[1,0]. A index = 1*2 + 0 = 2. A[2]. This is 'a'. Correct.
    #       Load B[1,0]. B index = 1*1 + 0 = 1. B[1]. This is 'b1'. Correct.
    #       Acc = b0 + a*b1.
    #     Store alpha * Acc to B[0,0].
    # i=1:
    #   c=0:
    #     Load B[1,0] = b1.
    #     j=2: j < 2? No.
    #     Store alpha * b1 to B[1,0].
    
    # This looks perfectly correct.
    
    # Is it possible that `vmulsd` or `vaddsd` is not working as expected?
    # `vmulsd %xmm1, %xmm2, %xmm2` -> xmm2 = xmm1 * xmm2.
    # `vaddsd %xmm2, %xmm0, %xmm0` -> xmm0 = xmm2 + xmm0.
    # Order: dest = src1 + src2.
    # vaddsd src1, src2, dest.
    # Intel manual: vaddsd xmm1/m64, xmm2, xmm1/m64
    # At&T: vaddsd src1, src2, dest
    # So `vaddsd %xmm2, %xmm0, %xmm0` means xmm0 = xmm2 + xmm0. Correct.
    
    # Wait, look at the previous code's `vmulsd`.
    # `vmulsd %xmm1, %xmm2, %xmm2` -> xmm2 = xmm1 * xmm2. Correct.
    
    # What if the problem is with `imulq`?
    # `imulq %rbx, %rax` -> rax = rax * rbx.
    # `movq %r13, %rax` -> rax = n.
    # `imulq %rbx, %rax` -> rax = n * i.
    # This is correct.
    
    # Let's look at the error magnitude: 4.39455e+212.
    # This is a double precision number, likely uninitialized memory or a pointer reinterpreted as a double.
    # If I read a pointer as a double, it will be huge.
    # Did I read from the wrong address?
    
    # Maybe A and B pointers are swapped?
    # If I thought A was in RCX and B was in RDX?
    # Then for m=2, n=1:
    # i=0, c=0.
    # Load B[0,0] from RDX (which is A). Address A + 0. Value A[0,0] = 1.
    # j=1.
    # Load A[1,0] from R14 (which is B). Address B + (1*2+0) = B+2. Out of bounds for B (size 1*2*8=16 bytes? No, B is 2x1, so 16 bytes. B[1,0] is at offset 8).
    # Wait, if R14 is B, and I index it as if it were A (m x m), I use index j*m+i.
    # If n != m, the index calculation is wrong.
    # In the previous code:
    # `movq %r12, %rax` (m)
    # `imulq %r8, %rax` (j*m)
    # `addq %rbx, %rax` (+i)
    # `addq %r14, %rax` (+ A)
    # If R14 is actually B, and n != m, then `j*m+i` is the wrong index for B.
    # But I established R14 = A (from RDX) and R15 = B (from RCX).
    
    # Let's double check the System V ABI.
    # Arguments: m, n, alpha, A, B.
    # RDI: m
    # RSI: n
    # RDX: A ??
    # RCX: B ??
    # XMM0: alpha
    
    # If alpha is in XMM0, does it consume a GP register?
    # No.
    # So A is the 3rd GP argument -> RDX.
    # B is the 4th GP argument -> RCX.
    
    # Okay, so RDX=A, RCX=B is correct.
    
    # Is it possible that the previous answer had a typo in the register assignments that I missed?
    # `movq %rdx, %r14`
    # `movq %rcx, %r15`
    # Looks correct.
    
    # Let's try to find a subtle bug.
    # `pushq %rbp`
    # `movq %rsp, %rbp`
    # `subq $16, %rsp`
    # `pushq %rbx` ...
    
    # Inside the loop:
    # `movsd -8(%rsp), %xmm1`
    # Since we pushed 5 registers after `subq $16`, the stack layout is:
    # [rbp]
    # [rbp-8]: ? (from subq 16, we have 16 bytes free. We use -8 for alpha.)
    # [rbp-16]: ?
    # Then we push 5 registers.
    # So `rsp` points to the last pushed register.
    # `-8(%rsp)` would be INSIDE the pushed registers?
    
    # Let's trace the stack.
    # Entry: RSP is 16-aligned.
    # `push rbp`: RSP -= 8. [RSP] = old RBP.
    # `mov rbp, rsp`: RBP = RSP.
    # `sub rsp, 16`: RSP -= 16. RBP points to original RBP slot.
    #   [RBP-8] is the first byte of the 16-byte area? No.
    #   [RBP] = old RBP.
    #   [RBP-8] is the 16-byte area.
    #   [RBP-16] is the end of the 16-byte area.
    #   Actually, RSP = RBP - 16.
    #   So [RSP] to [RSP+15] are the 16 bytes.
    #   [RSP] is [RBP-16].
    #   [RSP+8] is [RBP-8].
    #   So `-8(%rsp)` is [RSP-8] = [RBP-24]. This is ABOVE the allocated area?
    #   No, `subq $16, %rsp` makes RSP 16 bytes LOWER.
    #   So [RSP] is 16 bytes below RBP.
    #   `-8(%rsp)` is 8 bytes below RSP, so 24 bytes below RBP.
    #   This is OUTSIDE the allocated 16 bytes!
    #   We allocated 16 bytes: RSP to RSP+15.
    #   `-8(%rsp)` is at RSP-8.
    #   So we are writing to memory below the stack pointer. This is a buffer overflow (stack smash) or just undefined behavior.
    
    # That's the bug!
    # I allocated 16 bytes with `subq $16, %rsp`.
    # Then I did `movsd %xmm0, -8(%rsp)`.
    # `-8(%rsp)` is `rsp - 8`.
    # Since `rsp` was just decremented by 16, `rsp-8` is 8 bytes below the allocated region.
    # This corrupts whatever was on the stack before (likely the return address or something else), or just writes to unmapped/protected memory if unlucky, or overwrites the pushed registers?
    # Wait, the pushes happen AFTER the `subq`.
    # So the order is:
    # 1. Push RBP
    # 2. RBP = RSP
    # 3. RSP -= 16
    # 4. Store Alpha at RSP-8 (BELOW the allocated space!)
    # 5. Push RBX (RSP -= 8, stores RBX at new RSP)
    #    The new RSP is 8 bytes below the old RSP.
    #    The old RSP was at RBP-16.
    #    So Push RBX writes to RBP-24.
    #    My Alpha store was at RBP-24.
    #    So I stored Alpha, then pushed RBX over it?
    #    Yes! `pushq %rbx` overwrites the location where I saved alpha.
    #    Then later I load `movsd -8(%rsp), %xmm1`.
    #    At this point, RSP points to the top of the pushed registers.
    #    The pushed registers are at [RSP] to [RSP+39].
    #    `-8(%rsp)` is below the pushed registers.
    #    So I am reading garbage.
    
    # Fix:
    # 1. Allocate enough space.
    # 2. Use `%rbp` relative addressing for locals, or ensure offsets are positive and within bounds.
    # 3. Better: Use `subq $32, %rsp` and store alpha at `(%rsp)` or similar.
    # 4. Or use `%rbp` relative: `movsd %xmm0, -8(%rbp)`.
    
    # Let's rewrite the prologue and epilogue carefully.
    
    # Also, I should double check the `vmovsd` usage.
    # `vmovsd (%rax), %xmm0` is valid.
    
    # Let's refine the code.

    .text
    .globl trmm
    .type trmm, @function
trmm:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $32, %rsp       # Allocate 32 bytes for locals/alignment

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save alpha
    movsd   %xmm0, -8(%rbp)  # Use RBP relative to avoid stack pointer confusion

    movq    %rdi, %r12        # m
    movq    %rsi, %r13        # n
    movq    %rdx, %r14        # A
    movq    %rcx, %r15        # B

    movq    $0, %rbx          # i = 0

.Li_loop:
    cmpq    %r12, %rbx
    jge     .Ldone

    movq    $0, %r10          # c = 0

.Lc_loop:
    cmpq    %r13, %r10
    jge     .Lc_done

    # Index B[i, c]
    # i*n + c
    leaq    (%rbx, %r13, 1), %rax
    addq    %r10, %rax
    addq    %r15, %rax
    vmovsd  (%rax), %xmm0

    # j loop: j from i+1 to m-1
    leaq    1(%rbx), %r8

.Lj_loop:
    cmpq    %r12, %r8
    jge     .Lj_done

    # Index A[j, i]
    # j*m + i
    leaq    (%r8, %r12, 1), %rax
    addq    %rbx, %rax
    addq    %r14, %rax
    vmovsd  (%rax), %xmm1

    # Index B[j, c]
    # j*n + c
    leaq    (%r8, %r13, 1), %rax
    addq    %r10, %rax
    addq    %r15, %rax
    vmovsd  (%rax), %xmm2

    # Accumulate: xmm0 += A[j,i] * B[j,c]
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    incq    %r8
    jmp     .Lj_loop

.Lj_done:
    # Multiply by alpha
    movsd   -8(%rbp), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0

    # Store to B[i, c]
    leaq    (%rbx, %r13, 1), %rax
    addq    %r10, %rax
    addq    %r15, %rax
    vmovsd  %xmm0, (%rax)

    incq    %r10
    jmp     .Lc_loop

.Lc_done:
    incq    %rbx
    jmp     .Li_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    leaveq
    ret
    .size trmm, .-trmm
