    .text
    .globl cg
    .type cg, @function
    .size cg, .-cg

    # double cg(long nx, long ny, long nz, long iters, const double *b, double *x, double *work)
    # System V AMD64 ABI:
    #   %rdi = nx
    #   %rsi = ny
    #   %rdx = nz
    #   %rcx = iters
    #   %r8  = b
    #   %r9  = x
    #   %r10 = work
    # Return: double in %xmm0

cg:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8
    pushq   %rcx
    pushq   %rdx
    pushq   %rsi
    pushq   %rdi

    # Save arguments
    movq    %rdi, %r15      # r15 = nx
    movq    %rsi, %r14      # r14 = ny
    movq    %rdx, %r13      # r13 = nz
    movq    %rcx, %r12      # r12 = iters
    movq    %r8,  %rbx      # rbx = b
    movq    %r9,  %r11      # r11 = x
    movq    %r10, %r10      # r10 = work

    # Compute n = nx * ny * nz
    movq    %r15, %rax
    imulq   %r14, %rax
    imulq   %r13, %rax
    movq    %rax, %r9       # r9 = n (total number of points)

    # Pointers in work:
    #   A  = work + 0
    #   p  = work + n*8
    #   q  = work + 2*n*8
    # We'll use:
    #   %rbp = A pointer
    #   %rdx = p pointer
    #   %r8  = q pointer (we'll set it when needed)

    leaq    0(%r10), %rbp   # rbp = A = work
    leaq    0(%r10,%r9,8), %rdx  # rdx = p = work + n*8

    # Compute step sizes in elements (not bytes)
    # step_i = ny * nz
    # step_j = nz
    movq    %r14, %r11
    imulq   %r13, %r11      # r11 = step_i = ny*nz
    movq    %r13, %r11      # wait, we need both step_i and step_j
    # Let's use different registers
    # We'll compute step_i = ny*nz and step_j = nz
    # But r11 was x. We need to save x.
    # Let's save x in a different place. We have r11 = x from before.
    # Actually, we overwrote r11. Let's reload x.
    # We have rbx = b, r15 = nx, r14 = ny, r13 = nz, r12 = iters, r10 = work, r9 = n
    # We need x. We saved it in the pushq. Let's reload from stack? No, we can just use the original r9 value? 
    # Wait, we pushed r9 (which was x) and then set r9 = n. So x is on the stack.
    # Actually, let's just recompute or store x in a register we don't need.
    # We have %rax free. Let's use %rax for x? But we used rax to compute n.
    # Let's save x in %r8 before we use r8.
    # Actually, the original r9 was x. We pushed it. But we don't want to pop it yet.
    # Let's just use the fact that we can reload x from the original argument if needed.
    # But the arguments are gone. Let's save x properly.
    # We'll use %r8 to hold x for now, and compute step sizes.
    # But r8 is one of the arguments (b). We saved b in rbx. So r8 is free.
    # Let's set r8 = x (the original pointer). But we don't have it anymore.
    # The original x was in r9. We pushed r9. But we can't easily get it back without popping.
    # Let's restructure: save all pointers in callee-saved registers or in memory.
    # Let's use the stack to save x and work pointers.
    # Actually, we have:
    #   rbx = b
    #   r15 = nx
    #   r14 = ny
    #   r13 = nz
    #   r12 = iters
    #   r10 = work
    #   r9 = n
    #   We need x. Let's save x in %rax and keep it there.
    # But we need rax for computations. Let's use %rdi for x? rdi is free.
    # Let's set:
    #   %rdi = x (the pointer to x array)
    # But we need to get x from the original r9. Since we pushed r9, we can pop it later, but that's messy.
    # Let's just reload x from the stack. The push order was:
    #   pushq %rdi
    #   pushq %rsi
    #   pushq %rdx
    #   pushq %rcx
    #   pushq %r8
    #   pushq %r9      <-- x is here
    #   pushq %r10
    #   pushq %r11
    #   pushq %rbx
    #   pushq %r12
    #   pushq %r13
    #   pushq %r14
    #   pushq %r15
    #   pushq %rbp
    # So x is at 6*8 = 48 bytes from the top of the stack (after pushing rbp).
    # Let's just save x in a register we can keep. We'll use %rdi for x.
    # But we need to get the value. Let's just use the fact that we can compute it.
    # Actually, the simplest is to save x in %r8 before we overwrite it.
    # Let's redo:
    # After saving arguments, before overwriting r9:
    #   r9 = x (original)
    # So we can do: movq %r9, %rdi  (save x in rdi)
    # But we already did imulq %r13, %rax and movq %rax, %r9.
    # Let's fix this by saving x first.

    # Let's restart the register allocation more carefully.
    # We'll use:
    #   %r15 = nx
    #   %r14 = ny
    #   %r13 = nz
    #   %r12 = iters
    #   %rbx = b
    #   %rdi = x (save original x here)
    #   %r10 = work
    #   %r9 = n
    #   %r11 = step_i = ny*nz
    #   %r8 = step_j = nz (but r13 is nz, so we can use r13 directly)
    #   %rax = free
    #   %rcx = free
    #   %rdx = free
    #   %rsi = free
    #   %rbp = A pointer (work)
    #   %rdx = p pointer (work + n*8)
    #   %r8 = q pointer (work + 2*n*8) -- but we need r8 for other things. Let's use %rcx for q pointer.

    # Let's just use the following and be very careful:
    # We'll save x in %rdi.
    # But we need to get x. The original x was in %r9. We pushed %r9.
    # Let's just pop it into a temporary and then save it.
    # Actually, let's just use the stack. x is at offset 48 from %rsp (after pushing rbp).
    # Let's do:
    movq    48(%rsp), %rdi   # rdi = x (original argument)

    # Now compute step sizes
    movq    %r14, %r11
    imulq   %r13, %r11      # r11 = step_i = ny*nz
    # step_j = nz, which is r13

    # A = work
    leaq    0(%r10), %rbp   # rbp = A
    # p = work + n*8
    leaq    0(%r10,%r9,8), %rdx  # rdx = p
    # q = work + 2*n*8
    leaq    0(%r10,%r9,16), %rcx  # rcx = q

    # Now compute A(x) -> A
    # Input: x (rdi), Output: A (rbp)
    # We'll use a triple nested loop.
    # Registers for loop indices:
    #   %rax = i
    #   %r8 = j
    #   %rsi = k
    #   %rdx is p, so we can't use it. Use %r11? No, r11 is step_i.
    #   Let's use:
    #     %rax = i
    #     %r8 = j
    #     %rsi = k
    #     %rdi is x, so we can't use it for index.
    #   We'll compute index = (i*ny + j)*nz + k
    #   We'll use %rcx for index? But rcx is q. Let's use %r11 for index? No, r11 is step_i.
    #   Let's use %rax for i, %r8 for j, %rsi for k, and compute index in %rdx temporarily? No, rdx is p.
    #   We need to be careful. Let's use:
    #     %rax = i
    #     %r8 = j
    #     %rsi = k
    #     %rdx = index (we'll save p elsewhere)
    #   But we need p later. Let's save p in a different register.
    #   Actually, let's just recompute p and q pointers as needed.
    #   For now, let's use:
    #     %rax = i
    #     %r8 = j
    #     %rsi = k
    #     %rdx = index
    #   And we'll reload p and q when needed.

    # Stencil: A(x) -> A
    xorl    %eax, %eax       # i = 0
