    .text
    .globl bicg
    .type bicg, @function

bicg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments
    # %rdi = m, %rsi = n, %rdx = A, %rcx = s, %r8 = q, %r9 = p
    # r is at 8(%rbp) (after push rbp, the 6th arg was at the old rsp, which is now rbp+8)
    # Let's verify:
    # At entry, rsp points to r (6th arg).
    # push %rbp: rsp becomes rbp. rbp now points to saved rbp. r is at rbp+8.
    # Correct.

    movq    %rdi, %r12        # r12 = m
    movq    %rsi, %r13        # r13 = n
    movq    %rdx, %r14        # r14 = A
    movq    %rcx, %r15        # r15 = s
    movq    %r8,  %rbx        # rbx = q
    movq    %r9,  %r11        # r11 = p (use r11 as callee-saved temp? No, r11 is caller saved. Let's use a different one or be careful. r12-r15, rbx are callee saved. r10, r11 are caller saved. Since we don't call functions, we can use them, but let's stick to callee-saved for pointers that persist.)
    # Let's use %r10 for r_ptr (loaded from stack)
    movq    8(%rbp), %r10     # r10 = r

    # Compute m*8 for row stride
    # We need to advance A pointer by m*8 each row.
    # Let's compute it once or use lea/imul.
    # We can use a temp register. Let's use %rax (caller-saved, safe) or compute on the fly.
    # Since we are in a loop, it's better to precompute.
    # But we don't have a spare callee-saved reg.
    # We can store it in a local variable on stack? Or just compute in the loop.
    # Computing in the loop: imul or lea?
    # leaq (, %r12, 8), %rax ; addq %rax, %r14
    # This is 2 instructions per outer loop iteration. Acceptable.

    # 1. Initialize s to 0
    # s is in %r15, m is in %r12
    vpxor   %xmm0, %xmm0, %xmm0
    vmovapd %ymm0, (%r15)     # Store 4 doubles at a time? No, we need to loop.
    
    # Zero out s[0..m-1]
    movq    %r12, %rax        # rax = count
    cmpq    $4, %rax
    jl      .Linit_s_tail
.Linit_s_loop:
    vmovapd %ymm0, (%r15)
    addq    $32, %r15
    subq    $4, %rax
    cmpq    $4, %rax
    jge     .Linit_s_loop
.Linit_s_tail:
    testq   %rax, %rax
    jz      .Linit_s_done
.Linit_s_tail_loop:
    vmovsd  %xmm0, (%r15)
    addq    $8, %r15
    decq    %rax
    jnz     .Linit_s_tail_loop
.Linit_s_done:
    # %r15 is now at s + m*8. We need s_base for the update loop.
    # We can reload %rcx or subtract?
    # Let's save s_base in a register we haven't used for the pointer?
    # We have %rcx (original s). Let's use %rcx for s_base.
    # Wait, %r15 was the pointer. Let's reload s_base into %r15?
    # No, let's just use %rcx as s_base for the whole function.
    # But we modified %r15. Let's just reload %rcx into %r15?
    # Actually, we can just use %rcx directly in the update loop, resetting the pointer each time.
    # So s_base is %rcx.

    # 2. Outer loop over rows i
    # n is in %r13
    # A is in %r14
    # q is in %rbx
    # p is in %r11 (wait, I put p in r11 earlier. Let's keep p in %r9 to save a move? No, %r9 is caller saved. If I use %r9, I must not clobber it. But I am using %r9 for p_base. Let's use %r9 for p_base.)
    # Let's re-verify register usage.
    # Callee-saved: rbx, r12, r13, r14, r15.
    # r12 = m
    # r13 = n
    # r14 = A_base
    # r15 = (was s_ptr, now free/reused)
    # rbx = q_base
    # Caller-saved (safe to use as temporaries since no function calls):
    # rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11
    # Let's use:
    # r10 = r_base (loaded)
    # r11 = i (loop counter)
    # r14 = A_row_ptr (moving)
    # rcx = s_base (constant)
    # r9 = p_base (constant)
    # rdx = temp (for p_cur, s_cur, etc.)
    # r8 = temp? q_base is in rbx.
    
    # Let's refine:
    # r12 = m
    # r13 = n
    # r14 = A_row_ptr
    # rbx = q_base
    # r10 = r_base
    # r11 = i
    # rcx = s_base
    # r9 = p_base

    # Initialize loop variables
    xorl    %r11d, %r11d      # i = 0
    movq    %r14, %r14        # A_row_ptr = A_base (already set)
    # We need to advance A_row_ptr by m*8 each iteration.

.Louter_loop:
    # 1. Compute q[i] = dot(A[i], p)
    # Accumulator in ymm0
    vpxor   %xmm0, %xmm0, %xmm0
    
    # Dot product inner loop
    # We need to iterate m times over A_row and p.
    # Use rax as counter? Or compare pointers?
    # Let's use a counter.
    movq    %r12, %rax        # rax = m
    movq    %r14, %rdx        # rdx = A_row_cur
    movq    %r9,  %r8         # r8 = p_cur

    cmpq    $4, %rax
    jl      .Ldot_tail
    
.Ldot_loop:
    vmovapd (%rdx), %ymm1     # A
    vmovapd (%r8),  %ymm2     # p
    vmulpd  %ymm1, %ymm2, %ymm3 # A*p
    vaddpd  %ymm3, %ymm0, %ymm0 # acc += A*p
    addq    $32, %rdx
    addq    $32, %r8
    subq    $4, %rax
    cmpq    $4, %rax
    jge     .Ldot_loop

.Ldot_tail:
    testq   %rax, %rax
    jz      .Ldot_done
    
    # Scalar tail for dot product
    # rax = 1, 2, or 3
    # Use xmm1 for temp
.Ldot_tail_loop:
    vmovsd  (%rdx), %xmm1     # A[j]
    vmulsd  (%r8),  %xmm1, %xmm1 # A[j]*p[j]
    addsd   %xmm1, %xmm0, %xmm0 # acc += ...
    addq    $8, %rdx
    addq    $8, %r8
    decq    %rax
    jnz     .Ldot_tail_loop

.Ldot_done:
    # Horizontal sum of ymm0
    # ymm0 = [d0, d1, d2, d3]
    vextractf128 %xmm1, %ymm0, 1   # xmm1 = [d2, d3]
    vmovdqa      %xmm2, %ymm0      # xmm2 = [d0, d1]
    addpd        %xmm1, %xmm2      # xmm2 = [d0+d2, d1+d3]
    movhlps      %xmm1, %xmm2      # xmm1 = [d1+d3, d1+d3]
    addsd        %xmm1, %xmm2      # xmm2 = [d0+d1+d2+d3, ...]
    
    # Store to q[i]
    # q[i] is rbx + i*8
    movq    %r11, %rax        # rax = i
    salq    $3, %rax          # rax = i*8
    addq    %rbx, %rax        # rax = q + i*8
    vmovsd  %xmm2, (%rax)     # Store result

    # 2. Update s[j] += r[i] * A[i][j]
    # Load r[i]
    # r[i] is r_base + i*8
    movq    %r11, %rax        # rax = i
    salq    $3, %rax          # rax = i*8
    addq    %r10, %rax        # rax = r + i*8
    vmovsd  (%rax), %xmm1     # xmm1 = r[i]
    vbroadcastsd %xmm1, %ymm1 # ymm1 = [r[i], r[i], r[i], r[i]]

    # Inner loop for updating s
    # We need to iterate m times over A_row and s.
    # Note: A_row_ptr is still in %r14 (we used %rdx for the dot product copy, so %r14 is intact).
    # s_base is in %rcx.
    movq    %r12, %rax        # rax = m
    movq    %r14, %rdx        # rdx = A_row_cur
    movq    %rcx,  %r8         # r8 = s_cur

    cmpq    $4, %rax
    jl      .Lsupdate_tail
    
.Lsupdate_loop:
    vmovapd (%rdx), %ymm2     # A[i][j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm3 # r[i] * A[i][j..j+3]
    vmovapd (%r8),  %ymm4     # s[j..j+3]
    vaddpd  %ymm3, %ymm4, %ymm4 # s += r[i]*A
    vmovapd %ymm4, (%r8)      # Store s
    addq    $32, %rdx
    addq    $32, %r8
    subq    $4, %rax
    cmpq    $4, %rax
    jge     .Lsupdate_loop

.Lsupdate_tail:
    testq   %rax, %rax
    jz      .Lsupdate_done
    
    # Scalar tail for s update
.Lsupdate_tail_loop:
    vmovsd  (%rdx), %xmm2     # A[i][j]
    vmulsd  %xmm1, %xmm2, %xmm2 # r[i] * A[i][j]
    vmovsd  (%r8),  %xmm4     # s[j]
    addsd   %xmm2, %xmm4      # s[j] += r[i]*A[i][j]
    vmovsd  %xmm4, (%r8)      # Store s[j]
    addq    $8, %rdx
    addq    $8, %r8
    decq    %rax
    jnz     .Lsupdate_tail_loop

.Lsupdate_done:
    # End of inner updates for this row

    # Advance to next row
    incq    %r11              # i++
    cmpq    %r13, %r11
    jl      .Louter_loop

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size bicg, .-bicg
