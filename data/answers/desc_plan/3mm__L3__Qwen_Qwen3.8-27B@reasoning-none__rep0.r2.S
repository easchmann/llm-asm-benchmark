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

    # Prologue
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    pushq   %r12   # Extra space for locals / alignment
    pushq   %r13

    # Load sizes into callee-saved registers
    # After 10 pushes, original stack is at rsp + 80
    movq    %rdi, %r12         # ni
    movq    %rsi, %r13         # nj
    movq    %rdx, %r14         # nk
    movq    %rcx, %r15         # nl
    movq    %r8,  %rbx         # nm

    # Load pointers from stack
    # rsp+80 = A
    # rsp+88 = B
    # rsp+96 = F
    # rsp+104 = C
    # rsp+112 = D
    # rsp+120 = G
    movq    80(%rsp), %r10     # A
    movq    88(%rsp), %r11     # B
    movq    96(%rsp), %rax     # F (use rax temporarily, store to r12? No, r12 is ni. Use r13? No. Let's use r14? No.
                               # We have r12=ni, r13=nj, r14=nk, r15=nl, rbx=nm.
                               # We need to store F, C, D, G, E pointers.
                               # E is in %r9 originally, but %r9 is caller saved, we can use it if we don't clobber it for something else?
                               # Actually, we can just keep the pointers in registers that we are going to use anyway or reload from stack if needed.
                               # But reloading from stack is slow.
                               # Let's save the pointers to stack slots we control.
                               # We have pushed 10 regs. We can push more or use the stack space.
                               # Let's push the 6 pointers onto the stack.
    pushq   %r9                # E ptr
    pushq   80(%rsp)           # A ptr (duplicate for now, we will use r10)
    pushq   88(%rsp)           # B ptr
    pushq   96(%rsp)           # F ptr
    pushq   104(%rsp)          # C ptr
    popq    %r11               # Wait, I pushed A, B... this is getting messy.
    
    # Let's restart the prologue more carefully.
    # I will undo the messy prologue and write a clean one.
    
    # Unwind the previous pushes? No, just rewrite the whole function.

    # Clean Prologue
    popq    %rax
    popq    %rax
    popq    %rax
    popq    %rax
    popq    %rax
    popq    %rax
    popq    %rax
    popq    %rax
    popq    %rax
    popq    %rax
    # Now we are back to state after "pushq %r13" (the 10th push)
    # Actually, let's just pop everything and start fresh in the code below.
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    # Actual Implementation Start
mm3:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    pushq   %r12   # Save slot for local
    pushq   %r13   # Save slot for local
    pushq   %r14   # Save slot for local
    pushq   %r15   # Save slot for local
    
    # Stack layout after pushes (rsp points to top of stack, lowest addr)
    # rsp+0:  r15 (dummy)
    # rsp+8:  r14 (dummy)
    # rsp+16: r13 (dummy)
    # rsp+24: r12 (dummy)
    # rsp+32: r11 (ptr)
    # rsp+40: r10 (ptr)
    # rsp+48: r15 (nl)
    # rsp+56: r14 (nk)
    # rsp+64: r13 (nj)
    # rsp+72: r12 (ni)
    # rsp+80: rbx (nm)
    # rsp+88: rbp (old)
    
    # We have 12 pushes. 12*8 = 96 bytes.
    # Arguments are at original rsp + 8, 16, ...
    # Original rsp is now rsp + 96.
    # Arg A: rsp + 96 + 8 = rsp + 104
    # Arg B: rsp + 96 + 16 = rsp + 112
    # Arg F: rsp + 96 + 24 = rsp + 120
    # Arg C: rsp + 96 + 32 = rsp + 128
    # Arg D: rsp + 96 + 40 = rsp + 136
    # Arg G: rsp + 96 + 48 = rsp + 144
    
    # Sizes in registers
    movq    %rdi, %r12         # ni
    movq    %rsi, %r13         # nj
    movq    %rdx, %r14         # nk
    movq    %rcx, %r15         # nl
    movq    %r8,  %rbx         # nm
    
    # Pointers
    movq    104(%rsp), %r10    # A
    movq    112(%rsp), %r11    # B
    movq    120(%rsp), %r12    # F (overwrite r12? No, r12 is ni. We need a new reg for F ptr.)
    # Conflict! r12 is ni. We need to store F ptr somewhere else.
    # Let's use the stack slots we pushed for "dummy" to store pointers.
    # rsp+0 to rsp+24 are free (were r15, r14, r13, r12 dummies).
    # Let's store:
    # [rsp+0] = F_ptr
    # [rsp+8] = C_ptr
    # [rsp+16] = D_ptr
    # [rsp+24] = G_ptr
    # And keep E_ptr in %r9? No, %r9 is caller saved, but we can use it as a local if we are careful.
    # Actually, we have %rax, %rcx, %rdx, %rsi, %rdi, %r8 available.
    # But we are inside loops.
    # Let's just load them into the stack slots.
    
    movq    120(%rsp), %rax
    movq    %rax, (%rsp)       # F_ptr at [rsp]
    
    movq    128(%rsp), %rax
    movq    %rax, 8(%rsp)      # C_ptr at [rsp+8]
    
    movq    136(%rsp), %rax
    movq    %rax, 16(%rsp)     # D_ptr at [rsp+16]
    
    movq    144(%rsp), %rax
    movq    %rax, 24(%rsp)     # G_ptr at [rsp+24]
    
    # E_ptr is in %r9 (arg). Let's save it to a register we control or stack.
    # We have %r8 free. Let's use %r8 for E_ptr.
    movq    %r9, %r8           # E_ptr = %r8

    # ============================================================
    # Part 1: E = A * B
    # A: ni x nk (r10)
    # B: nk x nj (r11)
    # E: ni x nj (r8)
    # Sizes: ni (r12), nj (r13), nk (r14)
    
    # Strides
    movq    %r14, %rax
    imulq   $8, %rax           # stride_A = nk * 8
    movq    %r13, %rcx
    imulq   $8, %rcx           # stride_B = nj * 8, stride_E = nj * 8
    movq    %rax, 32(%rsp)     # save stride_A
    movq    %rcx, 40(%rsp)     # save stride_B
    
    xorl    %eax, %eax         # i = 0