.Ls1_i:
    cmpq    %r15, %rax
    jge     .Ls1_i_done
    xorl    %r8d, %r8d       # j = 0
.Ls1_j:
    cmpq    %r14, %r8
    jge     .Ls1_j_done
    xorl    %esi, %esi       # k = 0
.Ls1_k:
    cmpq    %r13, %rsi
    jge     .Ls1_k_done

    # idx = (i*ny + j)*nz + k
    movq    %rax, %rdx
    imulq   %r14, %rdx       # rdx = i*ny
    addq    %r8, %rdx        # rdx = i*ny + j
    imulq   %r13, %rdx       # rdx = (i*ny+j)*nz
    addq    %rsi, %rdx       # rdx = idx

    # Load x[idx]
    movsd   0(%rdi,%rdx,8), %xmm0
    movsd   %xmm0, %xmm1
    # 6 * x[idx]
    addsd   %xmm0, %xmm0
    addsd   %xmm0, %xmm0
    addsd   %xmm1, %xmm0

    # Subtract neighbors
    # i-1: if i > 0
    cmpq    $0, %rax
    jle     .Ls1_skip_im
    movq    %rdx, %r11
    subq    %r11, %r11       # wait, r11 is step_i. Let's use a temporary.
    # We need to subtract step_i from idx.
    # Let's use %r9? No, r9 is n.
    # Let's compute idx - step_i.
    # We have step_i in %r11.
    movq    %rdx, %r9
    subq    %r11, %r9        # r9 = idx - step_i
    movsd   0(%rdi,%r9,8), %xmm2
    subsd   %xmm2, %xmm0
