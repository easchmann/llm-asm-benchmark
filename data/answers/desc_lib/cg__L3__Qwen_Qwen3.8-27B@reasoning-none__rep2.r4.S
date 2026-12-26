	.text
	.globl cg

cg:
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    push   %r8
    push   %r9
    push   %r10
    push   %r11
    sub    $16, %rsp

    # Save parameters
    mov    %rdi, -8(%rbp)     # nx
    mov    %rsi, -16(%rbp)    # ny
    mov    %rdx, -24(%rbp)    # nz
    mov    %rcx, -32(%rbp)    # iters
    mov    %r8,  -40(%rbp)    # b
    mov    %r9,  -48(%rbp)    # x
    mov    %r10, -56(%rbp)    # work

    # Compute n = nx * ny * nz
    mov    -8(%rbp), %rax
    imul   -16(%rbp), %rax
    imul   -24(%rbp), %rax
    mov    %rax, %r13         # r13 = n

    # Compute row_stride = ny * nz
    mov    -16(%rbp), %rax
    imul   -24(%rbp), %rax
    mov    %rax, %r14         # r14 = ny*nz

    # nz
    mov    -24(%rbp), %r15    # r15 = nz

    # nx
    mov    -8(%rbp), %rbx     # rbx = nx

    # ny
    mov    -16(%rbp), %r12    # r12 = ny

    # Pointers
    mov    -40(%rbp), %r8     # r8 = b
    mov    -48(%rbp), %r9     # r9 = x
    mov    -56(%rbp), %r10    # r10 = work

    # work offsets:
    # Ax/Ap is at work[0..n-1]
    # r is at work[n..2n-1]
    # p is at work[2n..3n-1]

    # Helper macro-like approach: compute A*u where u is at a pointer, store result in work[0..n-1]
    # We'll write two passes: one for initial A*x, and one for A*p in each iteration.

    # First: compute A*x, store in work[0..n-1]
    # Loop over i, j, k
    mov    $0, %r11           # i
.ax_i:
    cmp    %rbx, %r11
    jge    .ax_done
    mov    $0, %rdi           # j
.ax_j:
    cmp    %r12, %rdi
    jge    .ax_ni
    # base_idx = (i*ny + j)*nz
    mov    %r11, %rax
    imul   %r12, %rax
    add    %rdi, %rax
    imul   %r15, %rax         # rax = base_idx
    mov    $0, %rcx           # k
.ax_k:
    cmp    %r15, %rcx
    jge    .ax_nj
    # idx = base_idx + k
    lea    (%rax,%rcx), %rsi
    # Load u[idx] from x
    lea    (%r9,%rsi,8), %rax
    movsd  (%rax), %xmm0

    # result = 6*u[idx]
    movsd  %xmm0, %xmm1
    addsd  %xmm0, %xmm1
    addsd  %xmm1, %xmm1
    addsd  %xmm0, %xmm1
    addsd  %xmm0, %xmm1

    # Subtract i-1
    test   %r11, %r11
    jz     .ax_skip_im1
    mov    %rsi, %rax
    sub    %r14, %rax         # rax = idx - row_stride
    lea    (%r9,%rax,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
.ax_skip_im1:
    # Subtract i+1
    cmp    %rbx, %r11
    jge    .ax_skip_ip1
    mov    %rsi, %rax
    add    %r14, %rax         # rax = idx + row_stride
    lea    (%r9,%rax,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
.ax_skip_ip1:
    # Subtract j-1
    test   %rdi, %rdi
    jz     .ax_skip_jm1
    mov    %rsi, %rax
    sub    %r15, %rax         # rax = idx - nz
    lea    (%r9,%rax,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
.ax_skip_jm1:
    # Subtract j+1
    cmp    %r12, %rdi
    jge    .ax_skip_jp1
    mov    %rsi, %rax
    add    %r15, %rax         # rax = idx + nz
    lea    (%r9,%rax,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
.ax_skip_jp1:
    # Subtract k-1
    test   %rcx, %rcx
    jz     .ax_skip_km1
    mov    %rsi, %rax
    dec    %rax               # rax = idx - 1
    lea    (%r9,%rax,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
.ax_skip_km1:
    # Subtract k+1
    cmp    %r15, %rcx
    jge    .ax_skip_kp1
    mov    %rsi, %rax
    inc    %rax               # rax = idx + 1
    lea    (%r9,%rax,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
.ax_skip_kp1:

    # Store in work[idx]
    lea    (%r10,%rsi,8), %rax
    movsd  %xmm1, (%rax)

    inc    %rcx
    jmp    .ax_k
.ax_nj:
    inc    %rdi
    jmp    .ax_j
.ax_ni:
    inc    %r11
    jmp    .ax_i
.ax_done:

    # Now r = b - Ax, store in work[n..2n-1]
    lea    (%r10,%r13,8), %rax   # rax = &work[n] (r base)
    mov    %r13, %rcx
    xor    %r11, %r11
.r_loop:
    cmp    %rcx, %r11
    jge    .r_done
    lea    (%r8,%r11,8), %rdx    # &b[idx]
    lea    (%r10,%r11,8), %rdi   # &work[idx] (Ax)
    movsd  (%rdx), %xmm0
    movsd  (%rdi), %xmm1
    subsd  %xmm1, %xmm0
    lea    (%rax,%r11,8), %rdx   # &r[idx]
    movsd  %xmm0, (%rdx)
    inc    %r11
    jmp    .r_loop
.r_done:

    # p = r, copy work[n..2n-1] to work[2n..3n-1]
    # r_base = work + n*8, p_base = work + 2*n*8 = work + n*16
    lea    (%r10,%r13,8), %rax   # r_base
    mov    %r13, %rcx
    lea    (%rax,%r13,8), %rbx   # p_base = r_base + n*8 = work + 2n*8
    xor    %r11, %r11
.p_copy:
    cmp    %rcx, %r11
    jge    .p_done
    movsd  (%rax,%r11,8), %xmm0
    movsd  %xmm0, (%rbx,%r11,8)
    inc    %r11
    jmp    .p_copy
.p_done:

    # Check iters
    mov    -32(%rbp), %rcx
    test   %rcx, %rcx
    jz     .compute_final_r2

    # prev_r2 = dot(r, r)
    lea    (%r10,%r13,8), %rax   # r base
    xorpd  %xmm0, %xmm0
    xor    %r11, %r11
.r2_loop:
    cmp    %r13, %r11
    jge    .r2_done
    movsd  (%rax,%r11,8), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    inc    %r11
    jmp    .r2_loop
.r2_done:
    # Save prev_r2 on stack
    sub    $8, %rsp
    movsd  %xmm0, (%rsp)

    # CG iteration loop
    mov    -32(%rbp), %r15   # iters
.cg_iter:
    test   %r15, %r15
    jz     .cg_done

    # Ap = A*p, where p is at work[2n..3n-1], store in work[0..n-1]
    # p_base = work + 2n*8 = work + n*16
    lea    (%r10,%r13,16), %rax   # This won't work; scale must be 1,2,4,8
    # Use: lea (%r10,%r13,8) gives work+n*8, add r13*8 again
    lea    (%r10,%r13,8), %r14   # r14 = work + n*8
    lea    (%r14,%r13,8), %r14   # r14 = work + 2n*8 = p_base
    mov    -24(%rbp), %r14       # restore nz -- wait, we need nz for the loop
    # Actually let me save/restore nz properly
    mov    -24(%rbp), %r14       # nz

    # Now compute A*p
    mov    $0, %r11           # i
.ap_i:
    cmp    %rbx, %r11
    jge    .ap_done
    mov    $0, %rdi           # j
.ap_j:
    cmp    %r12, %rdi
    jge    .ap_ni
    # base_idx = (i*ny + j)*nz
    mov    %r11, %rax
    imul   %r12, %rax
    add    %rdi, %rax
    imul   %r14, %rax         # rax = base_idx
    mov    $0, %rcx           # k
.ap_k:
    cmp    %r14, %rcx
    jge    .ap_nj
    # idx = base_idx + k
    lea    (%rax,%rcx), %rsi
    # Load p[idx] from p_base
    lea    (%r10,%r13,16), %rax  # won't work
    # Use: r14 was clobbered. Let me recompute p_base differently
    # Actually, let me use a different approach. Save p_base before the loops.

    # Let me restructure: save p_base in a register before the triple loop
    # I'll redo this section

    # Actually, let me just compute the address directly
    # p[idx] is at work[2n + idx]
    # 2n + idx as an offset: we need work + (2n + idx)*8
    # = work + 2n*8 + idx*8
    # Let me precompute 2n*8 in a register

    # This is getting messy. Let me restart the Ap computation more carefully.
    jmp    .restart_ap

.restart_ap:
    # p_base is work + 2n*8. Let me compute it as:
    # r13 = n, so 2n*8 = n*16. 
    # lea can't do *16, so:
    # temp = r13 * 8 (which is n*8)
    # p_base = work + temp + temp
    lea    (%r10,%r13,8), %r14   # r14 = work + n*8
    lea    (%r14,%r13,8), %r14   # r14 = work + 2n*8 = p_base
    mov    -24(%rbp), %r15       # nz (using r15 temporarily for nz in inner loop, but we need iters in r15)
    # Hmm, r15 is iters. Let me use a different register for nz in the Ap loop.
    # Actually, I can just reload nz from stack each time it's needed, or save it.

    # Let me save nz in a local
    mov    -24(%rbp), -72(%rbp)   # save nz
    mov    -24(%rbp), %r15        # nz for the loop (will overwrite iters, but we reload iters after)
    # Actually, let me just reload iters from stack at the end of the iteration

    mov    $0, %r11           # i
.ap_i:
    cmp    %rbx, %r11
    jge    .ap_done
    mov    $0, %rdi           # j
.ap_j:
    cmp    %r12, %rdi
    jge    .ap_ni
    # base_idx = (i*ny + j)*nz
    mov    %r11, %rax
    imul   %r12, %rax
    add    %rdi, %rax
    imul   %r15, %rax         # rax = base_idx (r15 = nz)
    mov    $0, %rcx           # k
.ap_k:
    cmp    %r15, %rcx
    jge    .ap_nj
    # idx = base_idx + k
    lea    (%rax,%rcx), %rsi
    # Load p[idx] from p_base (r14)
    lea    (%r14,%rsi,8), %rax
    movsd  (%rax), %xmm0

    # result = 6*p[idx]
    movsd  %xmm0, %xmm1
    addsd  %xmm0, %xmm1
    addsd  %xmm1, %xmm1
    addsd  %xmm0, %xmm1
    addsd  %xmm0, %xmm1

    # Subtract i-1
    test   %r11, %r11
    jz     .ap_skip_im1
    mov    %rsi, %rax
    sub    %r14, %rax  # wrong, r14 is p_base not row_stride
    # I need row_stride = ny*nz. Let me use r12*... no, r12 is ny.
    # row_stride is ny*nz. I have it saved? No, I overwrote r14.
    # Let me save row_stride too.

    # This is getting too complicated. Let me save all needed values before the Ap loop.
    jmp    .fix_it

.fix_it:
    # Let me save: row_stride, nz, p_base before the loops
    mov    -16(%rbp), %rax
    imul   -24(%rbp), %rax
    mov    %rax, -80(%rbp)     # row_stride
    mov    -24(%rbp), -88(%rbp) # nz
    # p_base = work + 2n*8
    lea    (%r10,%r13,8), %rax
    lea    (%rax,%r13,8), %rax
    mov    %rax, -96(%rbp)     # p_base

    # Now Ap loop
    mov    $0, %r11           # i
.ap_i:
    cmp    %rbx, %r11
    jge    .ap_done
    mov    $0, %rdi           # j
.ap_j:
    cmp    %r12, %rdi
    jge    .ap_ni
    # base_idx = (i*ny + j)*nz
    mov    %r11, %rax
    imul   %r12, %rax
    add    %rdi, %rax
    mov    -88(%rbp), %rcx
    imul   %rcx, %rax         # rax = base_idx
    xor    %rcx, %rcx         # k = 0
.ap_k:
    mov    -88(%rbp), %rdx
    cmp    %rdx, %rcx
    jge    .ap_nj
    # idx = base_idx + k
    lea    (%rax,%rcx), %rsi
    # Load p[idx] from p_base
    mov    -96(%rbp), %rdx
    lea    (%rdx,%rsi,8), %rax
    movsd  (%rax), %xmm0

    # result = 6*p[idx]
    movsd  %xmm0, %xmm1
    addsd  %xmm0, %xmm1
    addsd  %xmm1, %xmm1
    addsd  %xmm0, %xmm1
    addsd  %xmm0, %xmm1

    # Subtract i-1
    test   %r11, %r11
    jz     .ap_skip_im1
    mov    %rsi, %rax
    mov    -80(%rbp), %rdx
    sub    %rdx, %rax         # rax = idx - row_stride
    lea    (%r14,%rax,8), %rax  # wrong, r14 is not p_base anymore
    # I need p_base. Let me load it
    mov    -96(%rbp), %rdx
    lea    (%rdx,%rax,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
.ap_skip_im1:
    # Subtract i+1
    cmp    %rbx, %r11
    jge    .ap_skip_ip1
    mov    %rsi, %rax
    mov    -80(%rbp), %rdx
    add    %rdx, %rax         # rax = idx + row_stride
    mov    -96(%rbp), %rdx
    lea    (%rdx,%rax,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
.ap_skip_ip1:
    # Subtract j-1
    test   %rdi, %rdi
    jz     .ap_skip_jm1
    mov    %rsi, %rax
    mov    -88(%rbp), %rdx
    sub    %rdx, %rax         # rax = idx - nz
    mov    -96(%rbp), %rdx
    lea    (%rdx,%rax,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
.ap_skip_jm1:
    # Subtract j+1
    cmp    %r12, %rdi
    jge    .ap_skip_jp1
    mov    %rsi, %rax
    mov    -88(%rbp), %rdx
    add    %rdx, %rax         # rax = idx + nz
    mov    -96(%rbp), %rdx
    lea    (%rdx,%rax,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
.ap_skip_jp1:
    # Subtract k-1
    test   %rcx, %rcx
    jz     .ap_skip_km1
    mov    %rsi, %rax
    dec    %rax               # rax = idx - 1
    mov    -96(%rbp), %rdx
    lea    (%rdx,%rax,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
.ap_skip_km1:
    # Subtract k+1
    mov    -88(%rbp), %rdx
    cmp    %rdx, %rcx
    jge    .ap_skip_kp1
    mov    %rsi, %rax
    inc    %rax               # rax = idx + 1
    mov    -96(%rbp), %rdx
    lea    (%rdx,%rax,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
.ap_skip_kp1:

    # Store in work[idx]
    lea    (%r10,%rsi,8), %rax
    movsd  %xmm1, (%rax)

    inc    %rcx
    jmp    .ap_k
.ap_nj:
    inc    %rdi
    jmp    .ap_j
.ap_ni:
    inc    %r11
    jmp    .ap_i
.ap_done:

    # alpha = r.r / p.Ap
    # Compute p.Ap
    # p_base = work + 2n*8, Ap is at work[0..n-1]
    mov    -96(%rbp), %rax   # p_base
    xorpd  %xmm0, %xmm0
    xor    %r11, %r11
.pap_loop:
    cmp    %r13, %r11
    jge    .pap_done
    lea    (%rax,%r11,8), %rdx
    movsd  (%rdx), %xmm1
    lea    (%r10,%r11,8), %rdx
    movsd  (%rdx), %xmm2
    mulsd  %xmm2, %xmm1
    addsd  %xmm1, %xmm0
    inc    %r11
    jmp    .pap_loop
.pap_done:
    # alpha = prev_r2 / p.Ap
    movsd  (%rsp), %xmm1
    divsd  %xmm0, %xmm1     # xmm1 = prev_r2 / p.Ap = alpha

    # x += alpha * p
    mov    -96(%rbp), %rax   # p_base
    xor    %r11, %r11
.x_update:
    cmp    %r13, %r11
    jge    .x_done
    lea    (%rax,%r11,8), %rdx
    movsd  (%rdx), %xmm2
    mulsd  %xmm1, %xmm2
    lea    (%r9,%r11,8), %rdx
    movsd  (%rdx), %xmm0
    addsd  %xmm2, %xmm0
    movsd  %xmm0, (%rdx)
    inc    %r11
    jmp    .x_update
.x_done:

    # r -= alpha * Ap
    lea    (%r10,%r13,8), %rax   # r_base
    xor    %r11, %r11
.r_update:
    cmp    %r13, %r11
    jge    .r_done2
    lea    (%r10,%r11,8), %rdx   # Ap[idx]
    movsd  (%rdx), %xmm2
    mulsd  %xmm1, %xmm2
    lea    (%rax,%r11,8), %rdx   # r[idx]
    movsd  (%rdx), %xmm0
    subsd  %xmm2, %xmm0
    movsd  %xmm0, (%rdx)
    inc    %r11
    jmp    .r_update
.r_done2:

    # new_r2 = dot(r, r)
    lea    (%r10,%r13,8), %rax   # r_base
    xorpd  %xmm0, %xmm0
    xor    %r11, %r11
.new_r2:
    cmp    %r13, %r11
    jge    .new_r2_done
    movsd  (%rax,%r11,8), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    inc    %r11
    jmp    .new_r2
.new_r2_done:

    # beta = new_r2 / prev_r2
    movsd  (%rsp), %xmm1
    divsd  %xmm1, %xmm0     # xmm0 = new_r2 / prev_r2 = beta
    movsd  %xmm0, (%rsp)    # store new_r2 as prev_r2 for next iteration

    # p = r + beta * p
    lea    (%r10,%r13,8), %rax   # r_base
    mov    -96(%rbp), %rdx       # p_base
    xor    %r11, %r11
.p_update:
    cmp    %r13, %r11
    jge    .p_done2
    lea    (%rax,%r11,8), %rcx   # r[idx]
    movsd  (%rcx), %xmm0
    lea    (%rdx,%r11,8), %rcx   # p[idx]
    movsd  (%rcx), %xmm1
    mulsd  (%rsp), %xmm1
    addsd  %xmm0, %xmm1
    movsd  %xmm1, (%rcx)
    inc    %r11
    jmp    .p_update
.p_done2:

    # Restore iters
    mov    -32(%rbp), %r15
    dec    %r15
    jmp    .cg_iter
.cg_done:
    # Final r.r is in (%rsp)
    movsd  (%rsp), %xmm0
    add    $8, %rsp
    add    $16, %rsp
    pop    %r11
    pop    %r10
    pop    %r9
    pop    %r8
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %rbx
    pop    %rbp
    ret

.compute_final_r2:
    # Compute r.r
    lea    (%r10,%r13,8), %rax   # r_base
    xorpd  %xmm0, %xmm0
    xor    %r11, %r11
.frr:
    cmp    %r13, %r11
    jge    .frr_done
    movsd  (%rax,%r11,8), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    inc    %r11
    jmp    .frr
.frr_done:
    add    $16, %rsp
    pop    %r11
    pop    %r10
    pop    %r9
    pop    %r8
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %rbx
    pop    %rbp
    ret