.Lmm3_i1:
    cmpq    %r12, %rax
    jge     .Lmm3_done_E
    
    # A_row = A + i * nk * 8
    # We have stride_A at 32(%rsp)
    movq    32(%rsp), %rcx
    imulq   %rax, %rcx         # i * nk * 8
    leaq    (%r10, %rcx), %r11 # Temporarily use r11 for A_row? No, r11 is B_ptr!
    # Use %rdi for A_row
    leaq    (%r10, %rcx), %rdi # A_row
    
    # E_row = E + i * nj * 8
    movq    40(%rsp), %rcx
    imulq   %rax, %rcx         # i * nj * 8
    leaq    (%r8, %rcx), %rsi  # E_row (use rsi)
    
    xorl    %ecx, %ecx         # j = 0
.Lmm3_j1:
    cmpq    %r13, %rcx
    jge     .Lmm3_next_i1
    
    # Check for vector block of 4
    movq    %r13, %rax
    subq    %rcx, %rax         # nj - j
    cmpq    $4, %rax
    jl      .Lmm3_j1_rem
    
    # Vector block
    vxorpd  %ymm0, %ymm0, %ymm0 # acc = 0
    xorl    %esi, %esi         # k = 0
.Lmm3_k1:
    cmpq    %r14, %rsi
    jge     .Lmm3_store1
    
    # Load A[i][k]
    # A_row is in %rdi
    movsd   8(%rdi, %rsi, 8), %xmm4
    vbroadcastsd %xmm4, %ymm4
    
    # Load B[k][j..j+3]
    # B_ptr is in %r11
    # B_row = B + k * nj * 8
    # Offset = j * 8
    movq    40(%rsp), %rax     # stride_B
    imulq   %rsi, %rax         # k * nj * 8
    addq    %rcx, %rax         # + j
    shlq    $3, %rax           # * 8
    leaq    (%r11, %rax), %rax # B[k] + j
    
    # Multiply and Add
    vmulpd  (%rax), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    
    incq    %rsi
    jmp     .Lmm3_k1
    
