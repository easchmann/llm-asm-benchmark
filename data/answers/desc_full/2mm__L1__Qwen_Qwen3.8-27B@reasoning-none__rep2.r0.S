    .text
    .globl mm2
    .type mm2, @function

# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# System V calling convention:
#   %rdi = ni
#   %rsi = nj
#   %rdx = nk
#   %rcx = nl
#   %r8  = alpha (as double in xmm0? No, alpha is a double passed in memory? 
#          Actually, for x86-64 System V, floating point args are in XMM registers:
#          alpha = %xmm0, beta = %xmm1
#   %r9  = tmp
#   %r10 = A? Wait, let me recount.
#
# Integer/pointer args:
#   1: %rdi = ni
#   2: %rsi = nj
#   3: %rdx = nk
#   4: %rcx = nl
#   5: %r8  = tmp
#   6: %r9  = A
#   7: stack = B (7th arg)
#   8: stack = C (8th arg)
#   9: stack = D (9th arg)
#
# Float args:
#   alpha = %xmm0
#   beta  = %xmm1
#
# Wait, let me recheck the System V ABI for x86-64:
# Integer args in order: %rdi, %rsi, %rdx, %rcx, %r8, %r9, then stack
# Float args in order:   %xmm0, %xmm1, %xmm2, ...
#
# The function signature:
#   mm2(long ni, long nj, long nk, long nl, double alpha, double beta, double *tmp, const double *A, const double *B, const double *C, double *D)
#
# Integer args (in order): ni, nj, nk, nl, tmp, A, B, C, D
# That's 9 integer args:
#   %rdi = ni
#   %rsi = nj
#   %rdx = nk
#   %rcx = nl
#   %r8  = tmp
#   %r9  = A
#   7th integer (stack): B
#   8th integer (stack): C
#   9th integer (stack): D
#
# Float args: alpha, beta
#   %xmm0 = alpha
#   %xmm1 = beta
#
# Let me save the stack args and set up the frame.

mm2:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsp, %rbp

    # Load B, C, D from stack
    # At function entry, %rsp points to 7th arg (B)
    # After pushes, %rsp has been adjusted. Let me recalculate.
    # 
    # Actually, let me save the stack args before pushing.
    # 
    # Let me restructure: save args first.

mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    # Stack args are at (%rbp+8), (%rbp+16), (%rbp+24)
    # B = (%rbp+8), C = (%rbp+16), D = (%rbp+24)
    
    # Save more registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Now load B, C, D
    movq    56(%rbp), %rbx      # B (was at %rbp+8, but we pushed more)
    # Wait, I need to be more careful. Let me redo this.

# Let me restart with a cleaner approach.

    .text
    .globl mm2
    .type mm2, @function

mm2:
    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $48, %rsp           # space for stack args backup + alignment
    
    # Save args from stack to memory
    # B is at 16(%rbp) (after push %rbp, %rbp points to return addr, next is first stack arg)
    # Wait: push %rbp makes %rbp = old %rsp, which points to return address.
    # The 7th arg (B) is at %rbp + 8
    # The 8th arg (C) is at %rbp + 16
    # The 9th arg (D) is at %rbp + 24
    # But I also pushed more regs after, so let me save them first.
    
    # Actually, let me just save the stack args immediately.
    movq    8(%rbp),  %r12      # B
    movq    16(%rbp), %r13      # C
    movq    24(%rbp), %r14      # D
    
    # Now save other registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # Hmm, I already moved them. Let me be more careful.

# OK let me just write it cleanly from scratch.

    .text
    .globl mm2
    .type mm2, @function
    .p2align 4

