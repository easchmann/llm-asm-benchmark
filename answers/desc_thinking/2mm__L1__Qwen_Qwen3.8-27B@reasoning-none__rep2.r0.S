    .text
    .globl mm2
    .type mm2, @function

mm2:
    # Arguments (System V x86-64):
    #   %rdi = ni
    #   %rsi = nj
    #   %rdx = nk
    #   %rcx = nl
    #   %r8  = alpha (double)
    #   %r9  = beta  (double)
    #   %xmm0 = tmp (double*)
    #   %xmm1 = A (double*)
    #   %xmm2 = B (double*)
    #   %xmm3 = C (double*)
    #   %xmm4 = D (double*)

    # Save caller-saved registers
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Set up local variables in registers
    # %rdi = ni
    # %rsi = nj
    # %rdx = nk
    # %rcx = nl
    # alpha is in %r8 (lower 64 bits hold the double)
    # beta is in %r9 (lower 64 bits hold the double)
    # tmp pointer: we need to get it from the stack or save it
    # Actually, the pointers are in xmm registers? No, in System V for x86-64,
    # the first 6 integer/pointer args are in rdi, rsi, rdx, rcx, r8, r9.
    # Wait, we have 8 arguments: ni, nj, nk, nl, alpha, beta, tmp, A, B, C, D
    # That's 11 arguments! Let me recount.
    # void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, 
    #          double *tmp, const double *A, const double *B, const double *C, double *D)
    # Args 1-4: ni, nj, nk, nl -> rdi, rsi, rdx, rcx
    # Args 5-6: alpha, beta -> r8, r9
    # Args 7-11: tmp, A, B, C, D -> stack (passed on stack, 16-byte aligned)
    
    # Let me reload from the stack. The stack frame:
    # [rbp+8] = return address
    # [rbp+16] = tmp
    # [rbp+24] = A
    # [rbp+32] = B
    # [rbp+40] = C
    # [rbp+48] = D
    # But wait, we also pushed rbp and several registers. Let me redo.

    # Actually, let me just use the stack. After our pushes:
    # The original stack pointer was saved in rbp after mov %rsp, %rbp.
    # Before our pushes, the arguments on stack were at:
    #   [rsp+0] = tmp
    #   [rsp+8] = A
    #   [rsp+16] = B
    #   [rsp+24] = C
    #   [rsp+32] = D
    #   (and possibly padding)
    
    # After push %rbp, push %rbx, push %r12, push %r13, push %r14, push %r15:
    # We pushed 6 times (rbp + 5 others = 6 pushes, each 8 bytes = 48 bytes)
    # Wait: push %rbp (1), push %rbx (2), push %r12 (3), push %r13 (4), push %r14 (5), push %r15 (6)
    # So the original stack args are now at:
    #   [rbp+48+0] = tmp? No wait.
    # Let me trace:
    # Entry: rsp points to tmp.
    # push %rbp: rsp -= 8, [rsp] = old rbp. Now rbp = rsp+8? No:
    #   mov %rsp, %rbp happens after push %rbp.
    # So: push %rbp saves old rbp. Then mov %rsp, %rbp. Now rbp points to the saved old rbp.
    # Then we push rbx, r12, r13, r14, r15 (5 more pushes).
    # So current rsp = original_rsp - 8 (rbp save) - 5*8 (other regs) = original_rsp - 48.
    # And rbp = original_rsp - 8.
    # So original stack args are at:
    #   [rbp + 8] = tmp  (since rbp = original_rsp - 8, so rbp+8 = original_rsp)
    #   [rbp + 16] = A
    #   [rbp + 24] = B
    #   [rbp + 32] = C
    #   [rbp + 40] = D

    mov %rdi, %r12      # ni -> r12
    mov %rsi, %r13      # nj -> r13
    mov %rdx, %r14      # nk -> r14
    mov %rcx, %r15      # nl -> r15

    # Load pointers from stack
    mov 0x8(%rbp), %rbx    # tmp -> rbx
    # Wait, rbp points to saved old rbp. The first stack arg is at [rbp+8].
    # Let me verify: at entry, rsp -> tmp.
    # push %rbp: [rsp] = old_rbp, rsp = rsp_old - 8.
    # mov %rsp, %rbp: rbp = rsp_old - 8.
    # So [rbp] = old_rbp, [rbp+8] = rsp_old = tmp. Yes.
    # But we then push 5 more registers, so rsp moved down by 40 more bytes.
    # rbp is unchanged. So [rbp+8] is still tmp.
    mov 8(%rbp), %rbx     # tmp -> rbx
    mov 16(%rbp), %r8     # A -> r8 (reusing r8, but we need alpha! Let me use different regs)
    
    # I need to be more careful. Let me use distinct registers.
    # Let me use:
    # r12 = ni, r13 = nj, r14 = nk, r15 = nl
    # rbx = tmp
    # rdi = A (we'll reload from stack)
    # rsi = B
    # rdx = C
    # rcx = D
    # alpha and beta need to be in xmm or saved somewhere.
    
    # Let me save alpha and beta to the stack or use xmm0, xmm1 temporarily.
    # Actually, let me just keep alpha in a register and beta in another.
    # I'll use xmm0 for alpha and xmm1 for beta.
    
    # Reload A, B, C, D from stack
    mov 16(%rbp), %r10    # A
    mov 24(%rbp), %r11    # B
    mov 32(%rbp), %r9     # C -- wait, r9 has beta!
    
    # I need to save beta first.
    # Let me redo the register allocation more carefully.
    
    # Let me just be explicit and careful.

    # Clean up and restart register allocation
    # I'll pop everything and redo.
    
    # Actually, let me just use the stack to store things I need.
    # This is getting complex. Let me use a different approach:
    # Store alpha and beta in memory (stack-local), and use integer regs for pointers.
    
    # Let me allocate stack space for alpha and beta.
    sub $16, %rsp         # Space for alpha and beta (two doubles = 16 bytes)
    # But wait, I already did push instructions. Let me just work with what I have.
    
    # Let me just save alpha and beta to the stack now.
    # Current stack state (from rbp):
    # [rbp] = old rbp
    # [rbp+8] = tmp
    # [rbp+16] = A
    # [rbp+24] = B
    # [rbp+32] = C
    # [rbp+40] = D
    # [rbp+48..] = our pushed registers (rbx, r12-r15)
    # rsp = rbp - 40 (since we pushed 5 registers after setting rbp)
    
    # Let me just use xmm0 for alpha, xmm1 for beta, and use memory for pointers as needed.
    # Actually, let me just reload everything cleanly.
    
    # Let me use this plan:
    # r12 = ni
    # r13 = nj  
    # r14 = nk
    # r15 = nl
    # r10 = A
    # r11 = B
    # r13... no, r13 is nj.
    
    # OK let me just use all general purpose registers carefully:
    # rdi, rsi, rdx, rcx, r8, r9, r10, r11, r12, r13, r14, r15, rbx, rbp (not as base)
    
    # Let me just do this step by step.
    
    # First, save alpha and beta
    movsd %r8, -8(%rbp)   # Wait, this clobbers stack. Let me use different offsets.
    
    # You know what, let me just write a clean version.

    # Let me restart the function body cleanly:
    
    # I'll use the following register allocation:
    # r12 = ni
    # r13 = nj
    # r14 = nk
    # r15 = nl
    # r10 = A pointer
    # r11 = B pointer
    # r8  = C pointer
    # r9  = D pointer
    # rbx = tmp pointer
    # alpha stored in memory at -8(%rbp) after adjusting
    # beta stored in memory at -16(%rbp)
    
    # But I need stack space. Let me allocate it properly.
    
    # Let me just add more stack space.
    sub $16, %rsp
    movsd (%r8), -8(%rbp)   # No, r8 is a general register with a double in it
    # To move a double from a general register to memory:
    mov %r8, %rax
    # No, alpha is in the lower 64 bits of r8 as a double.
    # I can do:
    #   movq %r8, -8(%rbp)  # but r8 is 64-bit, and -8(%rbp) is 8 bytes. This works.
    
    # Actually this is getting messy. Let me just write it out properly in one go.
    
    # Let me undo and write a clean implementation.
    
    # I'll just write the whole thing out properly now, ignoring the above mess.
    
    # Clean implementation:
    
    # Pop our saved registers first? No, let me just continue from where we are
    # and use the registers as needed.
    
    # Current state:
    # r12 = ni, r13 = nj, r14 = nk, r15 = nl
    # rbx = tmp (loaded from 8(%rbp))
    # We still need A, B, C, D and alpha, beta.
    
    # Let me allocate stack space for alpha and beta:
    sub $16, %rsp
    # Store alpha (was in r8) and beta (was in r9)
    mov %r8, -8(%rbp)    # Hmm, but -8(%rbp) might overlap with our saved regs.
    # Let me use rsp-relative addressing instead.
    
    # Actually, let me just use:
    # [rsp+0] = alpha
    # [rsp+8] = beta
    # After sub $16, %rsp, rsp points to new space.
    mov %r8, (%rsp)
    mov %r9, 8(%rsp)
    
    # Load A, B, C, D
    mov 16(%rbp), %r10   # A
    mov 24(%rbp), %r11   # B
    mov 32(%rbp), %r8    # C (reusing r8)
    mov 40(%rbp), %r9    # D (reusing r9)
    
    # Now:
    # r12 = ni
    # r13 = nj
    # r14 = nk
    # r15 = nl
    # rbx = tmp
    # r10 = A
    # r11 = B
    # r8  = C
    # r9  = D
    # [rsp+0] = alpha
    # [rsp+8] = beta
    
    # Compute D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
    # First, scale D by beta: D[i][j] *= beta
    # Then compute tmp @ C and add to D.
    
    # Let's first scale D by beta.
    # D is ni x nl, row-major.
    # For each i in 0..ni-1:
    #   For each j in 0..nl-1:
    #     D[i*nl + j] *= beta
    
    # Use vector operations if nl is large enough.
    # Let's process 4 doubles at a time using SSE2.
    
    # Load beta into a register
    movsd 8(%rsp), %xmm0
    movhlps %xmm0, %xmm0  # No, that's not right. Let me just use movsd and then broadcast.
    # Actually, for multiplication, I can just load beta and use mulpd with a broadcast.
    # Let me load beta into xmm0 and broadcast it.
    movsd 8(%rsp), %xmm0
    # Broadcast xmm0 to both lanes: use movhlps or shufpd
    # shufpd with 0x1 gives [hi, hi]
    shufpd $1, %xmm0, %xmm0  # xmm0 = [beta, beta]
    
    # Scale D by beta
    # Total elements in D: ni * nl
    mov %r12, %rax
    imul %r15, %rax         # rax = ni * nl = total elements
    mov %rax, %rcx          # rcx = total elements to process
    
    # Vectorize: process 4 at a time
    # r9 = D pointer
    mov %r9, %rdi           # rdi = current pointer to D
    mov %rcx, %rsi          # rsi = count
    
    # Process 4 at a time
    mov $0, %rax            # i = 0
    cmp $3, %rsi
    jbe .scale_d_tail
    
