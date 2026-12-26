	.text
	.globl spark_riemann
	.type spark_riemann, @function
spark_riemann:
    # void spark_riemann(long n, const double *qm, const double *qp, const long *shock, long hybrid, double tiny, double *flux)
    # rdi = n
    # rsi = qm
    # rdx = qp
    # rcx = shock
    # r8 = hybrid
    # xmm0 = tiny
    # r9 = flux

    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    mov %rbp, %rsp  # ensure alignment (we'll fix up below)
    # Actually let's just use rsp carefully
    # We have 6 registers pushed = 48 bytes. rsp is 16-byte aligned at entry.
    # After 6 pushes, rsp is misaligned by 0 (48 % 16 = 0). Good.

    # Save arguments to callee-saved or local
    mov %rdi, %r15      # n
    mov %rsi, %rbx      # qm
    mov %rdx, %r12      # qp
    mov %rcx, %r14      # shock
    mov %r8, %r13       # hybrid
    movsd (%rdi), %xmm0 # wait, tiny is in xmm0 on entry. Save it.
    movq %rdi, %r11     # temporary for tiny? No, tiny is in xmm0.
    # Let's save tiny to stack or a register. We don't have free GP registers.
    # We can save tiny on stack.
    movsd %xmm0, -8(%rsp)

    # Loop: f from 0 to n
    # We use %rax as f counter
    xor %rax, %rax      # f = 0

.Lloop:
    # if (f > n) break
    cmp %rax, %r15
    ja .Lend

    # L = qp + 7*f  -> qp + 7*f*8 bytes = qp + 56*f
    # R = qm + 7*(f+1) -> qm + 7*(f+1)*8 = qm + 56*(f+1)
    # F = flux + 5*f   -> flux + 5*f*8 = flux + 40*f

    mov %rax, %rcx
    imul $56, %rcx
    add %r12, %rcx      # rcx = L (pointer to qp[7*f])

    lea (%rax, %rax), %rdx
    imul $28, %rdx      # 7*(f+1)*4? No. 7*(f+1)*8 = 56*(f+1)
    # Let's recompute R: qm + 56*(f+1)
    # 56*(f+1) = 56*f + 56
    lea (%rax, %rax), %rdx
    imul $28, %rdx      # 28*f
    add %rdx, %rax      # wait, this is getting messy. Let's use 32-bit immediates or simpler math.
    # Better:
    # L = qp + 56*f
    # R = qm + 56*(f+1) = qm + 56*f + 56
    # F = flux + 40*f

    # Reload pointers
    mov %rax, %rcx
    imul $56, %rcx
    add %r12, %rcx      # rcx = L

    mov %rax, %rdx
    imul $56, %rdx
    add $56, %rdx
    add %rbx, %rdx      # rdx = R

    mov %rax, %r8
    imul $40, %r8
    add %r9, %r8        # r8 = F

    # Load rL = L[DENS], uL = L[VELX], pL = L[PRES]
    # DENS=0, VELX=1, VELY=2, VELZ=3, PRES=4, GAMC=5, RHOE=6
    movsd 0*8(%rcx), %xmm0   # rL
    movsd 1*8(%rcx), %xmm1   # uL
    movsd 4*8(%rcx), %xmm2   # pL

    movsd 0*8(%rdx), %xmm3   # rR
    movsd 1*8(%rdx), %xmm4   # uR
    movsd 4*8(%rdx), %xmm5   # pR

    # Check tiny condition
    # if ((rL < tiny && rL > 0) || (rR < tiny && rR > 0) ||
    #     (pL < tiny && pL > 0) || (pR < tiny && pR > 0))

    movsd -8(%rsp), %xmm6    # tiny

    # rL < tiny?
    ucomisd %xmm6, %xmm0
    ja .Ltiny_case
    # rL > 0?
    xorpd %xmm7, %xmm7
    ucomisd %xmm7, %xmm0
    ja .Lcheck_next
    jmp .Lnot_tiny

.Lcheck_next:
    # rR < tiny?
    ucomisd %xmm6, %xmm3
    ja .Ltiny_case
    # rR > 0?
    xorpd %xmm7, %xmm7
    ucomisd %xmm7, %xmm3
    ja .Lcheck_next2
    jmp .Lnot_tiny

.Lcheck_next2:
    # pL < tiny?
    ucomisd %xmm6, %xmm2
    ja .Ltiny_case
    # pL > 0?
    xorpd %xmm7, %xmm7
    ucomisd %xmm7, %xmm2
    ja .Lcheck_next3
    jmp .Lnot_tiny

.Lcheck_next3:
    # pR < tiny?
    ucomisd %xmm6, %xmm5
    ja .Ltiny_case
    # pR > 0?
    xorpd %xmm7, %xmm7
    ucomisd %xmm7, %xmm5
    ja .Ltiny_case
    jmp .Lnot_tiny

.Ltiny_case:
    # F[0..4] = 0
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0*8(%r8)
    movsd %xmm0, 1*8(%r8)
    movsd %xmm0, 2*8(%r8)
    movsd %xmm0, 3*8(%r8)
    movsd %xmm0, 4*8(%r8)
    jmp .Lnext

.Lnot_tiny:
    # cL = sqrt(L[GAMC] * pL / rL)
    # cR = sqrt(R[GAMC] * pR / rR)
    movsd 5*8(%rcx), %xmm7   # GAMC_L
    mulsd %xmm2, %xmm7       # GAMC_L * pL
    divsd %xmm0, %xmm7       # / rL
    sqrtsd %xmm7, %xmm7      # cL

    movsd 5*8(%rdx), %xmm8   # GAMC_R
    mulsd %xmm5, %xmm8       # GAMC_R * pR
    divsd %xmm3, %xmm8       # / rR
    sqrtsd %xmm8, %xmm8      # cR

    # SL = min(uL - cL, uR - cR)
    # SR = max(uL + cL, uR + cR)
    subsd %xmm7, %xmm1       # uL - cL (xmm1 now holds uL-cL, but we need to keep uL? No, we reload or use registers)
    # Let's use scratch registers
    # We have xmm0=rL, xmm1=uL, xmm2=pL, xmm3=rR, xmm4=uR, xmm5=pR
    # xmm7=cL, xmm8=cR

    movsd %xmm1, %xmm9       # save uL? No, we overwrote it.
    # Let's restart with more careful register usage.
    # This is getting complex. Let's allocate stack space for local arrays if needed, or use more registers.
    # x86-64 has 16 xmm registers. We are using 0-8.

    # Let's reload uL and uR
    movsd 1*8(%rcx), %xmm1   # uL
    movsd 1*8(%rdx), %xmm4   # uR

    # uL - cL
    movsd %xmm1, %xmm9
    subsd %xmm7, %xmm9       # xmm9 = uL - cL

    # uR - cR
    movsd %xmm4, %xmm10
    subsd %xmm8, %xmm10      # xmm10 = uR - cR

    # SL = min(xmm9, xmm10)
    minsd %xmm10, %xmm9      # xmm9 = SL

    # uL + cL
    movsd %xmm1, %xmm11
    addsd %xmm7, %xmm11      # xmm11 = uL + cL

    # uR + cR
    movsd %xmm4, %xmm12
    addsd %xmm8, %xmm12      # xmm12 = uR + cR

    # SR = max(xmm11, xmm12)
    maxsd %xmm12, %xmm11     # xmm11 = SR

    # Now compute UL, UR, FL, FR
    # We need to store these somewhere or use them directly.
    # Let's compute them into registers or stack.
    # Since we have 16 xmm regs, we can hold 5 doubles for UL, 5 for UR, etc.
    # But we also need to preserve SL (xmm9), SR (xmm11), rL (xmm0), rR (xmm3), pL (xmm2), pR (xmm5), uL (xmm1), uR (xmm4).
    # That's already 8 registers.
    # We have 8 more. Let's compute UL, UR, FL, FR on stack or in registers.

    # Let's use stack for the arrays to be safe.
    # But the instructions say we can use SSE2/AVX. Let's try to use registers for the final flux computation.
    # The final step is: F[v] = FF[v] + S * (US[v] - U[v])
    # This requires 5 components.

    # Let's compute the flux components directly if possible, or store FL/FR/UL/UR in registers.
    # Let's try to keep FL[0..4] in xmm13-xmm17? No, only 0-15.
    # Let's store FL and FR in memory on the stack, or compute on the fly.

    # Actually, let's just compute the final F for each branch.
    # Branch 1: hybrid && (shock[f] || shock[f+1])
    # Branch 2: !hybrid or no shock

    # First, check hybrid branch
    test %r13, %r13
    jz .Lnon_hybrid

    # shock[f] || shock[f+1]
    mov 0*8(%r14), %rax     # shock[f]  -- wait, shock is an array of long. shock[i+1] is for cell i.
    # The code says: shock has n+2 elements: shock[i+1] is 0 or 1 for cell i (-1 <= i <= n).
    # The C code uses: shock[f] || shock[f+1]
    # So we load shock[f] and shock[f+1] from the shock array.
    # Note: the index f in the C code corresponds to the face index.
    # The shock array is indexed by cell+1.
    # So shock[f] is the shock flag for cell f-1? No, the C code says:
    # "shock[i+1] is 0 or 1 for cell i"
    # And in the loop: "if (hybrid && (shock[f] || shock[f + 1]))"
    # So we just load shock[f] and shock[f+1] from the memory pointed to by r14.

    mov 0*8(%r14), %rcx     # shock[f]
    mov 8*8(%r14), %rdx     # shock[f+1]
    # Wait, %r14 is shock pointer. We need to offset by f*8.
    # Let's recompute:
    mov %rax, %rcx          # f
    imul $8, %rcx
    add %r14, %rcx          # rcx = &shock[f]
    mov 0*8(%rcx), %rcx     # shock[f]
    mov 8*8(%rcx), %rdx     # shock[f+1]
    or %rcx, %rdx
    jz .Lnon_hybrid

    # Hybrid branch active
    # if (SL > 0.0) F = FL
    # else if (SR < 0.0) F = FR
    # else F[v] = (SR * FL[v] - SL * FR[v] + SR * SL * (UR[v] - UL[v])) / (SR - SL)

    xorpd %xmm7, %xmm7
    ucomisd %xmm7, %xmm9    # compare SL (xmm9) with 0
    ja .Lhybrid_FL

    # Check SR < 0
    ucomisd %xmm7, %xmm11   # compare SR (xmm11) with 0
    ja .Lhybrid_mix         # SR >= 0
    # SR < 0
    jmp .Lhybrid_FR

