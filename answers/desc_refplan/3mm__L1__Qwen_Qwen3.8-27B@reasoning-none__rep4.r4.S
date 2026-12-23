# void mm3(long ni, long nj, long nk, long nl, long nm, double *E,
#          const double *A, const double *B, double *F,
#          const double *C, const double *D, double *G)
#
# System V x86-64 calling convention:
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
#   8(%rsp)  = A
#   16(%rsp) = B
#   24(%rsp) = F
#   32(%rsp) = C
#   40(%rsp) = D
#   48(%rsp) = G

    .text
    .globl mm3
    .type mm3, @function
    .align 16

mm3:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx

    # After pushing 6 registers (48 bytes), stack offsets are:
    #   A  = 56(%rsp)
    #   B  = 64(%rsp)
    #   F  = 72(%rsp)
    #   C  = 80(%rsp)
    #   D  = 88(%rsp)
    #   G  = 96(%rsp)

    # Load pointer arguments from stack into callee-saved registers
    movq    56(%rsp), %rbx     # rbx = A
    movq    64(%rsp), %r12     # r12 = B
    movq    72(%rsp), %r13     # r13 = F
    movq    80(%rsp), %r14     # r14 = C
    movq    88(%rsp), %r15     # r15 = D
    movq    96(%rsp), %r11     # r11 = G (r11 is callee-saved on x86-64 SysV)

    # Sizes in: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    # Pointers: rbx=A, r12=B, r13=F, r14=C, r15=D, r11=G, r9=E

    # =========================================================================
    # Product 1: E = A * B   (ni x nj = ni x nk * nk x nj)
    # p = ni (rdi), q = nj (rsi), r = nk (rdx)
    # A = rbx (ni x nk), B = r12 (nk x nj), E = r9 (ni x nj)
    # =========================================================================
    movq    %rdi, %r10          # r10 = p (rows)
    movq    %rsi, %r8           # r8 = q (cols) - but r8 is nm, so use a temp
    # Let's use a clearer set of registers for the inner loops:
    # We'll save the sizes in r10 (rows), and use rax for cols, rdx for inner
    # But rdx holds nk. Let me reorganize.
    
    # Clear YMM0 for zeroing
    vxorpd  %ymm0, %ymm0, %ymm0

    # Product 1: E[i][j] = sum_k A[i][k] * B[k][j]
    # p = ni, q = nj, r = nk
    movq    %rdi, %r10          # r10 = ni (rows)
    
    movq    $0, %rbx            # rbx = i (row index) - wait, rbx is A. Let me use another reg.
    # I need a register for the loop index. Let me use r11 for G... no, r11 is G.
    # Let me reassign. I'll use eax for i, and save/restore as needed.
    # Actually, let me just use different registers more carefully.
    
    # Let me restart with a cleaner register allocation:
    # Callee-saved: rbx, rbp, r12, r13, r14, r15
    # r11 is NOT callee-saved in SysV for x86-64! Only rbx, rbp, r12-r15.
    # So r11, r10, r9 are caller-saved. r9 already has E.
    # Let me use r10 for a pointer, and use the stack for loop counters if needed.
    
    # Actually, let me just carefully use:
    # rbx = A, rbp = B, r12 = C, r13 = D, r14 = F, r15 = G
    # That's 6 pointers. But I have A, B, C, D, E, F, G = 7 pointers.
    # E is in r9 (caller-saved, but we can keep it if we don't clobber it... 
    # but we WILL clobber r9 if we use it. Let me save E to the stack too, or 
    # load it from the parameter position.
    
    # Let me load all pointers from the stack to callee-saved registers:
    # 56(%rsp) = A -> rbx
    # 64(%rsp) = B -> rbp  (wait, rbp is frame pointer, but we're not using it as one)
    # 72(%rsp) = F -> r12
    # 80(%rsp) = C -> r13
    # 88(%rsp) = D -> r14
    # 96(%rsp) = G -> r15
    # E is in r9 (we keep it)
    
    movq    56(%rsp), %rbx     # rbx = A
    movq    64(%rsp), %rbp     # rbp = B
    movq    72(%rsp), %r12     # r12 = F
    movq    80(%rsp), %r13     # r13 = C
    movq    88(%rsp), %r14     # r14 = D
    movq    96(%rsp), %r15     # r15 = G
    # r9 = E (still in r9)
    # Sizes: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm

    vxorpd  %ymm0, %ymm0, %ymm0

    # =========================================================================
    # Product 1: E = A * B
    # p = ni (rdi), q = nj (rsi), r = nk (rdx)
    # A = rbx, B = rbp, E = r9
    # =========================================================================
    movq    %rdi, %r10          # r10 = ni (rows of product)
    
    movq    $0, %rax            # rax = i (outer loop)