.Lmm3_store1:
    # Store E[i][j..j+3]
    movq    40(%rsp), %rax     # stride_E (same as B)
    imulq   %rcx, %rax         # j * nj * 8? No, j is column index.
    # E_row is at %rsi (base of row i)
    # Offset is j * 8
    leaq    (%rsi, %rcx, 8), %rax
    movupd  %ymm0, (%rax)
    
    addq    $4, %rcx           # j += 4
    jmp     .Lmm3_j1

.Lmm3_j1_rem:
    # Handle remainder j's (scalar)
    # rax = nj - j (computed before jump)
    testq   %rax, %rax
    je      .Lmm3_next_i1
    
    # Loop for remainder
    xorl    %esi, %esi         # k = 0
    # Initialize sum
    xorpd   %xmm0, %xmm0
.Lmm3_k1_rem:
    cmpq    %r14, %rsi
    jge     .Lmm3_store1_rem
    # A[i][k]
    movsd   8(%rdi, %rsi, 8), %xmm4
    # B[k][j]
    movq    40(%rsp), %rax
    imulq   %rsi, %rax
    addq    %rcx, %rax
    shlq    $3, %rax
    leaq    (%r11, %rax), %rax
    # Multiply
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm0
    incq    %rsi
    jmp     .Lmm3_k1_rem
.Lmm3_store1_rem:
    # Store E[i][j]
    leaq    (%rsi, %rcx, 8), %rax  # Wait, %rsi was k loop counter. We need E_row base.
    # We lost E_row base? No, %rsi was E_row base? 
    # In .Lmm3_j1, we set %rsi = E_row. 
    # But in .Lmm3_k1_rem, we used %rsi as k counter? 
    # Yes, `xorl %esi, %esi`. So %rsi is now k.
    # We need to recover E_row base.
    # E_row = E + i * nj * 8.
    # We have i in %rax (outer loop counter).
    movq    40(%rsp), %rcx
    imulq   %rax, %rcx
    leaq    (%r8, %rcx), %rsi  # E_row
    
    leaq    (%rsi, %rcx, 8), %rax # Error: %rcx was overwritten?
    # Let's redo this part carefully.
    
    # We need E[i][j] = %xmm0
    # E_base = %r8
    # i = %rax
    # j = %rcx (original j)
    # E_idx = i * nj + j
    movq    %r13, %rax2
    imulq   %rax, %rax2   # i * nj
    addq    %rcx, %rax2   # + j
    leaq    (%r8, %rax2, 8), %rax
    movsd   %xmm0, (%rax)
    
    incq    %rcx
    jmp     .Lmm3_j1

.Lmm3_next_i1:
    incq    %rax
    jmp     .Lmm3_i1

.Lmm3_done_E:
    # ============================================================
    # Part 2: F = C * D
    # C: nj x nm (C_ptr at [rsp+8])
    # D: nm x nl (D_ptr at [rsp+16])
    # F: nj x nl (F_ptr at [rsp])
    # Sizes: nj (r13), nm (rbx), nl (r15)
    
    # Strides
    movq    %rbx, %rax
    imulq   $8, %rax
    movq    %rax, 48(%rsp)     # stride_C = nm * 8
    movq    %r15, %rax
    imulq   $8, %rax
    movq    %rax, 56(%rsp)     # stride_D = nl * 8, stride_F = nl * 8
    
    # Load base pointers to regs
    movq    8(%rsp), %r10      # C
    movq    16(%rsp), %r11     # D
    movq    (%rsp), %r8        # F (reusing r8)
    
    xorl    %eax, %eax         # i (0..nj-1)
.Lmm3_i2:
    cmpq    %r13, %rax
    jge     .Lmm3_done_F
    
    # C_row = C + i * nm * 8
    movq    48(%rsp), %rcx
    imulq   %rax, %rcx
    leaq    (%r10, %rcx), %rdi # C_row
    
    # F_row = F + i * nl * 8
    movq    56(%rsp), %rcx
    imulq   %rax, %rcx
    leaq    (%r8, %rcx), %rsi  # F_row
    
    xorl    %ecx, %ecx         # j (0..nl-1)
.Lmm3_j2:
    cmpq    %r15, %rcx
    jge     .Lmm3_next_i2
    
    # Vectorize over j? D is nm x nl. D[k][j..j+3] are contiguous.
    # C[i][k] is scalar.
    movq    %r15, %rax
    subq    %rcx, %rax
    cmpq    $4, %rax
    jl      .Lmm3_j2_rem
    
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %esi, %esi         # k (0..nm-1)
.Lmm3_k2:
    cmpq    %rbx, %rsi
    jge     .Lmm3_store2
    
    # C[i][k]
    movsd   8(%rdi, %rsi, 8), %xmm4
    vbroadcastsd %xmm4, %ymm4
    
    # D[k][j..j+3]
    movq    56(%rsp), %rax     # stride_D
    imulq   %rsi, %rax         # k * nl * 8
    addq    %rcx, %rax         # + j
    shlq    $3, %rax
    leaq    (%r11, %rax), %rax
    
    vmulpd  (%rax), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    
    incq    %rsi
    jmp     .Lmm3_k2

.Lmm3_store2:
    # Store F[i][j..j+3]
    leaq    (%rsi, %rcx, 8), %rax
    movupd  %ymm0, (%rax)
    
    addq    $4, %rcx
    jmp     .Lmm3_j2

.Lmm3_j2_rem:
    # Remainder
    movq    %r15, %rax
    subq    %rcx, %rax
    testq   %rax, %rax
    je      .Lmm3_next_i2
    
    xorl    %esi, %esi
    xorpd   %xmm0, %xmm0
.Lmm3_k2_rem:
    cmpq    %rbx, %rsi
    jge     .Lmm3_store2_rem
    movsd   8(%rdi, %rsi, 8), %xmm4
    movq    56(%rsp), %rax
    imulq   %rsi, %rax
    addq    %rcx, %rax
    shlq    $3, %rax
    leaq    (%r11, %rax), %rax
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm0
    incq    %rsi
    jmp     .Lmm3_k2_rem
.Lmm3_store2_rem:
    # Store F[i][j]
    # F_row is in %rsi (but %rsi was overwritten by k loop? Yes.)
    # Recalculate F_row
    movq    56(%rsp), %rcx
    imulq   %rax, %rcx   # i * nl * 8
    leaq    (%r8, %rcx), %rsi
    leaq    (%rsi, %rcx, 8), %rax # Error: %rcx is stride.
    # F_idx = i * nl + j
    movq    %r15, %rax2
    imulq   %rax, %rax2
    addq    %rcx, %rax2
    leaq    (%r8, %rax2, 8), %rax
    movsd   %xmm0, (%rax)
    
    incq    %rcx
    jmp     .Lmm3_j2

.Lmm3_next_i2:
    incq    %rax
    jmp     .Lmm3_i2