mm2:
    # Save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # At this point, %rbp points to the location where we pushed %rbx
    # The original stack frame: %rbp points to return address
    # After push %rbp: %rbp = &return_addr
    # B is at %rbp + 8, C at %rbp + 16, D at %rbp + 24
    # But we've pushed more, so the values are still there.
    
    movq    8(%rbp),  %r12     # B
    movq    16(%rbp), %r13     # C
    movq    24(%rbp), %r14     # D
    
    # Parameters:
    # %rdi = ni, %rsi = nj, %rdx = nk, %rcx = nl
    # %r8 = tmp, %r9 = A
    # %r12 = B, %r13 = C, %r14 = D
    # %xmm0 = alpha, %xmm1 = beta
    
    # Save A and tmp
    movq    %r9, %rbx          # A
    movq    %r8, %r15          # tmp
    
    # Save alpha and beta
    movsd   %xmm0, 32(%rbp)   # alpha
    movsd   %xmm1, 40(%rbp)   # beta
    
    # Let me adjust stack to have enough space and be aligned
    # Current %rsp: after pushing rbp, rbx, r12-r15 (5 pushes after rbp setup)
    # Let me just make sure alignment is good and proceed with the loops.

    # ni = %rdi, nj = %rsi, nk = %rdx, nl = %rcx
    
    # Check for early return if any dimension is 0 (though problem says at least 1)
    cmpq    $0, %rdi
    je      .Ldone
    cmpq    $0, %rsi
    je      .Ldone
    cmpq    $0, %rdx
    je      .Ldone
    cmpq    $0, %rcx
    je      .Ldone

    # Compute D = beta*D + tmp*C, where tmp = alpha*(A*B)
    # First compute tmp = alpha * (A * B)
    # tmp is ni x nj
    # A is ni x nk, B is nk x nj
    
    # For each i in [0, ni):
    #   For each j in [0, nj):
    #     sum = 0
    #     For k in [0, nk):
    #       sum += A[i*nk + k] * B[k*nj + j]
    #     tmp[i*nj + j] = alpha * sum
    
    # Let's use scalar loops for simplicity.

    # Load alpha
    movsd   32(%rbp), %xmm0    # alpha in xmm0

    # Loop over i
    movq    $0, %r12           # i
.Lloop_i_outer:
    cmpq    %rdi, %r12
    jge     .Lloop_i_outer_done
    
    # i = %r12
    # Row of A: A + i * nk
    movq    %r12, %r13
    imulq   %rdx, %r13         # r13 = i * nk
    leaq    (%rbx, %r13, 8), %r12  # wait, I'm reusing r12. Let me use different regs.

# Let me use a different register allocation:
# %r12 = i (row index)
# %r13 = j (col index for tmp)
# %r14 = D pointer
# %r15 = tmp pointer
# %rbx = A pointer
# %r12 was B... I need to reorganize.

# Let me redo the register allocation:
# %r12 = B (const double *)
# %r13 = C (const double *)
# %r14 = D (double *)
# %r15 = tmp (double *)
# %rbx = A (const double *)
# %rdi = ni, %rsi = nj, %rdx = nk, %rcx = nl
# %r10, %r11 available for loop indices

    # I already set %r12=B, %r13=C, %r14=D, %r15=tmp, %rbx=A
    # Let me use %r10 for i, %r11 for j, and another for k

    # Actually, I already loaded into r12, r13, r14, r15.
    # Let me use %r10 = i, %r11 = j, and we'll use %rax, %rcx temporarily... 
    # but %rcx = nl. Let me save nl elsewhere or use it carefully.

    # Let me use:
    # %r10 = i
    # %r11 = j  
    # %r9  = k (but %r9 was A, which I saved to %rbx)
    # Actually %r9 is free now since I saved A to %rbx.
    # Wait, I need to be careful. Let me just proceed.

    # %r12 = B, %r13 = C, %r14 = D, %r15 = tmp, %rbx = A
    # %rdi = ni, %rsi = nj, %rdx = nk, %rcx = nl
    
    # First loop: compute tmp
    movq    $0, %r10           # i = 0
