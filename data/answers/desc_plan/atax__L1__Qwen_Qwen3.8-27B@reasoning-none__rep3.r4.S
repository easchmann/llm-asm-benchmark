	.text
	.globl atax
	.p2align 4

atax:
    # Save callee-saved registers
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx
    pushq   %r11
    pushq   %rdi      # save return address context? No, rdi is argument. 
    # Actually rdi is m, we move it. Let's push rdi? No, we move m to r12.
    # But we clobber rdi in loops. We don't need to save rdi as callee-saved, it's caller-saved.
    # We only need to save r12-r15, rbx, r11 (we are using r11 as callee-saved? No, r11 is caller-saved!
    # System V ABI: 
    # Caller-saved: rax, rcx, rdx, rsi, rdi, r8-r11
    # Callee-saved: rbx, r12-r15, rbp
    # So r11 is CALLER-SAVED. I don't need to save r11 unless I use it as a pointer that needs to persist.
    # But I used r11 for y. I can just use r11 freely without saving, as long as I don't rely on it after ret.
    # Wait, I pushed r11 and rbx above. That's fine, just unnecessary for r11 but harmless.
    # Let's re-evaluate register usage.
    # Inputs:
    # rdi: m
    # rsi: n
    # rdx: A
    # rcx: x
    # r8: y
    # r9: tmp
    
    # Let's fix the register allocation to be safer.
    # r12 = m
    # r13 = n
    # r14 = A
    # r15 = x
    # rbx = y
    # r11 = tmp (r11 is caller saved, but I pushed it, so it's safe to use and restore)
    # Actually, let's just use callee-saved regs for pointers to avoid confusion.
    # r12 = m
    # r13 = n
    # r14 = A
    # r15 = x
    # rbx = y
    # rbp? No, use r11? No, r11 is caller saved. 
    # I pushed r11, so I can use it.
    # Let's redo the prologue cleanly.

    # I already pushed r12, r13, r14, r15, rbx, r11, rdi.
    # Wait, the previous code pushed rdi. rdi is an input. I don't need to save rdi for the caller.
    # But I overwrote rdi with y pointer. That's fine.
    # The issue in the previous code was likely the logic for the dot product tail or addressing.
    
    # Let's restart the function body carefully.
    popq    %rdi      # undo extra push if I made a mistake? No, I'm rewriting.
    popq    %r11
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret             # This was the old ret, I need to replace the whole thing.

atax:
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx

    movq    %rdi, %r12      # r12 = m
    movq    %rsi, %r13      # r13 = n
    movq    %rdx, %r14      # r14 = A
    movq    %rcx, %r15      # r15 = x
    movq    %r8,  %rbx      # rbx = y
    movq    %r9,  %r11      # r11 = tmp (r11 is caller-saved, but we are in a function, we can use it. No need to save r11 if we don't clobber it? We do clobber it. But we don't need to preserve it for the caller. So we don't push/pop r11.)
    # Wait, r11 is caller saved. I can use it freely. I don't need to push it.
    # But I used r11 in the previous code and pushed it. That's okay, just wasted space.
    # Let's stick to pushing only callee-saved: r12, r13, r14, r15, rbx.
    # I pushed rbx. Good.
    
    testq   %r13, %r13
    je      .Lend

    # ---- Phase 1: zero y[0..n-1] ----
    # rbx = pointer to y
    # r13 = n
    movq    %rbx, %rdi      # rdi = current pointer to y
    movq    %r13, %rcx
    andq    $~3, %rcx       # rcx = n_aligned
    shrq    $2, %rcx        # rcx = number of ymm chunks

    vpxor   %ymm0, %ymm0, %ymm0

.Lzvec:
    testq   %rcx, %rcx
    je      .Lztail
    vmovapd %ymm0, 0(%rdi)
    addq    $32, %rdi
    decq    %rcx
    jmp     .Lzvec

.Lztail:
    # Handle remaining n % 4 elements
    movq    %r13, %rcx
    andq    $3, %rcx
.Lztl:
    testq   %rcx, %rcx
    je      .Lp1done
    vmovsd  %xmm0, 0(%rdi)   # xmm0 is 0 because ymm0 is 0
    addq    $8, %rdi
    decq    %rcx
    jmp     .Lztl

.Lp1done:
    # ---- Phase 2: loop over rows i = 0..m-1 ----
    movq    %r12, %rcx      # rcx = row counter (m)