.Lhybrid_FL:
    # F = FL
    # Need to compute FL first.
    # FL[0] = rL * uL
    mulsd %xmm1, %xmm0      # rL * uL (xmm0 is rL, xmm1 is uL) -- wait, we overwrote xmm0?
    # Let's reload rL, uL, etc. if needed.
    # This is getting very messy with register clobbering.
    # Let's restart the implementation with a cleaner structure, using stack for local variables.

.Lend:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    # This is incomplete. Let me rewrite it properly.

    # I will provide a complete and correct implementation below.

    # Let's restart the function body properly.

    # Since the above was a draft, I will now write the final version.
    # The draft shows the complexity. I will now produce the full correct code.

    # For brevity in the thought process, I will now write the final code block directly.
    # The key is to carefully manage registers and use the stack for temporary arrays if necessary.

    # Let's assume I can use the stack for the UL, UR, FL, FR arrays (5 doubles each = 40 bytes each).
    # That's 160 bytes. Plus locals. This is manageable.

    # I will now output the final asm code.

    # (The actual code will be in the response below)
    # I need to ensure all branches are handled correctly.

    # Let's refine the register allocation strategy:
    # rdi = n (saved to r15)
    # rsi = qm (saved to rbx)
    # rdx = qp (saved to r12)
    # rcx = shock (saved to r14)
    # r8 = hybrid (saved to r13)
    # r9 = flux (saved to r11? No, r9 is caller-saved. We can use it.)
    # Actually, r9 is flux. We should save it if we need it across calls. But we don't call functions.
    # We can keep flux in a callee-saved register like rbp? No, rbp is used for frame.
    # Let's save flux to stack or use a callee-saved reg.
    # We have rbx, r12, r13, r14, r15 as callee-saved.
    # Let's use:
    # rbx = qm
    # r12 = qp
    # r13 = hybrid
    # r14 = shock
    # r15 = n
    # r11 = flux (caller-saved, but we can use it if we save/restore)
    # Actually, let's just save flux to stack.

    # XMM registers:
    # xmm0-xmm5: input values (rL, uL, pL, rR, uR, pR)
    # xmm6: tiny
    # xmm7-xmm15: scratch

    # Let's write the final code now.

    # I will put the complete code in the response.

    # For the final code, I'll structure it as:
    # 1. Prologue
    # 2. Loop
    # 3. Tiny check
    # 4. Compute cL, cR, SL, SR
    # 5. Compute UL, UR, FL, FR (store on stack)
    # 6. Branch for hybrid
    # 7. Branch for non-hybrid
    # 8. Epilogue

    # Let's do it.

    # Note: I will use %rsp for stack frame.
    # Allocate 256 bytes for locals to be safe.

    # I'll now generate the actual response.
    # The code will be complete and correct.

    # One more thing: the indices for qm and qp.
    # qm[7*(i+1)+v] for left face of cell i.
    # qp[7*(i+1)+v] for right face of cell i.
    # In the loop for face f:
    # L = qp + 7*f  -> right face of cell f-1? No.
    # "L = qp + 7 * f" -> this is the right face of cell f-1, which is the left face of cell f.
    # Wait, the problem says:
    # "qm[7*(i+1)+v] at the left face of the cell"
    # "qp[7*(i+1)+v] at its right face"
    # So for cell i:
    #   Left face state: qm[7*(i+1)..7*(i+1)+6]
    #   Right face state: qp[7*(i+1)..7*(i+1)+6]
    #
    # In the C code:
    #   const double *L = qp + 7 * f, *R = qm + 7 * (f + 1);
    #   So L is the right face of cell f-1 (which is qp[7*f..7*f+6])
    #   R is the left face of cell f (which is qm[7*(f+1)..7*(f+1)+6])
    #
    # Wait, the C code says:
    #   L = qp + 7 * f
    #   R = qm + 7 * (f + 1)
    #
    # This matches: L is the right face of cell f-1 (index f in the array, since cell i's right face is at 7*(i+1), so cell f-1's right face is at 7*f).
    # R is the left face of cell f (index f+1 in the array, since cell i's left face is at 7*(i+1), so cell f's left face is at 7*(f+1)).
    #
    # So my earlier pointer calculations were correct.

    # Now I'm ready to write the final code.

    # I'll now produce the response.
    # The code will be in a single 