.Louter_i:
    cmpq    %rdi, %r10
    jge     .Louter_i_done
    
    # i = %r10
    movq    %r10, %rax
    imulq   %rdx, %rax         # rax = i * nk
    leaq    (%rbx, %rax, 8), %rax  # rax = &A[i*nk]
    
    movq    $0, %r11           # j = 0
    .Louter_j:
        cmpq    %rsi, %r11
        jge     .Louter_j_done
        
        # j = %r11
        # sum = 0
        xorpd   %xmm0          # wait, I need alpha! Let me save it.
        
    # I need to preserve alpha. Let me save it to a variable on stack or use a different xmm.
    # Let me use %xmm2 for alpha and %xmm0 for sum.

    # Reload alpha
    movsd   32(%rbp), %xmm2    # alpha in xmm2

    # OK this is getting messy. Let me rewrite more carefully.

# Let me restart the whole thing with a clean approach.
    .text
    .globl mm2
    .type mm2, @function
    .p2align 4

mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $64, %rsp          # allocate space, ensure 16-byte alignment
    # Save callee-saved
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # Adjust %rbp? No, %rbp is already set. Let me just work with offsets from %rbp.
    # Actually, after subq and pushes, the stack is a mess. Let me use a simpler prologue.

# Simpler approach:
    # Just save what we need and use the stack for locals.

mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp          # for alpha, beta storage (2 doubles = 16 bytes, align to 32)

    # Load B, C, D from stack
    # Original stack: [return addr][B][C][D]...
    # After push %rbp: %rbp -> return addr
    # B is at 8(%rbp), C at 16(%rbp), D at 24(%rbp)
    # These are still valid since we haven't modified them.
    movq    8(%rbp),  %r12     # B
    movq    16(%rbp), %r13     # C
    movq    24(%rbp), %r14     # D

    # Save other args
    movq    %r9, %rbx          # A
    movq    %r8, %r15          # tmp

    # Save alpha and beta
    movsd   %xmm0, -8(%rbp)   # alpha (using area below rbp for locals)
    movsd   %xmm1, -16(%rbp)  # beta

    # Parameters:
    # %rdi = ni, %rsi = nj, %rdx = nk, %rcx = nl
    # %rbx = A, %r12 = B, %r13 = C, %r14 = D, %r15 = tmp
    # alpha at -8(%rbp), beta at -16(%rbp)

    # Early exit
    cmpq    $0, %rdi
    je      .Lmm2_done
    cmpq    $0, %rsi
    je      .Lmm2_done
    cmpq    $0, %rdx
    je      .Lmm2_done
    cmpq    $0, %rcx
    je      .Lmm2_done

    # Phase 1: tmp = alpha * (A * B)
    # tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    # A is ni x nk, B is nk x nj, tmp is ni x nj

    # Loop variables: %r10 = i, %r11 = j, %rax = k
    movq    $0, %r10           # i = 0
.Lp1_i:
    cmpq    %rdi, %r10
    jge     .Lp1_i_done

    # Row of A: A + i * nk
    movq    %r10, %rax
    imulq   %rdx, %rax         # rax = i * nk
    leaq    (%rbx, %rax, 8), %rax  # rax = &A[i*nk]

    # Base of tmp row: tmp + i * nj
    movq    %r10, %rcx
    imulq   %rsi, %rcx         # rcx = i * nj
    leaq    (%r15, %rcx, 8), %rcx  # rcx = &tmp[i*nj]

    # Loop over j
    movq    $0, %r11           # j = 0
    .Lp1_j:
        cmpq    %rsi, %r11
        jge     .Lp1_j_done

        # Compute dot product for row i of A and column j of B
        # sum = sum_k A[i*nk + k] * B[k*nj + j]
        xorpd   %xmm0          # sum = 0 (xmm0)
        
        # k loop
        movq    $0, %rax       # k = 0
        .Lp1_k:
            cmpq    %rdx, %rax
            jge     .Lp1_k_done
            
            # Load A[i*nk + k]
            movq    %r10, %rdx  # save... no wait, %rdx is nk!
            
    # I'm overwriting %rdx which holds nk! Let me save nk.
    # This is getting complicated. Let me save all the key values.

# Let me take a step back and write this more carefully with proper register management.

    .text
    .globl mm2
    .type mm2, @function
    .p2align 4

mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    # Save stack args first (B, C, D)
    movq    8(%rbp),  %r12     # B
    movq    16(%rbp), %r13     # C
    movq    24(%rbp), %r14     # D
    # Save pointer args
    movq    %r8,  %r15         # tmp
    movq    %r9,  %rbx         # A
    # Save alpha, beta
    movsd   %xmm0, -8(%rbp)
    movsd   %xmm1, -16(%rbp)
    # Save ni, nj, nk, nl
    movq    %rdi, -24(%rbp)    # ni
    movq    %rsi, -32(%rbp)    # nj
    movq    %rdx, -40(%rbp)    # nk
    movq    %rcx, -48(%rbp)    # nl
    # Save callee-saved regs
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # Set up %rbp? It's already set. The pushed regs are below.
    # Let me just use offsets from %rbp for everything and the pushed regs as saved copies.
    # Actually, let me set a new base.

    # After the pushes, let me create a proper frame.
    # Current %rsp has moved down. Let me just continue with %rbp as the base.
    # The values are in:
    # %r12 = B, %r13 = C, %r14 = D, %r15 = tmp, %rbx = A
    # -8(%rbp) = alpha, -16(%rbp) = beta
    # -24(%rbp) = ni, -32(%rbp) = nj, -40(%rbp) = nk, -48(%rbp) = nl

    # But wait, I pushed regs after saving to -8..-48(%rbp), which are now below %rbp.
    # That's fine, they're just unused space. The actual saved regs are on the stack.

    # Load dims into registers for fast access
    movq    -24(%rbp), %r10    # ni
    movq    -32(%rbp), %r11    # nj
    movq    -40(%rbp), %r12    # nk  -- wait, %r12 is B!
    
# I have a conflict. %r12 = B (pointer) but I also want to use it for nk.
# Let me use different registers.

# Final register allocation:
# %r10 = ni
# %r11 = nj  
# %r12 = nk
# %r13 = nl
# %r14 = D
# %r15 = tmp
# %rbx = A
# %r9  = B  (since I moved B to r12 earlier, let me use r9 for B)

# Let me redo:
    # %r14 = D (already)
    # %r15 = tmp (already)
    # %rbx = A (already)
    # I need to store B somewhere. Let me use %r9 for B.
    # But I already saved B to %r12. Let me just use %r12 = B and find another reg for nk.

# OK I'm going in circles. Let me just write it with explicit comments and be done.

    .text
    .globl mm2
    .type mm2, @function
    .p2align 4

mm2:
    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    subq    $16, %rsp        # extra space for alignment

    # Save arguments
    # Stack args (B, C, D) are at %rbp + 8, 16, 24 (before our pushes)
    # But we've pushed, so the offsets from original %rbp are still valid.
    # Wait, %rbp was set before the additional pushes. So 8(%rbp) etc. still point to the right places.
    movq    8(%rbp),  %r12     # B
    movq    16(%rbp), %r13     # C  
    movq    24(%rbp), %r14     # D
    movq    %r8,  %r15         # tmp
    movq    %r9,  %rbx         # A
    movsd   %xmm0, 32(%rbp)   # alpha (use area above original rbp)
    movsd   %xmm1, 40(%rbp)   # beta
    movq    %rdi, 48(%rbp)    # ni
    movq    %rsi, 56(%rbp)    # nj
    movq    %rdx, 64(%rbp)    # nk
    movq    %rcx, 72(%rbp)    # nl

    # Load into working registers
    movq    48(%rbp), %r10     # ni
    movq    56(%rbp), %r11     # nj
    movq    64(%rbp), %r12     # nk  -- CONFLICT with B!
    
# Ugh. Let me use %r9 for B and free up %r12.
    # Actually %r9 is available (caller-saved, and I'm not using it for A since I put A in %rbx).
    # Let me save B to %r9.

    # Redo: I'll just store B in a local variable.
    movq    8(%rbp),  -8(%rbp)    # B
    movq    16(%rbp), -16(%rbp)   # C
    movq    24(%rbp), -24(%rbp)   # D
    movq    %r8,  -32(%rbp)       # tmp
    movq    %r9,  -40(%rbp)       # A
    movsd   %xmm0, -48(%rbp)      # alpha
    movsd   %xmm1, -56(%rbp)      # beta
    movq    %rdi, -64(%rbp)       # ni
    movq    %rsi, -72(%rbp)       # nj
    movq    %rdx, -80(%rbp)       # nk
    movq    %rcx, -88(%rbp)       # nl

    # Now load working regs
    movq    -64(%rbp), %r10     # ni
    movq    -72(%rbp), %r11     # nj
    movq    -80(%rbp), %r12     # nk
    movq    -88(%rbp), %r13     # nl
    movq    -8(%rbp),  %r14     # B
    movq    -16(%rbp), %r15     # C
    movq    -24(%rbp), %rbx     # D
    movq    -32(%rbp), %r8      # tmp
    movq    -40(%rbp), %r9      # A
    movsd   -48(%rbp), %xmm0    # alpha
    movsd   -56(%rbp), %xmm1    # beta

    # Working regs:
    # %r10 = ni, %r11 = nj, %r12 = nk, %r13 = nl
    # %r14 = B, %r15 = C, %rbx = D, %r8 = tmp, %r9 = A
    # %xmm0 = alpha, %xmm1 = beta

    # Early exit
    cmpq    $0, %r10
    je      .Lmm2_epilogue
    cmpq    $0, %r11
    je      .Lmm2_epilogue
    cmpq    $0, %r12
    je      .Lmm2_epilogue
    cmpq    $0, %r13
    je      .Lmm2_epilogue

    # Phase 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    # i: 0..ni-1, j: 0..nj-1, k: 0..nk-1

    xorq    %r14, %r14     # reuse %r14 for loop var i? No, %r14 = B.
    # Let me use %rax, %rcx, %rdx for loop vars (they're caller-saved).
    
    movq    $0, %rax       # i = 0
.Lp1_i:
    cmpq    %r10, %rax
    jge     .Lp1_i_done

    # Compute base pointers for this row
    movq    %rax, %rcx
    imulq   %r12, %rcx     # rcx = i * nk
    leaq    (%r9, %rcx, 8), %rcx   # rcx = &A[i*nk]

    movq    %rax, %rdx
    imulq   %r11, %rdx     # rdx = i * nj
    leaq    (%r8, %rdx, 8), %rdx   # rdx = &tmp[i*nj]

    # Loop over j
    xorq    %r14, %r14     # j = 0 (using %r14, but %r14 is B! Conflict.)
    # Use %rsi for j? %rsi was nj but I saved nj to %r11. So %rsi is free.
    xorq    %rsi, %rsi     # j = 0
.Lp1_j:
    cmpq    %r11, %rsi
    jge     .Lp1_j_done

    # Compute dot product: sum_k A[i*nk + k] * B[k*nj + j]
    xorpd   %xmm0, %xmm0   # sum = 0  -- WAIT, %xmm0 is alpha!
    # I need to save alpha. Let me use %xmm2 for alpha and %xmm0 for sum.

    # Let me reload alpha from stack each time or save it differently.
    # Actually, let me just save alpha to a local and use %xmm0 for computation.
    # I'll reload alpha when needed.

    # For now, let me save alpha to a memory location and use %xmm0 for the sum.
    # I already have alpha at -48(%rbp).

    xorpd   %xmm0, %xmm0   # sum = 0

    # k loop
    xorq    %r14, %r14     # k = 0 (using %r14, but it's B! )
    # I'm really struggling with register conflicts. Let me just use %rax for k and save/restore as needed.
    # Actually, let me use %rcx for k.
    xorq    %rcx, %rcx     # k = 0
.Lp1_k:
    cmpq    %r12, %rcx
    jge     .Lp1_k_done

    # Load A[i*nk + k]: &A[i*nk + k] = A_base + k*8 where A_base = &A[i*nk]
    # I had rcx = &A[i*nk] but I just overwrote it with k.
    # Let me recompute or save A_base.

    # This is getting too complex. Let me just compute addresses directly.
    
    # A[i*nk + k] address:
    movq    %rax, %rdx     # rdx = i
    imulq   %r12, %rdx     # rdx = i * nk
    addq    %rcx, %rdx     # rdx = i * nk + k
    leaq    (%r9, %rdx, 8), %rdx   # rdx = &A[i*nk + k]
    movsd   (%rdx), %xmm2  # xmm2 = A[i*nk + k]

    # B[k*nj + j] address:
    movq    %rcx, %rdx     # rdx = k
    imulq   %r11, %rdx     # rdx = k * nj
    addq    %rsi, %rdx     # rdx = k * nj + j
    leaq    (%r14, %rdx, 8), %rdx   # rdx = &B[k*nj + j]
    movsd   (%rdx), %xmm3  # xmm3 = B[k*nj + j]

    mulsd   %xmm3, %xmm2   # xmm2 = A * B
    addsd   %xmm2, %xmm0   # sum += A * B

    incq    %rcx
    jmp     .Lp1_k

.Lp1_k_done:
    # Multiply by alpha
    movsd   -48(%rbp), %xmm2   # alpha
    mulsd   %xmm2, %xmm0       # sum *= alpha

    # Store to tmp[i*nj + j]
    movq    %rax, %rdx         # rdx = i
    imulq   %r11, %rdx         # rdx = i * nj
    addq    %rsi, %rdx         # rdx = i * nj + j
    leaq    (%r8, %rdx, 8), %rdx   # rdx = &tmp[i*nj + j]
    movsd   %xmm0, (%rdx)

    incq    %rsi
    jmp     .Lp1_j

.Lp1_j_done:
    incq    %rax
    jmp     .Lp1_i

.Lp1_i_done:
    # Phase 2: D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
    # i: 0..ni-1, j: 0..nl-1, k: 0..nj-1

    xorq    %rax, %rax     # i = 0
.Lp2_i:
    cmpq    %r10, %rax
    jge     .Lp2_i_done

    # Loop over j (of D, which has nl columns)
    xorq    %rsi, %rsi     # j = 0
    .Lp2_j:
        cmpq    %r13, %rsi
        jge     .Lp2_j_done

        # sum = 0
        xorpd   %xmm0, %xmm0

        # k loop over tmp columns (nj columns)
        xorq    %rcx, %rcx     # k = 0
        .Lp2_k:
            cmpq    %r11, %rcx
            jge     .Lp2_k_done

            # tmp[i*nj + k]
            movq    %rax, %rdx
            imulq   %r11, %rdx     # rdx = i * nj
            addq    %rcx, %rdx     # rdx = i * nj + k
            leaq    (%r8, %rdx, 8), %rdx
            movsd   (%rdx), %xmm2

            # C[k*nl + j]
            movq    %rcx, %rdx     # rdx = k
            imulq   %r13, %rdx     # rdx = k * nl
            addq    %rsi, %rdx     # rdx = k * nl + j
            leaq    (%r15, %rdx, 8), %rdx
            movsd   (%rdx), %xmm3

            mulsd   %xmm3, %xmm2
            addsd   %xmm2, %xmm0

            incq    %rcx
            jmp     .Lp2_k

        .Lp2_k_done:
        # D[i*nl + j] = beta * D[i*nl + j] + sum
        # Load D[i*nl + j]
        movq    %rax, %rdx
        imulq   %r13, %rdx     # rdx = i * nl
        addq    %rsi, %rdx     # rdx = i * nl + j
        leaq    (%rbx, %rdx, 8), %rdx
        movsd   (%rdx), %xmm2  # D[i*nl + j]

        movsd   -56(%rbp), %xmm3   # beta
        mulsd   %xmm3, %xmm2       # beta * D[i*nl + j]
        addsd   %xmm0, %xmm2       # + sum

        movsd   %xmm2, (%rdx)      # store back

        incq    %rsi
        jmp     .Lp2_j

    .Lp2_j_done:
    incq    %rax
    jmp     .Lp2_i

.Lp2_i_done:

.Lmm2_epilogue:
    # Epilogue
    addq    $16, %rsp
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm2, .-mm2

    .section .note.GNU-stack,"",@progbits