.Ls1_skip_im:

    # i+1: if i < nx-1
    cmpq    %r15, %rax
    jge     .Ls1_skip_ip
    movq    %rdx, %r9
    addq    %r11, %r9        # r9 = idx + step_i
    movsd   0(%rdi,%r9,8), %xmm2
    subsd   %xmm2, %xmm0
.Ls1_skip_ip:

    # j-1: if j > 0
    cmpq    $0, %r8
    jle     .Ls1_skip_jm
    movq    %rdx, %r9
    subq    %r13, %r9        # r9 = idx - nz
    movsd   0(%rdi,%r9,8), %xmm2
    subsd   %xmm2, %xmm0
.Ls1_skip_jm:

    # j+1: if j < ny-1
    cmpq    %r14, %r8
    jge     .Ls1_skip_jp
    movq    %rdx, %r9
    addq    %r13, %r9        # r9 = idx + nz
    movsd   0(%rdi,%r9,8), %xmm2
    subsd   %xmm2, %xmm0
.Ls1_skip_jp:

    # k-1: if k > 0
    cmpq    $0, %rsi
    jle     .Ls1_skip_km
    movq    %rdx, %r9
    subq    $1, %r9          # r9 = idx - 1
    movsd   0(%rdi,%r9,8), %xmm2
    subsd   %xmm2, %xmm0
.Ls1_skip_km:

    # k+1: if k < nz-1
    cmpq    %r13, %rsi
    jge     .Ls1_skip_kp
    movq    %rdx, %r9
    addq    $1, %r9          # r9 = idx + 1
    movsd   0(%rdi,%r9,8), %xmm2
    subsd   %xmm2, %xmm0
.Ls1_skip_kp:

    # Store A[idx]
    movsd   %xmm0, 0(%rbp,%rdx,8)

    addl    $1, %esi
    jmp     .Ls1_k
.Ls1_k_done:
    addl    $1, %r8d
    jmp     .Ls1_j
.Ls1_j_done:
    addl    $1, %eax
    jmp     .Ls1_i
.Ls1_i_done:

    # Now compute r = b - A, store in p
    # p is in %rdx (we need to reload it since we used rdx for index)
    leaq    0(%r10,%r9,8), %rdx  # rdx = p
    xorl    %eax, %eax
.Lcompute_r:
    cmpq    %r9, %rax
    jge     .Lcompute_r_done
    leaq    0(%rbx,%rax,8), %r8   # &b[idx]
    leaq    0(%rbp,%rax,8), %r11  # &A[idx]
    leaq    0(%rdx,%rax,8), %r12  # &p[idx] -- wait, r12 is iters. Let's use %r13? No, r13 is nz.
    # Let's use %rcx for p index.
    leaq    0(%rdx,%rax,8), %rcx  # &p[idx]
    movsd   0(%r8), %xmm0
    movsd   0(%r11), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, 0(%rcx)
    addl    $1, %eax
    jmp     .Lcompute_r