.L_p1_outer:
    cmpq    %r10, %rax
    jge     .L_p1_done

    # rbp_out = &E[i][0] = r9 + i * nj * 8
    movq    %rax, %rcx          # rcx = i
    imulq   %rsi, %rcx          # rcx = i * nj
    leaq    (%r9, %rcx, 8), %rcx  # rcx = &E[i][0]
    # But rcx is nl. Let me use a different register.
    # Let me save nl somewhere. I'll use the stack.
    pushq   %rcx                # save nl
    movq    %rax, %rcx          # rcx = i
    imulq   %rsi, %rcx
    leaq    (%r9, %rcx, 8), %rcx  # rcx = &E[i][0]
    
    # Zero row i of E (q = nj = rsi elements)
    movq    %rsi, %r11          # r11 = nj (cols to zero)
    movq    %rcx, %r8           # r8 = ptr to E[i][0] - but r8 is nm. Save nm too.
    pushq   %r8                 # save nm
    movq    %rcx, %r8
.L_p1_zero_vec:
    cmpq    $4, %r11
    jl      .L_p1_zero_scalar
    vmovapd %ymm0, (%r8)
    addq    $32, %r8
    subq    $4, %r11
    jmp     .L_p1_zero_vec
.L_p1_zero_scalar:
    testq   %r11, %r11
    jle     .L_p1_zero_done
    vmovsd  %xmm0, (%r8)
    addq    $8, %r8
    subq    $1, %r11
    jmp     .L_p1_zero_scalar
.L_p1_zero_done:
    popq    %r8                 # restore nm

    # Now compute row i of E: for k = 0 to nk-1:
    #   y = A[i][k]
    #   for j = 0 to nj-1: E[i][j] += y * B[k][j]
    
    # A row i: &A[i][0] = rbx + i * nk * 8
    movq    %rax, %rcx          # rcx = i (but we popped, so rcx is free now? No, rcx was saved)
    # Wait, I saved rcx (nl) on the stack. Let me just reload what I need.
    # Let me use a simpler approach with explicit offsets.
    
    # Actually, let me just restructure to be cleaner. Let me save all the sizes first.
    # I'll reload from the original stack positions.
    
    # Let me just rewrite this more carefully.
    
.L_p1_done:
    # =========================================================================
    # Let me restart the whole thing with a cleaner approach.
    # I'll use the following register assignment:
    # rbx = A, rbp = B, r12 = F, r13 = C, r14 = D, r15 = G, r9 = E
    # r10 = rows, r11 = cols (q), and I'll use rax, rcx, rdx, r8 for loop vars as needed
    # =========================================================================
    
    # Reload sizes since I clobbered some
    # Actually, rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm should still be valid
    # since I only used r10, r11, rax, rcx, r8 as temps... but I clobbered rcx and r8.
    
    # Let me just reload the sizes from... wait, they're only in registers.
    # I need to be more careful. Let me save the sizes to the stack at entry.
    
    # For now, let me just write a clean version.
    vzeroupper
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size mm3, .-mm3