.Lrowloop:
    testq   %rcx, %rcx
    je      .Lend

    # --- 2a: Compute tmp[i] = dot(A[i,:], x) ---
    # r14 = pointer to A[i,0]
    # r15 = pointer to x
    # r13 = n
    # r11 = pointer to tmp[i]

    movq    %r13, %rdx
    andq    $~3, %rdx
    shrq    $2, %rdx        # rdx = num_ymm chunks (n/4)

    # Initialize accumulators
    vpxor   %ymm0, %ymm0, %ymm0
    vpxor   %ymm1, %ymm1, %ymm1
    vpxor   %ymm2, %ymm2, %ymm2
    vpxor   %ymm3, %ymm3, %ymm3

    movq    %r14, %rdi      # rdi = ptr to A row
    movq    %r15, %rsi      # rsi = ptr to x
    movq    %rdx, %r8       # r8 = loop count

.Ldpvec:
    testq   %r8, %r8
    je      .Ldptail

    # Process 16 elements (4 ymm chunks) per iteration
    vmovapd  0(%rdi),  %ymm4
    vmovapd  0(%rsi),  %ymm5
    vfmadd231pd %ymm5, %ymm4, %ymm0

    vmovapd  32(%rdi), %ymm4
    vmovapd  32(%rsi), %ymm5
    vfmadd231pd %ymm5, %ymm4, %ymm1

    vmovapd  64(%rdi), %ymm4
    vmovapd  64(%rsi), %ymm5
    vfmadd231pd %ymm5, %ymm4, %ymm2

    vmovapd  96(%rdi), %ymm4
    vmovapd  96(%rsi), %ymm5
    vfmadd231pd %ymm5, %ymm4, %ymm3

    addq    $128, %rdi
    addq    $128, %rsi
    decq    %r8
    jmp     .Ldpvec

.Ldptail:
    # Handle remaining n % 4 elements with scalar operations
    movq    %r13, %rcx
    andq    $3, %rcx

    # First, sum up the 4 ymm accumulators into a single scalar
    # vaddpd %ymm1, %ymm0, %ymm0
    # vaddpd %ymm3, %ymm2, %ymm2
    # vaddpd %ymm2, %ymm0, %ymm0
    # Now ymm0 has 4 pairs of sums.
    # We need to sum all 4 lanes of ymm0.
    # movhps or shuffle.
    # Let's use a horizontal sum method.
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    
    # Sum the 4 elements in ymm0
    # Shuffle to add high and low
    vpshufd $0x1B, %ymm0, %ymm1  # 0x1B = 10111 -> swap pairs? 
    # Actually, simpler:
    # vextractf128 $0, %ymm0, %xmm0
    # vextractf128 $1, %ymm0, %xmm1
    # vaddpd %xmm1, %xmm0, %xmm0
    # Now xmm0 has 2 elements: [sum0+sum2, sum1+sum3]
    # movlhps %xmm0, %xmm1
    # vaddsd %xmm1, %xmm0, %xmm0
    vextractf128 $0, %ymm0, %xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    movlhps %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    # xmm0 holds the sum of the vectorized part.

    # Add tail elements
.Ldptl:
    testq   %rcx, %rcx
    je      .Ldpdone
    movsd   (%rdi), %xmm2
    movsd   (%rsi), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rcx
    jmp     .Ldptl

.Ldpdone:
    # Store the sum to tmp[i]
    movsd   %xmm0, 0(%r11)

    # --- 2b: y[j] += A[i][j] * tmp[i] for j = 0..n-1 ---
    # Load tmp[i] and broadcast
    vmovsd  0(%r11), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # Reset pointers
    movq    %r14, %rdi      # rdi = ptr to A row start
    movq    %rbx, %rsi      # rsi = ptr to y start

    # Compute number of ymm chunks
    movq    %r13, %rdx
    andq    $~3, %rdx
    shrq    $2, %rdx

.Luvec:
    testq   %rdx, %rdx
    je      .Lutail

    # Process 4 elements
    vmovapd 0(%rdi), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm1
    vaddpd  0(%rsi), %ymm1, %ymm1
    vmovapd %ymm1, 0(%rsi)

    addq    $32, %rdi
    addq    $32, %rsi
    decq    %rdx
    jmp     .Luvec

.Lutail:
    # Handle remaining n % 4 elements
    movq    %r13, %rcx
    andq    $3, %rcx
    vextractf128 $0, %ymm0, %xmm0

.Lutl:
    testq   %rcx, %rcx
    je      .Lrowend
    vmovsd  (%rdi), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm1
    vaddsd  (%rsi), %xmm1, %xmm1
    movsd   %xmm1, (%rsi)

    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rcx
    jmp     .Lutl

.Lrowend:
    # Advance to next row
    # r14 += n * 8
    movq    %r13, %rax
    salq    $3, %rax
    addq    %rax, %r14

    # r11 += 8
    addq    $8, %r11

    # Decrement row counter
    decq    %rcx
    jmp     .Lrowloop

.Lend:
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret
