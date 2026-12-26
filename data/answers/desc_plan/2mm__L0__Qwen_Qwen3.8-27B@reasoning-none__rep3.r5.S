.text
.globl mm2
.type mm2, @function

mm2:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # At entry (after pushing 5 registers = 40 bytes):
    # rsp+0  : saved rbx
    # rsp+8  : saved r12
    # rsp+16 : saved r13
    # rsp+24 : saved r14
    # rsp+32 : saved r15
    # rsp+40 : return address (pushed by caller? No, return addr is at rsp before push rbp)
    # Actually, let's trace the stack at function entry:
    #   [rsp]     = return address
    #   [rsp+8]   = arg tmp (6th arg, stack[0])
    #   [rsp+16]  = arg A   (7th arg, stack[1])
    #   [rsp+24]  = arg B   (8th arg, stack[2])
    #   [rsp+32]  = arg C   (9th arg, stack[3])
    #   [rsp+40]  = arg D   (10th arg, stack[4])
    # After 5 pushes (40 bytes), rsp has moved down by 40.
    # So old [rsp] is now at [rsp+40].
    # Old [rsp+8] is now at [rsp+48].
    # Old [rsp+16] is now at [rsp+56].
    # Old [rsp+24] is now at [rsp+64].
    # Old [rsp+40] is now at [rsp+80].

    # Wait, let's re-verify the stack layout.
    # The System V ABI says the 6th argument is at [rsp+0] upon entry (excluding return addr? No, [rsp] is return addr).
    # Correction: The arguments are pushed by the caller.
    # At function entry:
    #   %rsp -> return address
    #   %rsp+8 -> 6th arg (tmp)
    #   %rsp+16 -> 7th arg (A)
    #   %rsp+24 -> 8th arg (B)
    #   %rsp+32 -> 9th arg (C)
    #   %rsp+40 -> 10th arg (D)
    #
    # We pushed: rbx, r12, r13, r14, r15. That's 5 registers.
    # New %rsp = Old %rsp - 40.
    # So:
    #   Old %rsp+0 (ret) is at New %rsp+40
    #   Old %rsp+8 (tmp) is at New %rsp+48
    #   Old %rsp+16 (A)  is at New %rsp+56
    #   Old %rsp+24 (B)  is at New %rsp+64
    #   Old %rsp+32 (C)  is at New %rsp+72
    #   Old %rsp+40 (D)  is at New %rsp+80

    movq    48(%rsp), %rbx       # tmp
    movq    56(%rsp), %r12       # A
    movq    64(%rsp), %r13       # B
    movq    72(%rsp), %r14       # C
    movq    80(%rsp), %r15       # D

    # alpha is in xmm0, beta is in xmm1
    # Move to callee-saved xmm registers to preserve? 
    # xmm0-7 are caller-saved. We are using them for computation.
    # Since we are not calling any other functions, we don't strictly need to preserve them for the duration, 
    # but we must be careful not to clobber them if we need the arguments later.
    # However, alpha and beta are used in both phases. 
    # Let's move them to xmm6 and xmm7 which we won't use for other critical data in a way that conflicts, 
    # or just keep them in xmm0/xmm1 and be careful.
    # Actually, it's safer to move them to registers we don't overwrite easily or just use them directly.
    # Let's use xmm6 for alpha and xmm7 for beta to free up xmm0/xmm1 for general purpose.
    movsd   %xmm0, %xmm6         # alpha
    movsd   %xmm1, %xmm7         # beta

    # ------------------------------------------------------------------
    # Phase 1: tmp = alpha * (A * B)
    # ------------------------------------------------------------------
    # Registers:
    # %rdi = ni
    # %rsi = nj
    # %rdx = nk
    # %rcx = nl (not used in phase 1)
    # %rbx = tmp
    # %r12 = A
    # %r13 = B
    # %r14 = C
    # %r15 = D
    # %xmm6 = alpha

    xorq    %rax, %rax           # i = 0
.Lp1_i:
    cmpq    %rdi, %rax
    jge     .Lp1_done

    # Calculate base pointers for this row
    # A_row = A + i * nk * 8
    # tmp_row = tmp + i * nj * 8
    
    movq    %rax, %r8
    imulq   %rdx, %r8            # r8 = i * nk
    shlq    $3, %r8              # r8 = i * nk * 8
    leaq    (%r12, %r8), %r8     # r8 = &A[i*nk]

    movq    %rax, %r9
    imulq   %rsi, %r9            # r9 = i * nj
    shlq    $3, %r9              # r9 = i * nj * 8
    leaq    (%rbx, %r9), %r9     # r9 = &tmp[i*nj]

    xorq    %r10, %r10           # j = 0
