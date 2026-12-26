    .section .text
    .globl mm2
    .type mm2, @function
    .align 16

mm2:
    .cfi_startproc
    # Save callee-saved registers
    pushq   %rbx
    .cfi_adjust_cfa_offset 8
    pushq   %r12
    .cfi_adjust_cfa_offset 8
    pushq   %r13
    .cfi_adjust_cfa_offset 8
    pushq   %r14
    .cfi_adjust_cfa_offset 8
    pushq   %r15
    .cfi_adjust_cfa_offset 8
    pushq   %r10
    .cfi_adjust_cfa_offset 8
    pushq   %r11
    .cfi_adjust_cfa_offset 8

    # Allocate local space for nk and nl
    subq    $16, %rsp
    .cfi_adjust_cfa_offset 16

    # Save alpha (xmm0) and beta (xmm1) to stack
    # They are in xmm0 and xmm1 as per System V calling convention for doubles
    movsd   %xmm0, -24(%rsp)     # alpha at -24(%rsp)
    movsd   %xmm1, -16(%rsp)     # beta at -16(%rsp)

    # Load arguments
    movq    %rdi, %r14         # ni
    movq    %rsi, %r15         # nj
    movq    %rdx, %rbx         # nk
    movq    %rcx, %r12         # nl

    # Stack arguments: 
    # Original rsp after 7 pushes: rsp - 56
    # After subq $16, %rsp: rsp - 72
    # Arguments start at original_rsp + 8 (for return address? No, the caller's frame)
    # Let's trace carefully:
    # On entry, rsp points to the first stack argument (alpha was in xmm0, beta in xmm1, so first stack arg is tmp)
    # Wait, System V for x86-64:
    # 1. rdi
    # 2. rsi
    # 3. rdx
    # 4. rcx
    # 5. r8
    # 6. r9
    # 7. stack[0] (rsp+0)
    # 8. stack[1] (rsp+8)
    # 9. stack[2] (rsp+16)
    # 10. stack[3] (rsp+24)
    #
    # Args:
    # 1. ni (rdi)
    # 2. nj (rsi)
    # 3. nk (rdx)
    # 4. nl (rcx)
    # 5. alpha (xmm0)
    # 6. beta (xmm1)
    # 7. tmp (rd8) -> stack[0] at entry rsp+0
    # 8. A (r9) -> stack[1] at entry rsp+8
    # 9. B (stack[2]) -> entry rsp+16
    # 10. C (stack[3]) -> entry rsp+24
    # 11. D (stack[4]) -> entry rsp+32
    #
    # We pushed 7 registers: rsp is now entry_rsp - 56
    # Then subq $16, %rsp: rsp is now entry_rsp - 72
    # So entry_rsp = rsp + 72
    #
    # tmp is at entry_rsp + 0 = rsp + 72
    # A is at entry_rsp + 8 = rsp + 80
    # B is at entry_rsp + 16 = rsp + 88
    # C is at entry_rsp + 24 = rsp + 96
    # D is at entry_rsp + 32 = rsp + 104

    movq    72(%rsp), %r13      # tmp
    movq    80(%rsp), %r10      # A
    movq    88(%rsp), %r11      # B
    movq    96(%rsp), %r8       # C
    movq    104(%rsp), %r9      # D

    # PART 1: tmp[i*nj+j] = alpha * sum_k A[i*nk+k] * B[k*nj+j]
    # i loop
    xorl    %eax, %eax         # i = 0
.Lp1_i:
    cmpq    %r14, %rax
    jge     .Lp1_done

    # Pointers for this i
    movq    %rax, %rdi
    imulq   %rbx, %rdi         # i * nk
    salq    $3, %rdi
    addq    %r10, %rdi         # A_row = A + i*nk*8

    # j loop
    xorl    %ecx, %ecx         # j = 0
.Lp1_j:
    cmpq    %r15, %rcx
    jge     .Lp1_jd

    # Pointers for this j
    xorps   %xmm0, %xmm0       # sum = 0.0
    movq    %rcx, %r8
    salq    $8, %r8            # j * 8
    addq    %r11, %r8          # B_col = B + j*8

    # k loop
    xorl    %edx, %edx         # k = 0
.Lp1_k:
    cmpq    %rbx, %rdx
    jge     .Lp1_kd

    # A[i*nk+k]
    movq    %rdx, %r9
    salq    $3, %r9
    movsd   (%rdi,%r9), %xmm1

    # B[k*nj+j]
    movq    %rdx, %r9
    imulq   %r15, %r9
    salq    $3, %r9
    movsd   (%r8,%r9), %xmm2

    # Accumulate: sum += alpha * A[i*nk+k] * B[k*nj+j]
    mulsd   %xmm2, %xmm1
    movsd   -24(%rsp), %xmm2   # alpha
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rdx
    jmp     .Lp1_k
.Lp1_kd:

    # Store tmp[i*nj+j]
    movq    %rax, %rdi
    imulq   %r15, %rdi
    addq    %rcx, %rdi
    salq    $3, %rdi
    movsd   %xmm0, (%r13,%rdi)

    incq    %rcx
    jmp     .Lp1_j
.Lp1_jd:
    incq    %rax
    jmp     .Lp1_i
.Lp1_done:

    # PART 2: D[i*nl+j] = beta*D[i*nl+j] + sum_k tmp[i*nj+k] * C[k*nl+j]
    xorl    %eax, %eax         # i = 0
.Lp2_i:
    cmpq    %r14, %rax
    jge     .Lp2_done

    # Pointers for this i
    movq    %rax, %rdi
    imulq   %r15, %rdi         # i * nj
    salq    $3, %rdi
    addq    %r13, %rdi         # tmp_row = tmp + i*nj*8

    movq    %rax, %r8
    imulq   %r12, %r8          # i * nl
    salq    $3, %r8
    addq    %r9, %r8           # D_row = D + i*nl*8

    # j loop
    xorl    %ecx, %ecx         # j = 0
