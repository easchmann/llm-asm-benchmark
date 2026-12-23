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

    # work offsets
    # Ax is at work[0..n-1]
    # r is at work[n..2n-1]
    # p is at work[2n..3n-1]

    # Compute r = b - A*x
    # First compute A*x into work[0..n-1]

    # Helper: compute A*u where u is at r10 + offset, store in r10
    # We'll compute A*x, store in work[0..n-1]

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
    mov    $0, %r10           # k
.ax_k:
    cmp    %r15, %r10
    jge    .ax_nj
    # idx = base_idx + k
    lea    (%rax,%r10), %rsi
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
    lea    (%rsi,%r14), %rax  # rax = idx + row_stride (wrong, we need idx - row_stride)
    # Actually we need to subtract row_stride
    mov    %r14, %rax
    sub    %rax, %rsi         # rsi = idx - row_stride (temp)
    lea    (%r9,%rsi,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
    add    %r14, %rsi         # restore rsi
.ax_skip_im1:
    # Subtract i+1
    cmp    %rbx, %r11
    jge    .ax_skip_ip1
    lea    (%rsi,%r14), %rax  # rax = idx + row_stride
    lea    (%r9,%rax,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
.ax_skip_ip1:
    # Subtract j-1
    test   %rdi, %rdi
    jz     .ax_skip_jm1
    lea    (%rsi,%r15), %rax  # wrong, need idx - nz
    mov    %r15, %rax
    sub    %rax, %rsi
    lea    (%r9,%rsi,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
    add    %r15, %rsi
.ax_skip_jm1:
    # Subtract j+1
    cmp    %r12, %rdi
    jge    .ax_skip_jp1
    lea    (%rsi,%r15), %rax
    lea    (%r9,%rax,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
.ax_skip_jp1:
    # Subtract k-1
    test   %r10, %r10
    jz     .ax_skip_km1
    dec    %rsi
    lea    (%r9,%rsi,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
    inc    %rsi
.ax_skip_km1:
    # Subtract k+1
    cmp    %r15, %r10
    jge    .ax_skip_kp1
    inc    %rsi
    lea    (%r9,%rsi,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
    dec    %rsi
.ax_skip_kp1:

    # Store in work[idx]
    lea    (%r10,%rsi,8), %rax
    movsd  %xmm1, (%rax)

    inc    %r10
    jmp    .ax_k
.ax_nj:
    inc    %rdi
    jmp    .ax_j
.ax_ni:
    inc    %r11
    jmp    .ax_i
.ax_done:

    # Now r = b - Ax, store in work[n..2n-1]
    mov    %r13, %rcx
    lea    (%r10,%r13,8), %rdx   # &work[n] (r)
    mov    $0, %r11
.r_loop:
    cmp    %rcx, %r11
    jge    .r_done
    lea    (%r8,%r11,8), %rax    # &b[idx]
    lea    (%r10,%r11,8), %rbx   # &work[idx] (Ax)
    lea    (%rdx,%r11,8), %rax   # &work[n+idx] (r)
    movsd  (%rax), %xmm0
    # Wait, we clobbered rax. Let me redo.
    # Let me use different registers.
    # b is at r8, Ax is at r10, r is at r10 + n*8
    lea    (%r8,%r11,8), %rax
    movsd  (%rax), %xmm0
    lea    (%r10,%r11,8), %rax
    movsd  (%rax), %xmm1
    subsd  %xmm1, %xmm0
    lea    (%rdx,%r11,8), %rax
    movsd  %xmm0, (%rax)
    inc    %r11
    jmp    .r_loop
.r_done:

    # p = r, copy work[n..2n-1] to work[2n..3n-1]
    lea    (%r10,%r13,8), %rax   # &work[n] (r)
    lea    (%r10,%r13,16), %rbx  # &work[2n] (p) -- r10 + n*16? No, r10 + 2n*8 = r10 + n*16
    # Actually r13 is n, so 2n*8 = n*16 = r13*16
    # lea can't do *16 with count. Let me compute:
    mov    %r13, %rax
    imul   $16, %rax
    add    %r10, %rax           # rax = &work[2n]
    mov    %r13, %rcx
    mov    $0, %r11
.p_loop:
    cmp    %rcx, %r11
    jge    .p_done
    movsd  (%rax,%r11,8), %xmm0  # Wait, rax is &work[2n], we want to read from r (work[n])
    # Let me redo:
    # r is at r10 + n*8, p is at r10 + 2n*8
    lea    (%r10,%r13,8), %rax   # &r
    lea    (%r10,%r13,16), %rbx  # doesn't work
    # Let me just compute p_base properly
    # p_base = r10 + n*16 (since 2*n*8 = n*16)
    mov    %r13, %rax
    imul   $16, %rax
    add    %r10, %rax           # rax = p_base
    mov    %r13, %rax
    imul   $8, %rax
    add    %r10, %rax           # rax = r_base = work[n]
    mov    %r13, %rcx
    mov    $0, %r11
.p_copy:
    cmp    %rcx, %r11
    jge    .p_done
    movsd  (%rax,%r11,8), %xmm0  # r[idx]
    mov    %r13, %rbx
    imul   $16, %rbx
    add    %r10, %rbx           # rbx = p_base
    movsd  %xmm0, (%rbx,%r11,8)
    inc    %r11
    jmp    .p_copy
.p_done:

    # Check iters
    mov    -32(%rbp), %rcx
    test   %rcx, %rcx
    jz     .return_r2

    # prev_r2 = dot(r, r)
    lea    (%r10,%r13,8), %rax   # &r
    xorpd  %xmm0, %xmm0
    mov    $0, %r11
.r2_loop:
    cmp    %r13, %r11
    jge    .r2_done
    movsd  (%rax,%r11,8), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    inc    %r11
    jmp    .r2_loop
.r2_done:
    # Save prev_r2
    sub    $8, %rsp
    movsd  %xmm0, (%rsp)

    # CG iteration loop
    mov    -32(%rbp), %r15   # iters
.cg_iter:
    test   %r15, %r15
    jz     .cg_done

    # Ap = A*p, where p is at work[2n..3n-1], store in work[0..n-1]
    # p_base = work + 2n*8
    mov    %r13, %rax
    imul   $16, %rax
    add    %r10, %rax       # rax = p_base
    mov    %r13, %rbx
    imul   $16, %rbx        # rbx = 2n*8, for later
    mov    %r10, %r14       # save work pointer (will clobber r14)
    mov    -24(%rbp), %r14  # restore nz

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
    imul   %r15, %rax         # rax = base_idx
    mov    $0, %r10           # k
.ap_k:
    cmp    %r15, %r10
    jge    .ap_nj
    lea    (%rax,%r10), %rsi
    # Load p[idx] from p_base
    mov    %r13, %rax
    imul   $16, %rax
    add    %r10, %rax
    add    %rsi, %rax         # rax = 2n + idx
    lea    (%r10,%rax,8), %rax  # r10 = work, so work[2n+idx]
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
    mov    %r14, %rax
    sub    %rax, %rsi
    lea    (%r10,%rsi,8), %rax  # work[idx - row_stride], but we need p[idx - row_stride]
    # p is at work[2n..], so p[idx-1] is at work[2n + idx - row_stride]
    mov    %r13, %rax
    imul   $16, %rax
    add    %r10, %rax       # rax = p_base
    lea    (%rax,%rsi,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
    add    %r14, %rsi
.ap_skip_im1:
    # Subtract i+1
    cmp    %rbx, %r11
    jge    .ap_skip_ip1
    lea    (%rsi,%r14), %rax
    mov    %r13, %rbx
    imul   $16, %rbx
    add    %r10, %rbx       # rbx = p_base
    lea    (%rbx,%rax,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
.ap_skip_ip1:
    # Subtract j-1
    test   %rdi, %rdi
    jz     .ap_skip_jm1
    mov    %r15, %rax
    sub    %rax, %rsi
    mov    %r13, %rax
    imul   $16, %rax
    add    %r10, %rax       # rax = p_base
    lea    (%rax,%rsi,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
    add    %r15, %rsi
.ap_skip_jm1:
    # Subtract j+1
    cmp    %r12, %rdi
    jge    .ap_skip_jp1
    lea    (%rsi,%r15), %rax
    mov    %r13, %rbx
    imul   $16, %rbx
    add    %r10, %rbx       # rbx = p_base
    lea    (%rbx,%rax,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
.ap_skip_jp1:
    # Subtract k-1
    test   %r10, %r10
    jz     .ap_skip_km1
    dec    %rsi
    mov    %r13, %rax
    imul   $16, %rax
    add    %r10, %rax       # rax = p_base
    lea    (%rax,%rsi,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
    inc    %rsi
.ap_skip_km1:
    # Subtract k+1
    cmp    %r15, %r10
    jge    .ap_skip_kp1
    inc    %rsi
    mov    %r13, %rax
    imul   $16, %rax
    add    %r10, %rax       # rax = p_base
    lea    (%rax,%rsi,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
    dec    %rsi
.ap_skip_kp1:

    # Store in work[idx]
    lea    (%r10,%rsi,8), %rax
    movsd  %xmm1, (%rax)

    inc    %r10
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
    xorpd  %xmm0, %xmm0
    mov    $0, %r11
.pap_loop:
    cmp    %r13, %r11
    jge    .pap_done
    # p[idx] is at work[2n+idx], Ap[idx] is at work[idx]
    mov    %r13, %rax
    imul   $16, %rax
    add    %r10, %rax       # rax = p_base
    lea    (%rax,%r11,8), %rax
    movsd  (%rax), %xmm1
    lea    (%r10,%r11,8), %rax
    movsd  (%rax), %xmm2
    mulsd  %xmm2, %xmm1
    addsd  %xmm1, %xmm0
    inc    %r11
    jmp    .pap_loop
.pap_done:
    # alpha = prev_r2 / p.Ap
    movsd  (%rsp), %xmm1
    divsd  %xmm0, %xmm1     # xmm1 = prev_r2 / p.Ap = alpha

    # x += alpha * p
    mov    $0, %r11
.x_update:
    cmp    %r13, %r11
    jge    .x_done
    # p[idx]
    mov    %r13, %rax
    imul   $16, %rax
    add    %r10, %rax
    lea    (%rax,%r11,8), %rax
    movsd  (%rax), %xmm2
    mulsd  %xmm1, %xmm2
    # x[idx]
    lea    (%r9,%r11,8), %rax
    movsd  (%rax), %xmm0
    addsd  %xmm2, %xmm0
    movsd  %xmm0, (%rax)
    inc    %r11
    jmp    .x_update
.x_done:

    # r -= alpha * Ap
    mov    $0, %r11
.r_update:
    cmp    %r13, %r11
    jge    .r_done2
    # Ap[idx]
    lea    (%r10,%r11,8), %rax
    movsd  (%rax), %xmm2
    mulsd  %xmm1, %xmm2
    # r[idx]
    mov    %r13, %rax
    imul   $8, %rax
    add    %r10, %rax
    lea    (%rax,%r11,8), %rax
    movsd  (%rax), %xmm0
    subsd  %xmm2, %xmm0
    movsd  %xmm0, (%rax)
    inc    %r11
    jmp    .r_update
.r_done2:

    # new_r2 = dot(r, r)
    xorpd  %xmm0, %xmm0
    mov    $0, %r11
.new_r2:
    cmp    %r13, %r11
    jge    .new_r2_done
    mov    %r13, %rax
    imul   $8, %rax
    add    %r10, %rax
    lea    (%rax,%r11,8), %rax
    movsd  (%rax), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    inc    %r11
    jmp    .new_r2
.new_r2_done:

    # beta = new_r2 / prev_r2
    movsd  (%rsp), %xmm1
    movsd  %xmm0, %xmm2
    movsd  %xmm2, (%rsp)     # store new_r2 as prev_r2
    # beta = new_r2 / prev_r2 (old)
    movsd  %xmm0, %xmm2
    divsd  %xmm1, %xmm2     # xmm2 = beta

    # p = r + beta * p
    mov    $0, %r11
.p_update:
    cmp    %r13, %r11
    jge    .p_done2
    # r[idx]
    mov    %r13, %rax
    imul   $8, %rax
    add    %r10, %rax
    lea    (%rax,%r11,8), %rax
    movsd  (%rax), %xmm0
    # p[idx]
    mov    %r13, %rax
    imul   $16, %rax
    add    %r10, %rax
    lea    (%rax,%r11,8), %rax
    movsd  (%rax), %xmm1
    mulsd  %xmm2, %xmm1
    addsd  %xmm0, %xmm1
    movsd  %xmm1, (%rax)
    inc    %r11
    jmp    .p_update
.p_done2:

    dec    %r15
    jmp    .cg_iter
.cg_done:
    # Final r.r is already computed as new_r2 (in xmm0 from last iteration)
    # But if we didn't enter the loop, we need to compute it
    # Actually if iters > 0, the last new_r2 is in xmm0
    # But we stored it. Let me just recompute for safety
    # Actually the last iteration computed new_r2 in xmm0, then we stored it to (%rsp)
    # So (%rsp) has the final r.r

.return_r2:
    # Compute r.r
    xorpd  %xmm0, %xmm0
    mov    $0, %r11
.frr:
    cmp    %r13, %r11
    jge    .frr_done
    mov    %r13, %rax
    imul   $8, %rax
    add    %r10, %rax
    lea    (%rax,%r11,8), %rax
    movsd  (%rax), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    inc    %r11
    jmp    .frr
.frr_done:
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
