.section .text
.globl mm3
.type mm3, @function
mm3:
    # System V calling convention for x86-64 Linux
    # Arguments:
    # %rdi = ni
    # %rsi = nj
    # %rdx = nk
    # %rcx = nl
    # %r8  = nm
    # %r9  = E (scratch, ni x nj)
    # stack: A, B, F (scratch, nj x nl), C, D, G
    
    # Push callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # Make room for 7 pointer registers on stack if needed, 
    # but we'll load stack args first then reassign.
    
    # Load stack arguments into registers
    # Current stack after pushes:
    # [rsp+0]  = saved r15
    # [rsp+8]  = saved r14
    # [rsp+16] = saved r13
    # [rsp+24] = saved r12
    # [rsp+32] = saved rbx
    # [rsp+40] = saved rbp
    # [rsp+48] = A
    # [rsp+56] = B
    # [rsp+64] = F
    # [rsp+72] = C
    # [rsp+80] = D
    # [rsp+88] = G
    
    movq    (%rsp), %rax       # Load A? No, offsets are wrong.
    # Let's carefully map stack offsets after 6 pushes.
    # push r15, r14, r13, r12, rbx, rbp
    # So:
    # rsp+0: r15
    # rsp+8: r14
    # rsp+16: r13
    # rsp+24: r12
    # rsp+32: rbx
    # rsp+40: rbp
    # rsp+48: A
    # rsp+56: B
    # rsp+64: F
    # rsp+72: C
    # rsp+80: D
    # rsp+88: G
    
    movq    48(%rsp), %r10     # A
    movq    56(%rsp), %r11     # B
    movq    64(%rsp), %r16     # F (temporary, will move to proper reg)
    movq    72(%rsp), %r12     # C
    movq    80(%rsp), %r13     # D
    movq    88(%rsp), %r14     # G
    
    # We used r12, r13, r14 for C, D, G temporarily.
    # Now load sizes into callee-saved regs.
    # We need to save ni, nj, nk, nl, nm.
    # We have r12, r13, r14, r15, rbx available (after we reassign C, D, G to other regs if needed, 
    # or we can just use the registers we just loaded and reorganize).
    
    # Let's reorganize:
    # Sizes: ni (rdi), nj (rsi), nk (rdx), nl (rcx), nm (r8)
    # Pointers: A(r10), B(r11), F(r16), C(r12), D(r13), G(r14), E(r9)
    
    # Save sizes into callee-saved:
    # r15 = ni
    # rbx = nj
    # r12 = nk
    # r13 = nl
    # r14 = nm
    # But r12, r13, r14 currently hold C, D, G.
    # Let's move C, D, G to r15? No, r15 is for ni.
    # Let's use a different scheme.
    
    # Move C, D, G to other registers:
    # C -> r15? No.
    # Let's just load sizes into specific regs and move pointers to others.
    
    # Final Register Assignment:
    # Sizes:
    # r12 = ni
    # r13 = nj
    # r14 = nk
    # r15 = nl
    # rbx = nm
    # Pointers:
    # r10 = A
    # r11 = B
    # r8  = C  (was D, move)
    # r9  = D  (was E, move)
    # r16 = E  (was F, move? No, r9 was E)
    # Let's do this:
    movq    %rdi, %r12         # ni
    movq    %rsi, %r13         # nj
    movq    %rdx, %r14         # nk
    movq    %rcx, %r15         # nl
    movq    %r8,  %rbx         # nm
    
    # Pointers:
    # A = r10
    # B = r11
    # C = r8  (load from stack)
    # D = r9  (load from stack)
    # E = r10? No.
    # Let's assign:
    # r10 = A
    # r11 = B
    # r16 = C (from stack 72(%rsp))
    # r8  = D (from stack 80(%rsp))
    # r9  = E (original arg)
    # rsi = F (from stack 64(%rsp))
    # rdx = G (from stack 88(%rsp))
    
    movq    72(%rsp), %r16     # C
    movq    80(%rsp), %r8      # D
    movq    64(%rsp), %rsi     # F
    movq    88(%rsp), %rdx     # G
    # r9 is already E from args.
    # r10 is already A.
    # r11 is already B.
    
    # Now we have:
    # Sizes: r12(ni), r13(nj), r14(nk), r15(nl), rbx(nm)
    # Pointers: r10(A), r11(B), r16(C), r8(D), r9(E), rsi(F), rdx(G)
    
    # Strides (in bytes):
    # A: nk * 8 = r14 * 8
    # B: nj * 8 = r13 * 8
    # C: nm * 8 = rbx * 8
    # D: nl * 8 = r15 * 8
    # E: nj * 8 = r13 * 8
    # F: nl * 8 = r15 * 8
    # G: nl * 8 = r15 * 8
    
    # We will compute:
    # E = A * B
    # F = C * D
    # G = E * F
    
    # ============================================================
    # Part 1: E = A * B
    # A is ni x nk, B is nk x nj, E is ni x nj
    # E[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]
    #
    # Loop structure:
    # for i = 0 to ni-1
    #   for j = 0 to nj-1 (vectorized by 4)
    #     acc = 0
    #     for k = 0 to nk-1
    #       acc += A[i][k] * B[k][j..j+3]
    #     E[i][j..j+3] = acc
    #
    # Registers for Part 1:
    # i loop: use a counter, e.g., %ecx
    # j loop: use a counter, e.g., %edx
    # k loop: use a counter, e.g., %esi
    # Pointers:
    #   A_row: r10 + i * nk * 8
    #   B_ptr: r11
    #   E_row: r9 + i * nj * 8
    
    # Precompute strides
    movq    %r14, %rax
    shlq    $3, %rax           # stride_A = nk * 8
    movq    %r13, %rcx
    shlq    $3, %rcx           # stride_B = nj * 8
    movq    %rcx, %r15         # stride_E = nj * 8 (same as stride_B)
    
    # i loop for E
    xorl    %ecx, %ecx         # i = 0
    .Lmm3_loop_i1:
    cmpq    %r12, %rcx         # if i >= ni, exit
    jge     .Lmm3_done_E       # wait, %r12 is ni, but %rcx is i?
    # Wait, I used %rcx for stride_B. I need to be careful with register reuse.
    # Let's use %r11 for i loop? No, r11 is B.
    # Let's use %eax for i, %ebx for j, %esi for k? No, rbx is nm.
    # Let's use caller-saved regs for loop vars:
    # %r10, %r11, %r12, %r13, %r14, %r15, %rbx are "reserved" for sizes/pointers.
    # Free caller-saved: %rax, %rcx, %rdx, %rsi, %rdi, %r8, %r9, %r10, %r11
    # But r8, r9, r10, r11 are used for pointers.
    # Let's use %rax, %rcx, %rdx for loop counters in Part 1.
    # %rax = i
    # %rcx = j
    # %rdx = k
    
    # Recalculate strides into specific regs to avoid overwriting pointers.
    # stride_A = r14 * 8
    # stride_B = r13 * 8
    # stride_E = r13 * 8
    
    xorl    %eax, %eax         # i = 0
    .Lmm3_i1:
    cmpq    %r12, %rax         # i < ni?
    jge     .Lmm3_done_E
    
    # Set up pointers for row i
    movq    %r14, %rcx
    imulq   %rax, %rcx         # i * nk
    shlq    $3, %rcx           # * 8
    leaq    (%r10, %rcx), %r8  # A_row = A + i * nk * 8
    leaq    (%r9, %rcx, 1), %rdi  # E_row? Wait, E stride is nj, not nk.
    # Fix: E_row = E + i * nj * 8
    movq    %r13, %rcx
    imulq   %rax, %rcx
    shlq    $3, %rcx
    leaq    (%r9, %rcx), %rdi  # E_row
    
    # j loop, vectorized by 4
    xorl    %ecx, %ecx         # j = 0
    .Lmm3_j1:
    cmpq    %r13, %rcx         # j < nj?
    jge     .Lmm3_next_i1
    
    # Check if we can do 4-wide
    movq    %r13, %rsi
    subq    %rcx, %rsi         # nj - j
    cmpq    $4, %rsi
    jl      .Lmm3_j1_rem
    
    # Vector part: 4 doubles
    vzeroaps %ymm0
    vzeroaps %ymm1
    vzeroaps %ymm2
    vzeroaps %ymm3
    
    # k loop
    xorl    %esi, %esi         # k = 0
    .Lmm3_k1:
    cmpq    %r14, %rsi         # k < nk?
    jge     .Lmm3_store1
    
    # Load A[i][k]
    movsd   8(%r8, %rsi, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0
    
    # Load B[k][j..j+3]
    # B_ptr = B + k * nj * 8 + j * 8
    movq    %r13, %rax
    imulq   %rsi, %rax         # k * nj
    addq    %rcx, %rax         # + j
    shlq    $3, %rax           # * 8
    leaq    (%r11, %rax), %rax # B_row_ptr
    
    vmulpd  (%rax), %ymm0, %ymm0
    vmulpd  32(%rax), %ymm0, %ymm1
    vmulpd  64(%rax), %ymm0, %ymm2
    vmulpd  96(%rax), %ymm0, %ymm3
    
    vaddpd  %ymm0, %ymm0, %ymm0  # dummy to avoid? No, we want to accumulate
    # Actually:
    # ymm0 += A[i][k] * B[k][j]
    # ymm1 += A[i][k] * B[k][j+1]
    # etc.
    # We loaded B[k][j] into ymm0? No, vmulpd dest, src1, src2
    # vmulpd (%rax), %ymm0, %ymm0 means ymm0 = ymm0 * B[k][j]
    # But ymm0 was broadcast A[i][k]. So ymm0 now holds A[i][k]*B[k][j].
    # We need to ADD this to accumulator.
    # Let's use separate accumulators.
    # Let's rename: acc0, acc1, acc2, acc3
    # We had:
    # vzeroaps %ymm0, %ymm1, %ymm2, %ymm3 (acc0..3)
    # In k-loop:
    #   vbroadcastsd A[i][k] -> ymm4
    #   vmulpd B[k][j], ymm4, ymm5
    #   vaddpd ymm5, acc0, acc0
    #   ...
    
    # Let's rewrite Part 1 inner loop more carefully.
    
    # Restart Part 1 implementation in code below.
    jmp .Lmm3_done_E # placeholder, will fix

.Lmm3_done_E:
    # Part 2 and 3 would follow
    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