.Lp1_j:
    cmpq    %rsi, %r10
    jge     .Lp1_next_i

    # For current j, compute dot product
    xorpd   %xmm0, %xmm0         # accumulator = 0.0
    
    # B_ptr = B + j
    # We need to iterate k from 0 to nk-1
    # A_ptr = A_row + k
    # B_val = B[k * nj + j]
    
    # Pre-compute B base offset for j
    # B[j] is at B + j * 8
    # But in the loop, we access B[k*nj + j].
    # Let's use a pointer for B that we increment by nj*8 each time.
    # B_start = B + j * 8
    movq    %r10, %r11
    shlq    $3, %r11             # r11 = j * 8
    leaq    (%r13, %r11), %r11   # r11 = &B[j]
    
    # A_ptr = r8 (current row start)
    # We need a counter for k.
    xorq    %rbp, %rbp           # k = 0
    
    # Optimization: Pre-calculate step for B: nj * 8
    # We can use a register to hold the stride.
    # Let's use %r12? No, r12 is A base. 
    # Let's use %r14? No, r14 is C base.
    # Let's use %r15? No, r15 is D base.
    # Let's use %r10? No, r10 is j.
    # Let's use %r9? No, r9 is tmp row.
    # Let's use %r8? No, r8 is A row.
    # We need a free register for the B stride.
    # Available: %r12 (A base - can't overwrite), %r13 (B base - can't overwrite).
    # Wait, %r11 is used for B_ptr.
    # We can compute the stride once: stride_b = nj * 8.
    # We can store it in a register. Let's use %r12? No.
    # Let's use %r14? No.
    # Let's just compute the address each time: B + (k*nj + j)*8.
    # This involves a multiply in the inner loop.
    # Alternatively, we can increment a pointer.
    # Let's use %r12 temporarily? No, we need A base later? No, A base is r12, but we are using r8 (A row) and r11 (B ptr).
    # We don't need r12 (A base) inside the k-loop.
    # We don't need r13 (B base) inside the k-loop if we use a pointer.
    # So we can borrow r12 or r13 for the stride.
    # Let's use r13 for the stride? No, r13 is B base, but we initialized r11 with B base.
    # Let's compute stride_b = nj * 8 and put it in a register.
    # Let's use %r12 for stride_b, restoring it after? No, we don't need to restore if we don't use it again in this scope.
    # But we need r12 for Phase 2.
    # Let's use a different register.
    # What if we use %r14 for stride? We don't need C in Phase 1.
    # Let's save C in r14. We can use r14 for stride in Phase 1.
    # Wait, r14 is C base. We can just overwrite it and reload from stack in Phase 2? 
    # That's inefficient.
    # Let's use %r10? No, j.
    # Let's use %rbp? No, k.
    # Let's use %rax? No, i.
    # Let's use %rdi? No, ni.
    # Let's use %rsi? No, nj.
    # Let's use %rdx? No, nk.
    # Let's use %rcx? No, nl.
    # 
    # Okay, the register pressure is high.
    # Let's re-evaluate.
    # We have:
    # rdi: ni
    # rsi: nj
    # rdx: nk
    # rcx: nl
    # rbx: tmp
    # r12: A
    # r13: B
    # r14: C
    # r15: D
    # rax: i
    # r8: A_row_ptr
    # r9: tmp_row_ptr
    # r10: j
    # r11: B_ptr
    # rbp: k
    # 
    # We need one more register for the B stride (nj*8).
    # We can compute B[k*nj + j] using imul in the loop, which uses the multiplier in the instruction encoding or a register.
    # `movsd (%r13, %rbp, %?` - no, SSE doesn't do 3-operand with multiple indices and scale like x86? 
    # Actually, x86 addressing modes allow: `reg, base, index, scale`.
    # We have B[k*nj + j].
    # Address = B_base + k * (nj) + j.
    # In bytes: B_base + k * nj * 8 + j * 8.
    # We can do: `movsd (%r13, %rbp, 8), %xmm` IF nj == 1.
    # But nj is runtime.
    # We can use the effective address calculation:
    # `leaq (%r13, %rbp, 8), %r12` -> gives B + k*8. Wrong if nj != 1.
    # 
    # Let's go back to incrementing the pointer.
    # We need to store `stride_b = nj * 8` in a register.
    # We can use %r12 (A base) as a temporary because we don't need A base inside the k-loop (we use r8).
    # We will restore r12 before Phase 2? No, r12 is callee-saved, so we must push/pop it.
    # But we loaded r12 from stack. If we overwrite it, we lose A base.
    # But we don't need A base again in Phase 1.
    # In Phase 2, we need A base? No, Phase 2 uses tmp, C, D.
    # So we can sacrifice r12 (A base) in Phase 1.
    # Let's use r12 for stride_b.

    movq    %rsi, %r12
    shlq    $3, %r12             # r12 = nj * 8 (stride for B)

.Lp1_k:
    cmpq    %rdx, %rbp
    jge     .Lp1_k_done

    # Load A[i*nk + k]
    # A_ptr is in r8, incrementing by 8
    movsd   (%r8), %xmm1

    # Load B[k*nj + j]
    # B_ptr is in r11
    movsd   (%r11), %xmm2

    # acc += a * b
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    # Update pointers
    addq    $8, %r8              # A_ptr += 8
    addq    %r12, %r11           # B_ptr += nj * 8

    incq    %rbp
    jmp     .Lp1_k

.Lp1_k_done:
    # acc = alpha * acc
    mulsd   %xmm6, %xmm0

    # Store to tmp[i*nj + j]
    # tmp_row is r9, offset is j * 8
    # j is r10
    movq    %r10, %r12           # Restore r12 usage? No, r12 is stride.
    # We need to calculate offset j*8.
    # We can use the existing j register r10.
    # `movsd %xmm0, (%r9, %r10, 8)`
    movsd   %xmm0, (%r9, %r10, 8)

    incq    %r10
    jmp     .Lp1_j

.Lp1_next_i:
    incq    %rax
    jmp     .Lp1_i

.Lp1_done:
    # ------------------------------------------------------------------
    # Phase 2: D = beta * D + tmp * C
    # ------------------------------------------------------------------
    # We need to restore r12 (A base) if we used it? 
    # We used r12 as stride in Phase 1.
    # In Phase 2, we don't need A base. We need C base (r14) and D base (r15).
    # So we don't need to restore r12.
    
    # Registers for Phase 2:
    # rdi: ni
    # rsi: nj
    # rcx: nl
    # rbx: tmp
    # r14: C
    # r15: D
    # xmm7: beta
    #
    # Loop i from 0 to ni-1
    xorq    %rax, %rax           # i = 0
.Lp2_i:
    cmpq    %rdi, %rax
    jge     .Lp2_done

    # tmp_row = tmp + i * nj * 8
    # D_row = D + i * nl * 8
    
    movq    %rax, %r8
    imulq   %rsi, %r8
    shlq    $3, %r8
    leaq    (%rbx, %r8), %r8     # r8 = &tmp[i*nj]

    movq    %rax, %r9
    imulq   %rcx, %r9
    shlq    $3, %r9
    leaq    (%r15, %r9), %r9     # r9 = &D[i*nl]

    xorq    %r10, %r10           # j = 0
.Lp2_j:
    cmpq    %rcx, %r10
    jge     .Lp2_next_i

    # Load D[i*nl + j], multiply by beta
    movsd   (%r9, %r10, 8), %xmm0
    mulsd   %xmm7, %xmm0         # xmm0 = beta * D[...]

    # Inner loop k from 0 to nj-1
    # acc += tmp[i*nj + k] * C[k*nl + j]
    
    # We need to iterate k.
    # tmp_ptr = r8 + k*8
    # C_addr = C + (k*nl + j)*8
    
    # We can use pointer incrementation again.
    # tmp_ptr starts at r8.
    # C_ptr starts at C + j*8.
    # Stride for C: nl * 8.
    
    # Let's use r12 for C stride.
    movq    %rcx, %r12
    shlq    $3, %r12             # r12 = nl * 8
    
    movq    %r10, %r13           # r13 = j * 8 ? No, r13 is B base.
    # We can use r13 as C_ptr since we don't need B in Phase 2.
    shlq    $3, %r13
    leaq    (%r14, %r13), %r13   # r13 = &C[j] (first element for k=0)
    
    # Wait, C[k*nl + j]. For k=0, it is C[j].
    # For k=1, it is C[nl + j].
    # So C_ptr starts at C + j*8.
    # We need to shift r10 (j) by 3 first.
    
    # Let's redo the setup for C_ptr.
    movq    %r10, %r13
    shlq    $3, %r13
    leaq    (%r14, %r13), %r13   # r13 = &C[j]

    xorq    %rbp, %rbp           # k = 0
.Lp2_k:
    cmpq    %rsi, %rbp
    jge     .Lp2_k_done

    # Load tmp[i*nj + k]
    movsd   (%r8), %xmm1

    # Load C[k*nl + j]
    movsd   (%r13), %xmm2

    # acc += t * c
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    # Update pointers
    addq    $8, %r8              # tmp_ptr += 8
    addq    %r12, %r13           # C_ptr += nl * 8

    incq    %rbp
    jmp     .Lp2_k

.Lp2_k_done:
    # Store back to D[i*nl + j]
    # D_row is r9, offset is j*8.
    # But wait, r8 was modified in the inner loop. r9 is still D_row.
    # r10 is j.
    movsd   %xmm0, (%r9, %r10, 8)

    incq    %r10
    jmp     .Lp2_j

.Lp2_next_i:
    incq    %rax
    jmp     .Lp2_i

.Lp2_done:
    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .section .note.GNU-stack,"",@progbits
    .size mm2, .-mm2
