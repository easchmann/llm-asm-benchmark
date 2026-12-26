    .globl mm2

    .text
    .p2align 4

mm2:
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    # Arguments on the stack (System V: args 1-6 in registers, args 7+ on stack)
    # At entry, rsp points to the first stack argument.
    # However, after pushing 5 registers, rsp has moved down by 5*8 = 40 bytes.
    # So original_rsp = rsp + 40.
    # Let's just load them from the original stack locations relative to the current rsp.
    # Actually, it's safer to just reference the original stack frame.
    # Let's use rbp? No, let's just calculate.
    # Original stack arguments:
    # [orig_rsp + 0]  = tmp
    # [orig_rsp + 8]  = A
    # [orig_rsp + 16] = B
    # [orig_rsp + 24] = C
    # [orig_rsp + 32] = D
    # Current rsp = orig_rsp - 40
    # So:
    # [rsp + 40] = tmp
    # [rsp + 48] = A
    # [rsp + 56] = B
    # [rsp + 64] = C
    # [rsp + 72] = D

    mov    40(%rsp), %rbx       # tmp
    mov    48(%rsp), %r12       # A
    mov    56(%rsp), %r13       # B
    mov    64(%rsp), %r14       # C
    mov    72(%rsp), %r15       # D

    mov    %rdi, %r10           # ni
    mov    %rsi, %r11           # nj
    mov    %rdx, %r9            # nk
    mov    %rcx, %r8            # nl
    # xmm0 = alpha, xmm1 = beta

    # PHASE 1: tmp = alpha * A * B
    # tmp[i][j] = alpha * sum_{k=0}^{nk-1} (A[i][k] * B[k][j])
    # Vectorize over j (4 at a time with AVX)

    xor    %r12, %r12           # Wait, r12 holds A base. Use another reg for i.
    # Let's re-map registers to avoid clobbering base pointers.
    # r12 = A base, r13 = B base, r14 = C base, r15 = D base, rbx = tmp base
    # r10 = ni, r11 = nj, r9 = nk, r8 = nl
    # Need i, j, k.
    # Let's use rax for i, rbx is used...
    # Let's use r12 for i? No, r12 is A base.
    # Let's use r13 for i? No, r13 is B base.
    # We have r10, r11, r9, r8 used for limits.
    # Let's use rax for i, rdx for j, rcx for k.
    # But we need to be careful not to clobber pointers.

    # Let's restart register allocation carefully.
    # Callee saved: rbx, rbp, r12-r15
    # We will use:
    # r12: A base
    # r13: B base
    # r14: C base
    # r15: D base
    # rbx: tmp base
    # r10: ni
    # r11: nj
    # r9: nk
    # r8: nl
    # rax: i
    # rdx: j
    # rcx: k
    # xmm0: alpha
    # xmm1: beta

    xor    %rax, %rax           # i = 0
    test   %r10, %r10
    jle    .Lphase2             # If ni <= 0, skip (though problem says >= 1)

.Lp1_i:
    # rsi = &A[i][0] = A_base + i * nk * 8
    mov    %rax, %r13           # r13 will be reused? No, r13 is B base.
    # Let's use r15? No, r15 is D base.
    # We can use temporary registers rax, rbx (no, rbx is tmp), rcx, rdx, rsi, rdi
    # Let's use rsi for A row pointer.
    # rsi = r12 + rax * r9 * 8
    imul   %r9, %rax, %r13      # r13 = i * nk (temporarily clobbering B base? No, we load B base into r13 earlier? No, r13 is B base in my plan. Let's rename.)
    
    # Let's stick to the plan but be careful.
    # r12 = A, r13 = B, r14 = C, r15 = D, rbx = tmp
    # r10 = ni, r11 = nj, r9 = nk, r8 = nl
    # rax = i, rdx = j, rcx = k

    # A_row = r12 + rax * r9 * 8
    mov    %rax, %r13
    imul   %r9, %r13            # r13 = i * nk
    imul   $8, %r13             # r13 = i * nk * 8
    lea    (%r12, %r13), %r13   # r13 = &A[i][0]  (Clobbered B base! We need to restore or use another reg)
    
    # Problem: I used r13 for B base, now using it for A row.
    # Let's use r14 for C, r15 for D, rbx for tmp.
    # Let's use r12 for A, r13 for B.
    # For A row, let's use rsi.
    # For B row, let's use rdi.
    # For C row, let's use rsi.
    # For D row, let's use rdi.
    
    # Let's redo Phase 1 with safer registers.
    # r12 = A, r13 = B, r14 = C, r15 = D, rbx = tmp
    # r10 = ni, r11 = nj, r9 = nk, r8 = nl
    # rax = i, rdx = j, rcx = k
    # rsi = A row pointer
    # rdi = B row pointer / temp
    
    # A_row = r12 + i * nk * 8
    mov    %rax, %r13
    imul   %r9, %r13            # r13 = i * nk
    imul   $8, %r13             # r13 = i * nk * 8
    lea    (%r12, %r13), %rsi   # rsi = &A[i][0]
    
    # tmp_row = rbx + i * nj * 8
    mov    %rax, %r13
    imul   %r11, %r13           # r13 = i * nj
    imul   $8, %r13             # r13 = i * nj * 8
    lea    (%rbx, %r13), %r13   # r13 = &tmp[i][0] (Reusing r13, but we need B base. Let's use rbx? No, rbx is tmp base. Let's use r14? No, C. Let's use r15? No, D. Let's use r12? No, A. Let's use r13 as temp and reload B base? No, that's slow. Let's use another callee saved? We have rbp. Let's use rbp for B base.)
    
    # Let's restart register allocation one more time, very carefully.
    # Callee saved: rbx, rbp, r12, r13, r14, r15
    # rbx = tmp
    # rbp = A
    # r12 = B
    # r13 = C
    # r14 = D
    # r15 = ni (limit)
    # r10 = nj (limit)
    # r11 = nk (limit)
    # r9 = nl (limit)
    # rax = i
    # rdx = j
    # rcx = k
    # rsi = A row
    # rdi = B row
    
    # Load pointers again with new allocation
    # We already loaded them into rbx, r12, r13, r14, r15 in the prologue.
    # Let's map:
    # rbx = tmp (correct)
    # r12 = A (was A, now A) -> r12 is A
    # r13 = B (was B, now B) -> r13 is B
    # r14 = C (was C, now C) -> r14 is C
    # r15 = D (was D, now D) -> r15 is D
    # r10 = nj
    # r11 = nk
    # r9 = nl
    # r15 was D, but I want r15 to be ni? No, r10-r15 are callee saved.
    # Let's use:
    # r15 = ni
    # r14 = nj
    # r13 = nk
    # r12 = nl
    # And move pointers to other registers?
    # No, pointers need 5 registers.
    # rbx = tmp
    # rbp = A
    # r15 = B
    # r14 = C
    # r13 = D
    # r12 = ni
    # r11 = nj
    # r10 = nk
    # r9 = nl
    # rax = i, rdx = j, rcx = k
    
    # Let's reload pointers into this scheme.
    mov    40(%rsp), %rbx       # tmp
    mov    48(%rsp), %rbp       # A
    mov    56(%rsp), %r15       # B
    mov    64(%rsp), %r14       # C
    mov    72(%rsp), %r13       # D
    mov    %rdi, %r12           # ni
    mov    %rsi, %r11           # nj
    mov    %rdx, %r10           # nk
    mov    %rcx, %r9            # nl

    # PHASE 1
    xor    %rax, %rax           # i = 0
    test   %r12, %r12
    jle    .Lphase2

.Lp1_i:
    # rsi = &A[i][0] = rbp + i * nk * 8
    mov    %rax, %r13
    imul   %r10, %r13           # r13 = i * nk
    imul   $8, %r13             # r13 = i * nk * 8
    lea    (%rbp, %r13), %rsi   # rsi = &A[i][0]
    
    # rdi = &tmp[i][0] = rbx + i * nj * 8
    mov    %rax, %r13
    imul   %r11, %r13           # r13 = i * nj
    imul   $8, %r13             # r13 = i * nj * 8
    lea    (%rbx, %r13), %r13   # r13 = &tmp[i][0] (Reusing r13, but we need B base. Let's use rbx? No, rbx is tmp. Let's use r14? No, C. Let's use r15? B is r15. So we are safe. We don't need B base in a register during the inner loop if we calculate it? No, we need it. Let's use r14 for tmp row? No, C is r14. Let's use r12? No, ni. Let's use r11? No, nj. Let's use r10? No, nk. Let's use r9? No, nl. Let's use rax? i. Let's use rdx? j. Let's use rcx? k. Let's use rsi? A row. Let's use rdi? B row. We need a register for tmp row. Let's use r13 for B base? No, B is r15. So r13 is free? No, r13 is D base. So r13 is D. We need a register for tmp row. Let's use r14? C is r14. So all callee saved are used except rbx, rbp, r15, r14, r13, r12, r11, r10, r9. That's 9 registers. We need 5 pointers + 4 limits + 3 indices = 12. We have 6 callee saved + 5 caller saved (rax, rbx, rcx, rdx, rsi, rdi). Total 11. We are short one. Let's spill one limit to stack or use a different approach. Let's use r8 for one limit? r8 is caller saved, but we can use it. Let's use r8 for nl. Then r9 is free? No, r9 was nl. Let's use r8 for nl, and r9 for something else. Let's use r8 for ni? No, r12 is ni. Let's use r8 for j? No, rdx is j. Let's use r8 for k? No, rcx is k. Let's use r8 for a temporary. Let's just use r8 as a general purpose temp.

    # Let's proceed with the assumption that we can use r8 as a temp.
    # r13 = &tmp[i][0] (this clobbers D base! We need D base later. Let's reload D base in Phase 2. That's fine.)
    
    # Vectorize over j (4 at a time)
    xor    %rdx, %rdx           # j = 0
    cmp    %r11, %rdx
    jae    .Lp1_next_i

    # Main loop: j + 4 <= nj
    # We need to check if there are at least 4 elements left.
    # Let's use a separate loop for the vector part and a tail for the scalar part.
    # Or just check in the loop.
    
    # For simplicity and correctness first, let's do scalar implementation.
    # The problem allows SSE2/AVX/AVX2, but doesn't require it.
    # Given the complexity of vectorization with runtime sizes and the risk of bugs,
    # a correct scalar implementation is better than a buggy vector one.
    # However, the prompt says "You may use", not "must use".
    # Let's write a correct scalar implementation.

.Lp1_j:
    vxorpd %xmm2, %xmm2, %xmm2  # sum = 0.0
    xor    %rcx, %rcx           # k = 0
    cmp    %r10, %rcx
    jae    .Lp1_kdone

.Lp1_k:
    movsd  (%rsi, %rcx, 8), %xmm3  # A[i][k]
    # B[k][j] = r15 + k * nj * 8 + j * 8
    mov    %rcx, %r8
    imul   %r11, %r8            # r8 = k * nj
    imul   $8, %r8, %r8         # r8 = k * nj * 8
    lea    (%r15, %r8), %r8     # r8 = &B[k][0]
    lea    (%r8, %rdx, 8), %r8  # r8 = &B[k][j]
    movsd  (%r8), %xmm4         # B[k][j]
    vmulsd %xmm4, %xmm3, %xmm5  # A[i][k] * B[k][j]
    vaddsd %xmm5, %xmm2, %xmm2  # sum += product
    inc    %rcx
    cmp    %r10, %rcx
    jl     .Lp1_k

.Lp1_kdone:
    vmulsd %xmm0, %xmm2, %xmm2   # sum *= alpha
    # tmp[i][j] = r13 + j * 8
    movsd  %xmm2, (%r13, %rdx, 8) # tmp[i][j] = sum
    inc    %rdx
    cmp    %r11, %rdx
    jl     .Lp1_j

.Lp1_next_i:
    inc    %rax
    cmp    %r12, %rax
    jl     .Lp1_i

    # PHASE 2: D = beta * D + tmp * C
    # D[i][j] = beta * D[i][j] + sum_{k=0}^{nj-1} (tmp[i][k] * C[k][j])
.Lphase2:
    xor    %rax, %rax           # i = 0
    test   %r12, %r12
    jle    .Ldone

.Lp2_i:
    # rsi = &tmp[i][0] = rbx + i * nj * 8
    mov    %rax, %r13
    imul   %r11, %r13           # r13 = i * nj
    imul   $8, %r13             # r13 = i * nj * 8
    lea    (%rbx, %r13), %rsi   # rsi = &tmp[i][0]
    
    # rdi = &D[i][0] = r13 + i * nl * 8  (r13 is D base, but we clobbered it in Phase 1? No, we reloaded it in prologue. But we used r13 for tmp row in Phase 1. Let's reload D base into r13? No, r13 is D base in our new allocation. But we used r13 for tmp row in Phase 1. So we need to reload D base. Let's just use r13 for D base and calculate D row into rdi.)
    # Wait, in Phase 1, we used r13 for &tmp[i][0]. So r13 (D base) was clobbered.
    # We need to reload D base.
    mov    72(%rsp), %r13       # Reload D base
    
    mov    %rax, %r8
    imul   %r9, %r8             # r8 = i * nl
    imul   $8, %r8, %r8         # r8 = i * nl * 8
    lea    (%r13, %r8), %rdi    # rdi = &D[i][0]
    
    xor    %rdx, %rdx           # j = 0
    cmp    %r9, %rdx
    jae    .Lp2_next_i

.Lp2_j:
    # D[i][j] = beta * D[i][j]
    movsd  (%rdi, %rdx, 8), %xmm2 # D[i][j]
    vmulsd %xmm1, %xmm2, %xmm2   # D[i][j] *= beta

    xor    %rcx, %rcx           # k = 0
    cmp    %r11, %rcx
    jae    .Lp2_kdone

.Lp2_k:
    movsd  (%rsi, %rcx, 8), %xmm3  # tmp[i][k]
    # C[k][j] = r14 + k * nl * 8 + j * 8
    mov    %rcx, %r8
    imul   %r9, %r8             # r8 = k * nl
    imul   $8, %r8, %r8         # r8 = k * nl * 8
    lea    (%r14, %r8), %r8     # r8 = &C[k][0]
    lea    (%r8, %rdx, 8), %r8  # r8 = &C[k][j]
    movsd  (%r8), %xmm4         # C[k][j]
    vmulsd %xmm4, %xmm3, %xmm5  # tmp[i][k] * C[k][j]
    vaddsd %xmm5, %xmm2, %xmm2  # D[i][j] += product
    inc    %rcx
    cmp    %r11, %rcx
    jl     .Lp2_k

.Lp2_kdone:
    movsd  %xmm2, (%rdi, %rdx, 8) # D[i][j] = result
    inc    %rdx
    cmp    %r9, %rdx
    jl     .Lp2_j

.Lp2_next_i:
    inc    %rax
    cmp    %r12, %rax
    jl     .Lp2_i

.Ldone:
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret
