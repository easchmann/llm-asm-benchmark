.section .text
.globl syrk
.type syrk, @function
syrk:
    # ------------------------------------------------------------
    # Prologue: save callee-saved registers (5 pushes = 40 bytes,
    # entry RSP ≡ 8 (mod 16) → aligned after pushes)
    # ------------------------------------------------------------
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # ------------------------------------------------------------
    # Argument copy to callee-saved registers
    #   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta,
    #   rdx = C, rcx = A
    # ------------------------------------------------------------
    movq    %rdi, %r12          # r12 = n
    movq    %rsi, %r13          # r13 = m
    movq    %rdx, %r14          # r14 = C
    movq    %rcx, %r15          # r15 = A

    # ------------------------------------------------------------
    # Pre-compute strides (bytes)
    #   rdi = n8 = n*8, rsi = m8 = m*8
    # ------------------------------------------------------------
    leaq    (%r12,%r12,4), %rdi     # n*8  (n*4*2? no, n*8 = n<<3. lea (r12,r12,4)=5*n. Wrong.)
    # Correct: n*8 = n<<3. Use sal or lea (r12, r12, 7) or shift.
    # leaq (%r12, %r12, 4) -> 5*n. leaq (%r12, %r12, 7) -> 8*n.
    leaq    (%r12,%r12,7), %rdi     # rdi = n8 = n * 8
    leaq    (%r13,%r13,7), %rsi     # rsi = m8 = m * 8

    # ------------------------------------------------------------
    # m_vec = largest multiple of 4 ≤ m
    # ------------------------------------------------------------
    movq    %r13, %rbx
    andq    $-4, %rbx               # rbx = m_vec

    # ------------------------------------------------------------
    # Outer loop: for (i = 0; i < n; ++i)
    # ------------------------------------------------------------
    xorq    %r8, %r8                # r8 = i = 0

.outer_loop:
    # base_i = A + i * m8
    leaq    (%r15,%r8,8), %rcx      # rcx = A + i*m8  (since m8 in rsi? Wait. rsi = m8. Address = r15 + r8 * m8. Scale 8? No, m8 is bytes. Index r8, scale 1? No.)
    # A is double*. Row i starts at A + i * m. m is elements. m8 = m*8 bytes.
    # Address = r15 + r8 * m8. r8 is index. Scale 1. Base r15. Index r8, Scale m8? No scaled index addressing: base + index*scale. Scale can be 1,2,4,8.
    # m8 is in rsi. Cannot use variable scale. Must compute offset: r8 * m8.
    # leaq (%r15, %r8, 8) multiplies r8 by 8. But we need r8 * m8.
    # Since m8 = m*8. If we use leaq (%r15, %r8, 8) we get A + i*8. Wrong.
    # Need multiplication. imul or lea with fixed scale if m known? No, m runtime.
    # Standard sequence: mov r10, r8; imul r10, rsi; lea rcx, [r15 + r10].
    # Or keep m in r13, m8 in rsi. Use imul.
    # Let's use a temp register for offset. r10 is free (used for k later, but not here).
    # Actually, plan says: lea rcx, [r15 + r8*rsi]. AT&T: leaq (%r15,%r8,8), %rcx uses scale 8.
    # But rsi holds m8. We cannot use rsi as scale.
    # Correction: The plan pseudo-code "lea rcx, [r15 + r8*rsi]" implies scaled index with register scale, which x86 doesn't support.
    # Must compute offset = i * m8.
    # Since we are in loop, we can maintain base_i incrementally? base_i += m8 each iteration.
    # Let's do incremental update for base_i and base_C_i.
    # Initialize before loop: base_i = A, base_C_i = C.
    # In loop: use base_i, base_C_i. Then add m8, n8 at end.

    # Re-evaluating register allocation for incremental pointers.
    # Let's stick to plan but fix addressing.
    # Use imul for offset calculation inside loop? Costly.
    # Better: Keep current row pointers in registers.
    # r10 = base_i (current row of A)
    # r11 = base_C_i (current row of C)
    # Initialize to A, C before outer loop.
    # Update: add m8 (rsi) to r10, add n8 (rdi) to r11.

    # Let's restart register assignment for clarity in code.
    # r12=n, r13=m, r14=C, r15=A, rbx=m_vec, rdi=n8, rsi=m8.
    # r8=i (counter)
    # r9=j (counter)
    # r10=base_i
    # r11=base_C_i
    # rdx=base_j (inside middle loop)
    # rcx=k (inner loop counter) -> conflicts with plan (r10=k). Plan uses r10=k.
    # Let's use:
    # r10 = k (inner loop)
    # r11 = base_j
    # rcx = base_i (free in outer loop)
    # rdx = base_C_i (free in outer loop)
    # But rcx, rdx are args. We saved A to r15, C to r14.
    # So rcx, rdx free.

    # Revised Outer Loop Setup:
    # movq %r15, %rcx   # base_i = A
    # movq %r14, %rdx   # base_C_i = C
    # xorq %r8, %r8     # i=0
    # .outer_loop:
    #   ... use %rcx as base_i, %rdx as base_C_i ...
    #   addq %rsi, %rcx  # base_i += m8
    #   addq %rdi, %rdx  # base_C_i += n8
    #   incq %r8
    #   cmpq %r12, %r8
    #   jl .outer_loop

    # This is much better. I will implement this incremental pointer approach.

    # ------------------------------------------------------------
    # Implementation with incremental pointers
    # ------------------------------------------------------------
    movq    %r15, %rcx          # rcx = base_i = A
    movq    %r14, %rdx          # rdx = base_C_i = C
    xorq    %r8, %r8            # r8 = i = 0

.outer_loop:
    # Middle loop: for (j = 0; j <= i; ++j)
    xorq    %r9, %r9            # r9 = j = 0

.middle_loop:
    # base_j = A + j * m8. Compute incrementally?
    # Or compute: base_j = r15 + j * m8.
    # Since j increments by 1, we can keep base_j in a register and add m8 each iteration.
    # But middle loop is inside outer loop. base_j starts at A for j=0.
    # So before middle loop: movq %r15, %r11 (base_j = A)
    # Inside middle loop: use %r11. End: addq %rsi, %r11.

    # Wait, base_j depends only on j. So yes, incremental.
    # But we need base_j at start of middle loop.
    # Let's move base_j init to before middle_loop.

    # Actually, let's write the middle loop header properly.
    # We need base_j for current j.
    # At start of middle loop (j=0), base_j = A.
    # So:
    # movq %r15, %r11   # base_j = A
    # .middle_loop:
    #   ... use %r11 ...
    #   addq %rsi, %r11 # base_j += m8
    #   incq %r9
    #   cmpq %r8, %r9
    #   jle .middle_loop

    # This works. Let's assemble the code block.

    # ------------------------------------------------------------
    # Compute dot product of row i (base_i in rcx) and row j (base_j in r11)
    # ------------------------------------------------------------
    vxorpd  %ymm2, %ymm2, %ymm2     # ymm2 = 0 (vector accumulator)
    xorq    %r10, %r10              # r10 = k = 0

.vec_loop:
    cmpq    %rbx, %r10              # k vs m_vec
    jge     .vec_end

    vmovupd (%rcx,%r10,8), %ymm3    # load 4 doubles from row i
    vmovupd (%r11,%r10,8), %ymm4    # load 4 doubles from row j
    vmulpd  %ymm4, %ymm3, %ymm3     # ymm3 = ymm3 * ymm4
    vaddpd  %ymm3, %ymm2, %ymm2     # ymm2 += ymm3
    addq    $4, %r10                # k += 4
    jmp     .vec_loop

.vec_end:
    # Horizontal reduction of ymm2 -> xmm2 (scalar sum in low 64 bits)
    vextractf128 $1, %ymm2, %xmm3   # xmm3 = high 128 bits of ymm2
    vaddpd  %xmm3, %xmm2, %xmm2     # xmm2 = low + high (2 partial sums)
    vhaddpd %xmm2, %xmm2, %xmm2     # xmm2[0] = sum of two partials

    # Remainder loop (k = m_vec .. m-1)
    vxorpd  %xmm5, %xmm5, %xmm5     # xmm5 = 0 (scalar remainder)

.rem_loop:
    cmpq    %r13, %r10              # k vs m
    jge     .rem_end

    vmovsd  (%rcx,%r10,8), %xmm6    # A[i][k]
    vmovsd  (%r11,%r10,8), %xmm7    # A[j][k]
    vmulsd  %xmm7, %xmm6, %xmm6     # xmm6 = product
    vaddsd  %xmm6, %xmm5, %xmm5     # xmm5 += product
    incq    %r10                    # k++
    jmp     .rem_loop

.rem_end:
    vaddsd  %xmm5, %xmm2, %xmm2     # xmm2 = total dot product (low 64 bits)

    # Update C[i][j] = beta * C[i][j] + alpha * dot
    # C[i][j] address = base_C_i (rdx) + j*8 = rdx + r9*8
    vmulsd  (%rdx,%r9,8), %xmm1, %xmm4   # xmm4 = beta * C[i][j]
    vmulsd  %xmm2, %xmm0, %xmm3          # xmm3 = alpha * dot (xmm0=alpha, xmm2=dot)
    vaddsd  %xmm3, %xmm4, %xmm4          # xmm4 = result
    vmovsd  %xmm4, (%rdx,%r9,8)          # store C[i][j]

    # Middle loop increment
    addq    %rsi, %r11            # base_j += m8
    incq    %r9                   # j++
    cmpq    %r8, %r9              # j vs i
    jle     .middle_loop

    # Outer loop increment
    addq    %rsi, %rcx            # base_i += m8
    addq    %rdi, %rdx            # base_C_i += n8
    incq    %r8                   # i++
    cmpq    %r12, %r8             # i vs n
    jl      .outer_loop

    # ------------------------------------------------------------
    # Epilogue
    # ------------------------------------------------------------
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size syrk, .-syrk