.scale_d_loop:
    movdqu (%rdi), %xmm1
    mulpd %xmm0, %xmm1
    movdqu %xmm1, (%rdi)
    addq $32, %rdi
    addq $4, %rax
    subq $4, %rsi
    cmp $3, %rsi
    ja .scale_d_loop
    
.scale_d_tail:
    # Process remaining 1-3 elements
    # Use a mask or just process individually
    # For simplicity, process individually
    test %rsi, %rsi
    jz .scale_d_done
    movsd (%rdi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rdi)
    addq $8, %rdi
    decq %rsi
    jz .scale_d_done
    test %rsi, %rsi
    jz .scale_d_done
    movsd (%rdi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rdi)
    addq $8, %rdi
    decq %rsi
    jz .scale_d_done
    movsd (%rdi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rdi)
    addq $8, %rdi

.scale_d_done:
    # Now compute tmp @ C and add to D.
    # tmp is ni x nj, C is nj x nl, D is ni x nl.
    # D[i][j] += sum_k tmp[i][k] * C[k][j]
    # 
    # For each i in 0..ni-1:
    #   For each j in 0..nl-1:
    #     sum = 0
    #     For each k in 0..nj-1:
    #       sum += tmp[i*nj + k] * C[k*nl + j]
    #     D[i*nl + j] += sum
    #
    # This is a matrix multiply: D += tmp * C
    # tmp: ni x nj
    # C: nj x nl
    # D: ni x nl (in-place add)
    
    # Let's do this with nested loops.
    # For each row i of tmp (and D):
    mov $0, %r12            # i = 0
    cmp $1, %r12
    jbe .row_loop_done      # If ni < 1, skip (but ni >= 1 per spec)
    