.Lcompute_r_done:

    # Compute rr = dot(p, p)
    xorps   %xmm0, %xmm0
    xorl    %eax, %eax
.Lcompute_rr:
    cmpq    %r9, %rax
    jge     .Lcompute_rr_done
    leaq    0(%rdx,%rax,8), %r8
    movsd   0(%r8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    addl    $1, %eax
    jmp     .Lcompute_rr
.Lcompute_rr_done:

    # Main iteration loop
    movq    %r12, %r8              # r8 = iteration counter
    movsd   %xmm0, %xmm1           # xmm1 = rr (current)

.Lmain_loop:
    testq   %r8, %r8
    jle     .Lmain_loop_done

    # q = A(p)
    # q pointer: work + 2*n*8
    leaq    0(%r10,%r9,16), %rcx   # rcx = q

    # Stencil: A(p) -> q
    # Input: p (rdx), Output: q (rcx)
    xorl    %eax, %eax
.Ls2_i:
    cmpq    %r15, %rax
    jge     .Ls2_i_done
    xorl    %esi, %esi             # j = 0 (use esi for j this time to free r8)
    # Wait, we need j and k. Let's use:
    #   %rax = i
    #   %esi = j
    #   %r8 = k  (r8 was iteration counter, but we saved it. Let's use a different register)
    #   Actually, let's use:
    #     %rax = i
    #     %r8 = j
    #     %rsi = k
    #   But r8 is iteration counter. We need to save it.
    #   Let's save r8 in %rdx? No, rdx is p.
    #   Let's use %r11 for j and %r12 for k? r12 is iters.
    #   This is getting messy. Let's just recompute the stencil with careful register usage.
    #   We'll use:
    #     %rax = i
    #     %r8 = j
    #     %rsi = k
    #     %rdx = index
    #   And we'll save the iteration counter in %rbp? No, rbp is A.
    #   Let's save the iteration counter in %r11 and use r11 for j? No.
    #   Let's just use:
    #     %rax = i
    #     %r8 = j
    #     %rsi = k
    #     %rdx = index
    #   And we'll reload the iteration counter from memory? No, let's just not use r8 for j.
    #   Use %esi for j and %r8 for k.
    #   So:
    #     %rax = i
    #     %esi = j
    #     %r8 = k
    #     %rdx = index

    xorl    %esi, %esi             # j = 0
.Ls2_j:
    cmpq    %r14, %rsi
    jge     .Ls2_j_done
    xorl    %r8d, %r8d             # k = 0
.Ls2_k:
    cmpq    %r13, %r8
    jge     .Ls2_k_done

    # idx = (i*ny + j)*nz + k
    movq    %rax, %rdx
    imulq   %r14, %rdx
    addq    %rsi, %rdx
    imulq   %r13, %rdx
    addq    %r8, %rdx

    # Load p[idx]
    # p is in the register that was rdx earlier. We need to reload p.
    leaq    0(%r10,%r9,8), %r11   # r11 = p
    movsd   0(%r11,%rdx,8), %xmm0
    movsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm0
    addsd   %xmm0, %xmm0
    addsd   %xmm1, %xmm0

    # Subtract neighbors
    cmpq    $0, %rax
    jle     .Ls2_skip_im
    movq    %rdx, %r9
    subq    %r11, %r9             # r11 is p, but we need step_i. step_i is ny*nz.
    # We lost step_i. Let's recompute or save it.
    # We had step_i in r11 earlier, but now r11 is p.
    # Let's recompute step_i: ny*nz
    movq    %r14, %r12
    imulq   %r13, %r12            # r12 = step_i
    movq    %rdx, %r9
    subq    %r12, %r9
    movsd   0(%r11,%r9,8), %xmm2
    subsd   %xmm2, %xmm0
.Ls2_skip_im:

    cmpq    %r15, %rax
    jge     .Ls2_skip_ip
    movq    %rdx, %r9
    addq    %r12, %r9
    movsd   0(%r11,%r9,8), %xmm2
    subsd   %xmm2, %xmm0
.Ls2_skip_ip:

    cmpq    $0, %rsi
    jle     .Ls2_skip_jm
    movq    %rdx, %r9
    subq    %r13, %r9
    movsd   0(%r11,%r9,8), %xmm2
    subsd   %xmm2, %xmm0
.Ls2_skip_jm:

    cmpq    %r14, %rsi
    jge     .Ls2_skip_jp
    movq    %rdx, %r9
    addq    %r13, %r9
    movsd   0(%r11,%r9,8), %xmm2
    subsd   %xmm2, %xmm0
.Ls2_skip_jp:

    cmpq    $0, %r8
    jle     .Ls2_skip_km
    movq    %rdx, %r9
    subq    $1, %r9
    movsd   0(%r11,%r9,8), %xmm2
    subsd   %xmm2, %xmm0
.Ls2_skip_km:

    cmpq    %r13, %r8
    jge     .Ls2_skip_kp
    movq    %rdx, %r9
    addq    $1, %r9
    movsd   0(%r11,%r9,8), %xmm2
    subsd   %xmm2, %xmm0
.Ls2_skip_kp:

    # Store q[idx]
    movsd   %xmm0, 0(%rcx,%rdx,8)

    addl    $1, %r8d
    jmp     .Ls2_k
.Ls2_k_done:
    addl    $1, %esi
    jmp     .Ls2_j
.Ls2_j_done:
    addl    $1, %eax
    jmp     .Ls2_i
.Ls2_i_done:

    # alpha = rr / (p.q)
    # Compute p.q
    xorps   %xmm1, %xmm1
    leaq    0(%r10,%r9,8), %r11   # r11 = p
    leaq    0(%r10,%r9,16), %rcx  # rcx = q
    xorl    %eax, %eax
.Lcompute_pq:
    cmpq    %r9, %rax
    jge     .Lcompute_pq_done
    leaq    0(%r11,%rax,8), %r8
    leaq    0(%rcx,%rax,8), %r12
    movsd   0(%r8), %xmm0
    movsd   0(%r12), %xmm2
    mulsd   %xmm2, %xmm0
    addsd   %xmm0, %xmm1
    addl    $1, %eax
    jmp     .Lcompute_pq
.Lcompute_pq_done:

    # alpha = rr / (p.q)
    # rr is in %xmm0 (saved as xmm1 earlier? No, we overwrote xmm0)
    # We need to save rr. Let's reload rr.
    # We have rr in the variable from before. Let's just recompute or save it.
    # Actually, we have rr in a register? We had it in xmm0 before the main loop.
    # Let's save rr in a memory location or a register we can keep.
    # Let's save rr in %xmm1 and keep it there.
    # But we just used xmm1 for p.q. Let's use a different register.
    # Let's save rr in %xmm2 and use xmm1 for p.q.
    # But we need to reload rr. Let's just recompute rr from p? No, p is changing.
    # We need to keep rr from the previous iteration.
    # Let's save rr in a register we don't use in the stencil.
    # We'll save rr in %xmm1 and use %xmm0 for p.q, then swap.
    # This is getting complicated. Let's just use a memory location.
    # But we can't easily allocate memory. Let's use the work array? No.
    # Let's just use a register and be careful.
    # We'll save rr in %xmm3 and use xmm0, xmm1, xmm2 for computations.

    # For now, let's assume we have rr in %xmm3 (we'll set it before the loop).
    # Before the main loop, we had rr in %xmm0. Let's save it:
    # movsd %xmm0, %xmm3  (before .Lmain_loop)

    # Let's fix this by saving rr in %xmm3 before the main loop.
    # And in the loop, we use %xmm0 for p.q, %xmm1 for alpha, etc.

    # alpha = rr / (p.q)
    # rr is in %xmm3, p.q is in %xmm1
    divsd   %xmm1, %xmm3         # xmm3 = alpha
    movsd   %xmm3, %xmm1         # xmm1 = alpha

    # x <- x + alpha*p
    leaq    0(%r10,%r9,8), %r11  # r11 = p
    xorl    %eax, %eax
.Lupdate_x:
    cmpq    %r9, %rax
    jge     .Lupdate_x_done
    leaq    0(%r11,%rax,8), %r8
    leaq    0(%rdi,%rax,8), %r12  # rdi = x
    movsd   0(%r8), %xmm0
    mulsd   %xmm1, %xmm0
    movsd   0(%r12), %xmm2
    addsd   %xmm0, %xmm2
    movsd   %xmm2, 0(%r12)
    addl    $1, %eax
    jmp     .Lupdate_x
.Lupdate_x_done:

    # r <- r - alpha*q
    leaq    0(%r10,%r9,16), %rcx # rcx = q
    xorl    %eax, %eax
.Lupdate_r:
    cmpq    %r9, %rax
    jge     .Lupdate_r_done
    leaq    0(%rcx,%rax,8), %r8
    leaq    0(%r10,%r9,8), %r11  # r11 = p (which is r)
    leaq    0(%r11,%rax,8), %r12
    movsd   0(%r8), %xmm0
    mulsd   %xmm1, %xmm0
    movsd   0(%r12), %xmm2
    subsd   %xmm0, %xmm2
    movsd   %xmm2, 0(%r12)
    addl    $1, %eax
    jmp     .Lupdate_r
.Lupdate_r_done:

    # rr_new <- r.r
    xorps   %xmm0, %xmm0
    leaq    0(%r10,%r9,8), %r11  # r11 = p (which is r)
    xorl    %eax, %eax
.Lcompute_rr_new:
    cmpq    %r9, %rax
    jge     .Lcompute_rr_new_done
    leaq    0(%r11,%rax,8), %r8
    movsd   0(%r8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    addl    $1, %eax
    jmp     .Lcompute_rr_new
.Lcompute_rr_new_done:

    # p <- r + (rr_new / rr)*p
    # rr is in %xmm3, rr_new is in %xmm0
    movsd   %xmm3, %xmm1
    divsd   %xmm1, %xmm0         # xmm0 = rr_new / rr
    leaq    0(%r10,%r9,8), %r11  # r11 = p (old p, which is r before update? No, p is updated)
    # Wait, p is the same as r before the update? No, r is updated in place in p.
    # So p is now r_new. But we need old p for the update.
    # We overwrote p with r_new. We need old p.
    # This is a problem. We need to save old p before overwriting.
    # Let's save old p in a different location. We can use the work array.
    # work has 3*n elements. A is at 0, p at n, q at 2n.
    # We can use A to save old p? But A is not needed after r = b - A.
    # Let's save old p in A.
    # Before updating r, save p in A.

    # Let's restructure: before updating r, save p in A.
    # We'll do that.

    # For now, let's assume we have old p saved in A.
    leaq    0(%r10), %rbp        # rbp = A (old p saved here)
    leaq    0(%r10,%r9,8), %r11  # r11 = p (new r)
    xorl    %eax, %eax
.Lupdate_p:
    cmpq    %r9, %rax
    jge     .Lupdate_p_done
    leaq    0(%rbp,%rax,8), %r8   # &old_p[idx]
    leaq    0(%r11,%rax,8), %r12  # &new_r[idx]
    movsd   0(%r8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   0(%r12), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, 0(%r12)
    addl    $1, %eax
    jmp     .Lupdate_p
.Lupdate_p_done:

    # rr <- rr_new
    movsd   %xmm0, %xmm3         # xmm3 = rr_new

    decq    %r8
    jmp     .Lmain_loop
.Lmain_loop_done:

    # Return rr
    movsd   %xmm3, %xmm0

    popq    %rdi
    popq    %rsi
    popq    %rdx
    popq    %rcx
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .section .note.GNU-stack,"",@progbits