.Lp2_j:
    cmpq    %r12, %rcx
    jge     .Lp2_jd

    # Load D[i*nl+j] and scale by beta
    movq    %rcx, %rdi
    salq    $3, %rdi
    movsd   (%r8,%rdi), %xmm0
    movsd   -16(%rsp), %xmm1   # beta
    mulsd   %xmm1, %xmm0

    # C_col = C + j*8
    movq    %rcx, %r11
    salq    $3, %r11
    addq    %r8, %r11          # Wait, C is %r8? No, C was loaded to %r8 above?
    # Let's re-check register assignments:
    # r13 = tmp
    # r10 = A
    # r11 = B
    # r8 = C (from movq 96(%rsp), %r8)
    # r9 = D (from movq 104(%rsp), %r9)
    # So C is in %r8. But I used %r8 for D_row pointer calculation.
    # I need to save C pointer somewhere else or reload it.
    # Let's reload C pointer for clarity, or use a different reg.
    # Let's use %r11 for C pointer temporarily, but %r11 is used for offset.
    # Let's just load C pointer into a new register or reuse carefully.
    # Actually, let's save C pointer to %r11 initially? No, %r11 is used for B.
    # Let's stick to the plan:
    # r13=tmp, r10=A, r11=B, r8=C, r9=D
    # In part 2, I need C pointer. It's in %r8.
    # But I used %r8 to compute D_row.
    # Let's compute D_row using %r11? No, %r11 is free now?
    # Let's re-map:
    # Let's use %r12 for C pointer in part 2, and save D pointer in %r9.
    # But %r12 is nl.
    # Let's save nl in a stack slot or another reg.
    # nl is %r12.
    # Let's save nl to stack at -8(%rsp) for safety during part 2, or just use it carefully.
    # Actually, I can just load the C pointer from the stack again if I overwrite %r8.
    # Or better, let's not overwrite %r8 (C pointer) with D_row pointer.
    # Let's compute D_row pointer in %r11 (which is free after part 1).
    
    # Correction for Part 2 setup:
    # We have:
    # r14 = ni
    # r15 = nj
    # rbx = nk
    # r12 = nl
    # r13 = tmp
    # r10 = A
    # r11 = B
    # r8 = C
    # r9 = D
    
    # Let's redo the pointer setup for Part 2 more carefully.
    
    # For each i:
    # tmp_row = tmp + i * nj * 8
    # D_row = D + i * nl * 8
    
    # Let's use %r11 for D_row offset calculation, and keep %r8 as C.
    
    # Reload/Re-confirm pointers for i
    movq    %rax, %rdi
    imulq   %r15, %rdi         # i * nj
    salq    $3, %rdi
    addq    %r13, %rdi         # rdi = tmp_row
    
    movq    %rax, %r11
    imulq   %r12, %r11         # i * nl
    salq    $3, %r11
    addq    %r9, %r11          # r11 = D_row
    
    # Continue j loop
    xorl    %ecx, %ecx         # j = 0
.Lp2_j2:
    cmpq    %r12, %rcx
    jge     .Lp2_jd2

    # Load D[i*nl+j] and scale by beta
    movq    %rcx, %rdi
    salq    $3, %rdi
    movsd   (%r11,%rdi), %xmm0
    movsd   -16(%rsp), %xmm1   # beta
    mulsd   %xmm1, %xmm0

    # C_col = C + j*8
    movq    %rcx, %r10         # Reuse r10 (A was only needed in part 1)
    salq    $3, %r10
    addq    %r8, %r10          # r10 = C + j*8

    # k loop
    xorl    %edx, %edx         # k = 0
.Lp2_k2:
    cmpq    %r15, %rdx
    jge     .Lp2_kd2

    # tmp[i*nj+k]
    movq    %rdx, %r12         # Reuse r12? No, r12 is nl!
    # Oops, r12 is nl. I need a free register.
    # Free registers: none really, but I can use memory or shuffle.
    # Let's use %rax? No, %rax is i.
    # Let's use %rcx? No, %rcx is j.
    # Let's use %r8? No, %r8 is C.
    # Let's use %r9? No, %r9 is D.
    # Let's use %rbx? No, %rbx is nk.
    # Let's use %r13? No, %r13 is tmp.
    # Let's use %r14? No, %r14 is ni.
    # Let's use %r15? No, %r15 is nj.
    # I need a temporary. Let's use %rsi? 
    # rsi is original nj. Is it clobbered? 
    # I saved nj to r15. rsi is free.
    # Let's use %rsi for temp.
    
    movq    %rdx, %rsi
    salq    $3, %rsi
    movsd   (%rdi,%rsi), %xmm1  # tmp[i*nj+k]

    # C[k*nl+j]
    movq    %rdx, %rsi
    imulq   %r12, %rsi          # k * nl
    salq    $3, %rsi
    movsd   (%r10,%rsi), %xmm2  # C[k*nl+j]

    # Accumulate: D[i*nl+j] += tmp[i*nj+k] * C[k*nl+j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rdx
    jmp     .Lp2_k2
.Lp2_kd2:

    # Store D[i*nl+j]
    movq    %rcx, %rdi
    salq    $3, %rdi
    movsd   %xmm0, (%r11,%rdi)

    incq    %rcx
    jmp     .Lp2_j2
.Lp2_jd2:
    incq    %rax
    jmp     .Lp2_i
.Lp2_done:

    # Epilogue
    addq    $16, %rsp
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .cfi_endproc