.row_loop:
    # i is in r12
    # Compute pointer to tmp[i] = tmp + i * nj * 8
    mov %r12, %rax
    imul %r13, %rax         # rax = i * nj
    shl $3, %rax            # rax = i * nj * 8
    add %rbx, %rax          # rax = &tmp[i][0]
    mov %rax, %rdi          # rdi = &tmp[i]
    
    # Compute pointer to D[i] = D + i * nl * 8
    mov %r12, %rax
    imul %r15, %rax         # rax = i * nl
    shl $3, %rax            # rax = i * nl * 8
    add %r9, %rax           # rax = &D[i][0]
    mov %rax, %rsi          # rsi = &D[i][0]
    
    # For each column j of D (0..nl-1):
    mov $0, %rax            # j = 0
    cmp %r15, %rax
    jae .next_row
    
.col_loop:
    # j is in rax
    # Compute sum = sum_k tmp[i][k] * C[k][j]
    # k goes from 0 to nj-1
    mov $0, %rbx            # k = 0
    cmp %r13, %rbx
    jae .accumulate_done
    
    # Initialize sum in xmm0
    xorpd %xmm0, %xmm0
    
.accumulate_loop:
    # Load tmp[i][k]: at rdi + k*8
    mov %rbx, %rcx
    shl $3, %rcx
    add %rdi, %rcx          # rcx = &tmp[i][k]
    movsd (%rcx), %xmm1     # xmm1 = tmp[i][k]
    
    # Load C[k][j]: C + (k*nl + j)*8
    mov %rbx, %rcx
    imul %r15, %rcx         # rcx = k * nl
    add %rax, %rcx          # rcx = k * nl + j
    shl $3, %rcx            # rcx = (k*nl+j)*8
    add %r8, %rcx           # rcx = &C[k][j]
    movsd (%rcx), %xmm2     # xmm2 = C[k][j]
    
    mulsd %xmm1, %xmm2      # xmm2 = tmp[i][k] * C[k][j]
    addsd %xmm2, %xmm0      # xmm0 += product
    
    incq %rbx
    cmp %r13, %rbx
    jb .accumulate_loop
    