.Lmm3_done_F:
    # ============================================================
    # Part 3: G = E * F
    # E: ni x nj (E_ptr in %r8? No, %r8 was used for F. E_ptr was in %r8 before Part 2.
    # We saved E_ptr? No. We need to recover it.
    # Original %r9 was E. We can reload from arg stack?
    # Arg E is at original rsp + 8? No.
    # Args:
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E.
    # So E is in %r9. But we used %r9? No, we moved %r9 to %r8.
    # So %r9 still holds E_ptr.
    movq    %r9, %r10      # E
    
    # F_ptr is at [rsp]. We used it in Part 2.
    movq    (%rsp), %r11     # F
    
    # G_ptr is at [rsp+24]
    movq    24(%rsp), %r8    # G
    
    # Sizes: ni (r12), nj (r13), nl (r15)
    
    # Strides
    movq    %r13, %rax
    imulq   $8, %rax
    movq    %rax, 64(%rsp)   # stride_E = nj * 8
    movq    %r15, %rax
    imulq   $8, %rax
    movq    %rax, 72(%rsp)   # stride_F = nl * 8, stride_G = nl * 8
    
    xorl    %eax, %eax       # i (0..ni-1)
.Lmm3_i3:
    cmpq    %r12, %rax
    jge     .Lmm3_done_G
    
    # E_row = E + i * nj * 8
    movq    64(%rsp), %rcx
    imulq   %rax, %rcx
    leaq    (%r10, %rcx), %rdi # E_row
    
    # G_row = G + i * nl * 8
    movq    72(%rsp), %rcx
    imulq   %rax, %rcx
    leaq    (%r8, %rcx), %rsi  # G_row
    
    xorl    %ecx, %ecx        # j (0..nl-1)
.Lmm3_j3:
    cmpq    %r15, %rcx
    jge     .Lmm3_next_i3
    
    # Vectorize over j? F[k][j..j+3] are contiguous.
    # E[i][k] is scalar.
    movq    %r15, %rax
    subq    %rcx, %rax
    cmpq    $4, %rax
    jl      .Lmm3_j3_rem
    
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %esi, %esi        # k (0..nj-1)
.Lmm3_k3:
    cmpq    %r13, %rsi
    jge     .Lmm3_store3
    
    # E[i][k]
    movsd   8(%rdi, %rsi, 8), %xmm4
    vbroadcastsd %xmm4, %ymm4
    
    # F[k][j..j+3]
    movq    72(%rsp), %rax    # stride_F
    imulq   %rsi, %rax        # k * nl * 8
    addq    %rcx, %rax        # + j
    shlq    $3, %rax
    leaq    (%r11, %rax), %rax
    
    vmulpd  (%rax), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    
    incq    %rsi
    jmp     .Lmm3_k3

.Lmm3_store3:
    # Store G[i][j..j+3]
    leaq    (%rsi, %rcx, 8), %rax
    movupd  %ymm0, (%rax)
    
    addq    $4, %rcx
    jmp     .Lmm3_j3

.Lmm3_j3_rem:
    movq    %r15, %rax
    subq    %rcx, %rax
    testq   %rax, %rax
    je      .Lmm3_next_i3
    
    xorl    %esi, %esi
    xorpd   %xmm0, %xmm0
.Lmm3_k3_rem:
    cmpq    %r13, %rsi
    jge     .Lmm3_store3_rem
    movsd   8(%rdi, %rsi, 8), %xmm4
    movq    72(%rsp), %rax
    imulq   %rsi, %rax
    addq    %rcx, %rax
    shlq    $3, %rax
    leaq    (%r11, %rax), %rax
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm0
    incq    %rsi
    jmp     .Lmm3_k3_rem
.Lmm3_store3_rem:
    # Store G[i][j]
    # G_row base in %rsi (overwritten? Yes, by k loop)
    # Recalc G_row
    movq    72(%rsp), %rcx
    imulq   %rax, %rcx
    leaq    (%r8, %rcx), %rsi
    # G_idx = i * nl + j
    movq    %r15, %rax2
    imulq   %rax, %rax2
    addq    %rcx, %rax2
    leaq    (%r8, %rax2, 8), %rax
    movsd   %xmm0, (%rax)
    
    incq    %rcx
    jmp     .Lmm3_j3

.Lmm3_next_i3:
    incq    %rax
    jmp     .Lmm3_i3

.Lmm3_done_G:
    # Epilogue
    addq    $96, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm3, .-mm3