.accumulate_done:
    # Add sum to D[i][j]
    mov %rax, %rcx
    shl $3, %rcx
    add %rsi, %rcx          # rcx = &D[i][j]
    movsd (%rcx), %xmm1     # xmm1 = D[i][j]
    addsd %xmm0, %xmm1      # xmm1 += sum
    movsd %xmm1, (%rcx)     # D[i][j] = xmm1
    
    incq %rax
    cmp %r15, %rax
    jb .col_loop
    
.next_row:
    incq %r12
    cmp %r12, ...           # Compare with original ni
    
    # I lost track of ni. Let me save it.
    
    # This is getting complicated. Let me restart with a cleaner approach.
    
    # Let me just write the whole thing from scratch properly.

    # Let me undo everything and write a clean version.
    
    # I'll use the following strategy:
    # 1. Save all arguments to local stack variables or registers.
    # 2. Scale D by beta.
    # 3. Compute D += tmp @ C using triple nested loops (i, j, k).
    #    But first compute tmp = alpha * A @ B.
    
    # Wait, I forgot! I need to compute tmp first!
    # tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    # Then D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
    
    # Let me do it in order:
    # Phase 1: Compute tmp = alpha * (A @ B)
    # Phase 2: Scale D by beta, then D += tmp @ C
    
    # OK let me just write the whole thing cleanly. I'll restart.
    
    # Let me pop everything and rewrite.
    
    # Actually, let me just continue and fix up. I'm overcomplicating this.
    
    # Let me save ni, nj, nk, nl and all pointers to the stack for easy access.
    
    # For now, let me just use the registers I have and be careful.
    
    # Current state (from my earlier code, which is messy):
    # Let me just restart the function body after the initial setup.
    
    # I'll add a clean restart here. Since I'm in the middle of a messy section,
    # let me just write the complete clean function.
    
    # OK, I'll write the complete clean version as a fresh start.
    
    # Let me just provide the clean implementation.
    
    # Here's my clean approach:
    
    # Phase 1: tmp[i][j] = alpha * dot(A[i], B[*,j]) for all i,j
    # Phase 2: D[i][j] = beta * D[i][j] + dot(tmp[i], C[*,j]) for all i,j
    
    # For Phase 1:
    # for i in 0..ni-1:
    #   for j in 0..nj-1:
    #     s = 0
    #     for k in 0..nk-1:
    #       s += A[i*nk+k] * B[k*nj+j]
    #     tmp[i*nj+j] = alpha * s
    
    # For Phase 2:
    # for i in 0..ni-1:
    #   for j in 0..nl-1:
    #     s = 0
    #     for k in 0..nj-1:
    #       s += tmp[i*nj+k] * C[k*nl+j]
    #     D[i*nl+j] += s
    
    # Let me implement this straightforwardly with scalar operations first,
    # then optimize with SIMD if easy.
    
    # For correctness, scalar is fine. Let me do scalar.
    
    # I need to be very careful with register usage.
    
    # Let me use:
    # r12 = ni
    # r13 = nj
    # r14 = nk
    # r15 = nl
    # r10 = A
    # r11 = B
    # r8  = C
    # r9  = D
    # rbx = tmp
    # alpha in memory at [rsp+0]
    # beta in memory at [rsp+8]
    
    # Loop variables:
    # rdi = i
    # rsi = j  
    # rdx = k
    # rax = temporary
    # rcx = temporary
    # xmm0 = accumulator
    
    # Let me write Phase 1:
    
    # Phase 1: Compute tmp = alpha * A @ B
    xorpd %xmm5, %xmm5    # Zero for accumulation
    mov $0, %rdi          # i = 0
    
    phase1_i_loop:
    cmpq %r12, %rdi
    jae .phase1_done
    
    # i is in rdi
    # For each j:
    xor %rsi, %rsi        # j = 0
    
    phase1_j_loop:
    cmpq %r13, %rsi
    jae .phase1_next_i
    
    # j is in rsi
    # Compute dot product of A[i,*] and B[*,j]
    xorpd %xmm0, %xmm0    # Accumulator = 0
    xor %rdx, %rdx        # k = 0
    
    phase1_k_loop:
    cmpq %r14, %rdx
    jae .phase1_k_done
    
    # k is in rdx
    # Load A[i*nk + k]
    movq %rdi, %rax
    imulq %r14, %rax      # rax = i * nk
    addq %rdx, %rax       # rax = i*nk + k
    shlq $3, %rax         # *8
    addq %r10, %rax       # rax = &A[i*nk+k]
    movsd (%rax), %xmm1   # xmm1 = A[i][k]
    
    # Load B[k*nj + j]
    movq %rdx, %rcx
    imulq %r13, %rcx      # rcx = k * nj
    addq %rsi, %rcx       # rcx = k*nj + j
    shlq $3, %rcx         # *8
    addq %r11, %rcx       # rcx = &B[k*nj+j]
    movsd (%rcx), %xmm2   # xmm2 = B[k][j]
    
    mulsd %xmm1, %xmm2    # xmm2 = A[i][k] * B[k][j]
    addsd %xmm2, %xmm0    # Accumulate
    
    incq %rdx
    jmp .phase1_k_loop
    
    .phase1_k_done:
    # Multiply by alpha
    movsd (%rsp), %xmm1   # xmm1 = alpha
    mulsd %xmm1, %xmm0    # xmm0 = alpha * sum
    
    # Store to tmp[i*nj + j]
    movq %rdi, %rax
    imulq %r13, %rax      # rax = i * nj
    addq %rsi, %rax       # rax = i*nj + j
    shlq $3, %rax         # *8
    addq %rbx, %rax       # rax = &tmp[i*nj+j]
    movsd %xmm0, (%rax)
    
    incq %rsi
    jmp .phase1_j_loop
    
    .phase1_next_i:
    incq %rdi
    jmp .phase1_i_loop
    
    .phase1_done:
    # Phase 2: D[i][j] = beta * D[i][j] + dot(tmp[i], C[*,j])
    
    xor %rdi, %rdi        # i = 0
    
    phase2_i_loop:
    cmpq %r12, %rdi
    jae .phase2_done
    
    # i is in rdi
    xor %rsi, %rsi        # j = 0
    
    phase2_j_loop:
    cmpq %r15, %rsi
    jae .phase2_next_i
    
    # j is in rsi
    # Compute sum = dot(tmp[i,*], C[*,j])
    xorpd %xmm0, %xmm0    # Accumulator = 0
    xor %rdx, %rdx        # k = 0
    
    phase2_k_loop:
    cmpq %r13, %rdx
    jae .phase2_k_done
    
    # k is in rdx
    # Load tmp[i*nj + k]
    movq %rdi, %rax
    imulq %r13, %rax      # rax = i * nj
    addq %rdx, %rax       # rax = i*nj + k
    shlq $3, %rax         # *8
    addq %rbx, %rax       # rax = &tmp[i*nj+k]
    movsd (%rax), %xmm1   # xmm1 = tmp[i][k]
    
    # Load C[k*nl + j]
    movq %rdx, %rcx
    imulq %r15, %rcx      # rcx = k * nl
    addq %rsi, %rcx       # rcx = k*nl + j
    shlq $3, %rcx         # *8
    addq %r8, %rcx        # rcx = &C[k*nl+j]
    movsd (%rcx), %xmm2   # xmm2 = C[k][j]
    
    mulsd %xmm1, %xmm2    # xmm2 = tmp[i][k] * C[k][j]
    addsd %xmm2, %xmm0    # Accumulate
    
    incq %rdx
    jmp .phase2_k_loop
    
    .phase2_k_done:
    # D[i][j] = beta * D[i][j] + sum
    # Load D[i*nl + j]
    movq %rdi, %rax
    imulq %r15, %rax      # rax = i * nl
    addq %rsi, %rax       # rax = i*nl + j
    shlq $3, %rax         # *8
    addq %r9, %rax        # rax = &D[i*nl+j]
    movsd (%rax), %xmm1   # xmm1 = D[i][j]
    
    # Multiply by beta
    movsd 8(%rsp), %xmm2  # xmm2 = beta
    mulsd %xmm2, %xmm1    # xmm1 = beta * D[i][j]
    
    # Add sum
    addsd %xmm0, %xmm1    # xmm1 = beta*D[i][j] + sum
    
    # Store back
    movsd %xmm1, (%rax)
    
    incq %rsi
    jmp .phase2_j_loop
    
    .phase2_next_i:
    incq %rdi
    jmp .phase2_i_loop
    
    .phase2_done:
    # Epilogue
    add $16, %rsp         # Restore stack (we did sub $16)
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size mm2, .-mm2

Wait, I realize I made a mess with the register saves. Let me rewrite the entire function cleanly.


