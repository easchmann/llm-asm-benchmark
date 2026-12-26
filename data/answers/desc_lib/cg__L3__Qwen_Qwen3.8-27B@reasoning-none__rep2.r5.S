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
    sub    $8, %rsp

    # Parameters (System V AMD64 ABI)
    # rdi = nx, rsi = ny, rdx = nz, rcx = iters
    # r8 = b, r9 = x, r10 = work

    mov    %rdi, %r11         # r11 = nx
    mov    %rsi, %r12         # r12 = ny
    mov    %rdx, %r13         # r13 = nz
    mov    %rcx, %r14         # r14 = iters

    # Compute n = nx * ny * nz
    mov    %r11, %rax
    imul   %r12, %rax
    imul   %r13, %rax
    mov    %rax, %rbx         # rbx = n

    # row_stride = ny * nz
    mov    %r12, %rax
    imul   %r13, %rax
    mov    %rax, %r15         # r15 = row_stride

    # Pointers
    # r8 = b, r9 = x, r10 = work

    # work layout:
    # work[0 .. n-1]       : Ap (or Ax for initial)
    # work[n .. 2n-1]      : r
    # work[2n .. 3n-1]     : p

    # Compute Ax, store in work[0..n-1]
    xor    %rax, %rax         # i = 0
.ax_i_loop:
    cmp    %r11, %rax
    jge    .ax_done
    xor    %rcx, %rcx         # j = 0
.ax_j_loop:
    cmp    %r12, %rcx
    jge    .ax_next_i
    # base_idx = (i * ny + j) * nz
    mov    %rax, %rdx
    imul   %r12, %rdx
    add    %rcx, %rdx
    imul   %r13, %rdx         # rdx = base_idx
    xor    %r8, %r8           # k = 0  -- wait, r8 is b. Use rsi? No, rsi is caller-saved.
    # Use rcx? No, rcx is j. Use rdx? No, rdx is base_idx.
    # Use a different register. Let's use rsi temporarily, but it's caller-saved and we already pushed it.
    # Actually, we pushed r8, r9, r10, r11. We can use rsi.
    xor    %rsi, %rsi         # k = 0
.ax_k_loop:
    cmp    %r13, %rsi
    jge    .ax_next_j
    # idx = base_idx + k
    lea    (%rdx,%rsi), %r9   # r9 is x, we need to save it. Let's use a different reg.
    # Let's use rax for base, and compute idx differently.
    # Actually, let me restructure to use r15 for base_idx and a temp for idx.

    # Let me restart this more carefully. I'll use a cleaner approach.
    jmp    .ax_redo

.ax_redo:
    # Let me redo the Ax computation cleanly.
    # i is in rax, j in rcx, k in rsi
    # base_idx = (i*ny + j)*nz is in rdx
    # idx = rdx + rsi

    # Load u[idx] from x (r9)
    lea    (%r9,%rdx,8), %rax
    add    %rsi, %rax
    lea    (%rax,%rsi,8), %rax  # no, that's wrong. idx is already an element index.
    # x + idx * 8
    mov    %rdx, %rax
    add    %rsi, %rax         # rax = idx
    lea    (%r9,%rax,8), %rax
    movsd  (%rax), %xmm0

    # result = 6 * u[idx]
    movsd  %xmm0, %xmm1
    addsd  %xmm0, %xmm1
    addsd  %xmm1, %xmm1
    addsd  %xmm0, %xmm1
    addsd  %xmm0, %xmm1

    # idx is in rax (we clobbered it). Let me recompute or save.
    # Save idx in rbx? No, rbx is n. Let me use a stack slot or recompute.
    # Recompute: idx = base_idx + k = rdx + rsi
    mov    %rdx, %rax
    add    %rsi, %rax         # rax = idx

    # i-1
    test   %rax, %rax
    # Actually, i-1 means checking i==0, which is rax (the outer i loop variable)
    # Wait, I'm confusing myself. Let me use distinct variables.

    # Let me restart with a clear register plan for the Ax loop:
    # rax = i
    # rcx = j  
    # rsi = k
    # rdx = base_idx = (i*ny + j)*nz
    # r8  = idx = base_idx + k (temp)
    # r9  = x pointer
    # r10 = work pointer
    # r11 = nx
    # r12 = ny
    # r13 = nz
    # r15 = row_stride

    mov    %r11, %rax         # i = 0
    jmp    .ax_i_loop2

.ax_i_loop2:
    cmp    %r11, %rax         # if i >= nx, done
    jge    .ax_done2
    xor    %rcx, %rcx         # j = 0
.ax_j_loop2:
    cmp    %r12, %rcx
    jge    .ax_next_i2
    # base_idx = (i*ny + j)*nz
    mov    %rax, %rdx
    imul   %r12, %rdx
    add    %rcx, %rdx
    imul   %r13, %rdx         # rdx = base_idx
    xor    %rsi, %rsi         # k = 0
.ax_k_loop2:
    cmp    %r13, %rsi
    jge    .ax_next_j2
    # idx = base_idx + k
    mov    %rdx, %r8
    add    %rsi, %r8          # r8 = idx

    # Load u[idx] from x
    lea    (%r9,%r8,8), %rax
    movsd  (%rax), %xmm0

    # result = 6 * u[idx]
    movsd  %xmm0, %xmm1
    addsd  %xmm0, %xmm1
    addsd  %xmm1, %xmm1
    addsd  %xmm0, %xmm1
    addsd  %xmm0, %xmm1

    # i-1 neighbor
    test   %rax, %rax         # wait, rax is the address. I need to check i==0, which is the outer loop var.
    # The outer i loop variable was in rax at the top of the i-loop. Let me save it.
    # This is getting messy. Let me just check if idx < row_stride for i-1.
    # i-1 exists iff idx >= row_stride
    mov    %r8, %rax
    cmp    %r15, %rax         # if idx < row_stride, no i-1
    jae    .ax_do_im1
    jmp    .ax_skip_im1
.ax_do_im1:
    sub    %r15, %r8          # r8 = idx - row_stride
    lea    (%r9,%r8,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
    # Restore r8 = idx
    add    %r15, %r8
.ax_skip_im1:

    # i+1 neighbor
    mov    %r8, %rax
    cmp    %r15, %rax         # Hmm, this isn't right either.
    # i+1 exists iff (i+1) < nx, i.e., i < nx-1
    # Equivalent to: idx + row_stride < n
    # Or: idx < n - row_stride
    # n is in rbx. n - row_stride = rbx - r15
    mov    %rbx, %rax
    sub    %r15, %rax         # rax = n - row_stride
    cmp    %rax, %r8          # if idx < n - row_stride, i+1 exists
    jb     .ax_do_ip1
    jmp    .ax_skip_ip1
.ax_do_ip1:
    mov    %r8, %rax
    add    %r15, %rax         # rax = idx + row_stride
    lea    (%r9,%rax,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
.ax_skip_ip1:

    # j-1 neighbor: exists iff idx >= nz (i.e., k >= 0 and j > 0)
    # j > 0 iff idx >= nz is not quite right. j > 0 iff (idx / nz) % ny > 0
    # Simpler: j-1 exists iff idx - nz >= 0 AND the j-1 point is in the same i-slab
    # Actually, j-1 exists iff j > 0, which means idx >= nz is necessary but not sufficient
    # (it's sufficient if we're not at i boundary... no, j-1 just means decrement j by 1)
    # idx - nz is the j-1 neighbor IF j > 0.
    # j > 0 iff (idx % (ny*nz)) >= nz
    # Simpler check: j > 0 iff (idx / nz) % ny > 0
    # But we can just check: if j > 0. We have j in rcx.
    test   %rcx, %rcx
    jz     .ax_skip_jm1
    mov    %r8, %rax
    sub    %r13, %rax         # rax = idx - nz
    lea    (%r9,%rax,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
.ax_skip_jm1:

    # j+1 neighbor: exists iff j < ny-1
    dec    %rcx               # save j, check j+1 < ny
    cmp    %r12, %rcx         # if j+1 >= ny, no j+1... wait, rcx was j. j+1 < ny means j < ny-1
    # Let me use: j < ny - 1
    inc    %rcx               # restore j
    # j < ny - 1 iff j+1 <= ny-1 iff j+1 < ny
    # Equivalent: idx + nz is valid and in same i-slab
    # Simpler: j < ny-1
    # ny-1 = r12 - 1
    dec    %rcx               # j-1
    inc    %rcx               # back to j
    # Let me just: if j+1 < ny
    mov    %rcx, %rax
    inc    %rax               # rax = j+1
    cmp    %r12, %rax
    jae    .ax_skip_jp1
    mov    %r8, %rax
    add    %r13, %rax         # rax = idx + nz
    lea    (%r9,%rax,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
.ax_skip_jp1:

    # k-1 neighbor: exists iff k > 0
    test   %rsi, %rsi
    jz     .ax_skip_km1
    mov    %r8, %rax
    dec    %rax               # rax = idx - 1
    lea    (%r9,%rax,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
.ax_skip_km1:

    # k+1 neighbor: exists iff k < nz-1
    mov    %rsi, %rax
    inc    %rax               # rax = k+1
    cmp    %r13, %rax
    jae    .ax_skip_kp1
    mov    %r8, %rax
    inc    %rax               # rax = idx + 1
    lea    (%r9,%rax,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
.ax_skip_kp1:

    # Store result in work[idx]
    lea    (%r10,%r8,8), %rax
    movsd  %xmm1, (%rax)

    inc    %rsi
    jmp    .ax_k_loop2
.ax_next_j2:
    inc    %rcx
    jmp    .ax_j_loop2
.ax_next_i2:
    inc    %rax
    jmp    .ax_i_loop2
.ax_done2:

    # r = b - Ax, store in work[n..2n-1]
    # r_base = work + n*8
    lea    (%r10,%rbx,8), %r12  # r12 = r_base... but r12 is ny. Let me use a different reg.
    # I've been clobbering. Let me save r_base in a local.
    lea    (%r10,%rbx,8), %rax  # rax = r_base
    mov    %rax, -16(%rbp)      # save r_base

    xor    %rcx, %rcx
.r_loop:
    cmp    %rbx, %rcx
    jge    .r_done
    lea    (%r8,%rcx,8), %rdx    # &b[rcx]  -- r8 is b? No, r8 was used for idx. Let me reload b.
    # b is in the original r8. But I clobbered r8. Let me reload from the original push.
    # Actually, I pushed r8 at the start. Let me reload it.
    # Hmm, this is a mess. Let me restart with a cleaner approach.

    jmp    .restart_clean

.restart_clean:
    # Let me redo everything with a clean register allocation from the start.

    # I'll use:
    # %rax, %rcx, %rdx, %rsi, %rdi : scratch
    # %r8, %r9, %r10, %r11 : preserved (pushed)
    # %rbx, %r12, %r13, %r14, %r15 : preserved (pushed)
    # %xmm0-%xmm3 : scratch

    # Reload parameters
    mov    8(%rbp), %r11        # nx
    mov    16(%rbp), %r12       # ny
    mov    24(%rbp), %r13       # nz
    mov    32(%rbp), %r14       # iters

    # n = nx*ny*nz
    mov    %r11, %rax
    imul   %r12, %rax
    imul   %r13, %rax
    mov    %rax, %rbx           # rbx = n

    # row_stride = ny*nz
    mov    %r12, %rax
    imul   %r13, %rax
    mov    %rax, %r15           # r15 = row_stride

    # Reload pointers
    mov    40(%rbp), %r8        # b
    mov    48(%rbp), %r9        # x
    mov    56(%rbp), %r10       # work

    # r_base = work + n*8
    lea    (%r10,%rbx,8), %rax
    mov    %rax, 64(%rbp)       # save r_base
    # p_base = work + 2n*8
    lea    (%r10,%rbx,8), %rax
    lea    (%rax,%rbx,8), %rax
    mov    %rax, 72(%rbp)       # save p_base

    # Compute Ax, store in work[0..n-1]
    xor    %rax, %rax           # i = 0
.ax_i3:
    cmp    %r11, %rax
    jge    .ax_done3
    xor    %rcx, %rcx           # j = 0
.ax_j3:
    cmp    %r12, %rcx
    jge    .ax_next_i3
    # base_idx = (i*ny + j)*nz
    mov    %rax, %rdx
    imul   %r12, %rdx
    add    %rcx, %rdx
    imul   %r13, %rdx           # rdx = base_idx
    xor    %rsi, %rsi           # k = 0
.ax_k3:
    cmp    %r13, %rsi
    jge    .ax_next_j3
    # idx = base_idx + k
    mov    %rdx, %r11
    add    %rsi, %r11           # r11 = idx (temp, will restore nx later)

    # Load u[idx] from x
    lea    (%r9,%r11,8), %rdx
    movsd  (%rdx), %xmm0

    # result = 6 * u[idx]
    movsd  %xmm0, %xmm1
    addsd  %xmm0, %xmm1
    addsd  %xmm1, %xmm1
    addsd  %xmm0, %xmm1
    addsd  %xmm0, %xmm1

    # i-1: exists iff idx >= row_stride
    mov    %r11, %rax
    cmp    %r15, %rax
    jb     .ax_skip_im1_3
    mov    %r11, %rax
    sub    %r15, %rax
    lea    (%r9,%rax,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
.ax_skip_im1_3:

    # i+1: exists iff idx < n - row_stride
    mov    %rbx, %rax
    sub    %r15, %rax           # rax = n - row_stride
    mov    %r11, %rdx
    cmp    %rax, %rdx
    jae    .ax_skip_ip1_3
    mov    %r11, %rax
    add    %r15, %rax
    lea    (%r9,%rax,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
.ax_skip_ip1_3:

    # j-1: exists iff j > 0 (rcx > 0)
    test   %rcx, %rcx
    jz     .ax_skip_jm1_3
    mov    %r11, %rax
    sub    %r13, %rax
    lea    (%r9,%rax,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
.ax_skip_jm1_3:

    # j+1: exists iff j < ny-1 (rcx < r12-1)
    mov    %rcx, %rax
    inc    %rax                 # rax = j+1
    cmp    %r12, %rax
    jae    .ax_skip_jp1_3
    mov    %r11, %rax
    add    %r13, %rax
    lea    (%r9,%rax,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
.ax_skip_jp1_3:

    # k-1: exists iff k > 0 (rsi > 0)
    test   %rsi, %rsi
    jz     .ax_skip_km1_3
    mov    %r11, %rax
    dec    %rax
    lea    (%r9,%rax,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
.ax_skip_km1_3:

    # k+1: exists iff k < nz-1 (rsi < r13-1)
    mov    %rsi, %rax
    inc    %rax                 # rax = k+1
    cmp    %r13, %rax
    jae    .ax_skip_kp1_3
    mov    %r11, %rax
    inc    %rax
    lea    (%r9,%rax,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
.ax_skip_kp1_3:

    # Store in work[idx]
    lea    (%r10,%r11,8), %rax
    movsd  %xmm1, (%rax)

    inc    %rsi
    jmp    .ax_k3
.ax_next_j3:
    inc    %rcx
    jmp    .ax_j3
.ax_next_i3:
    inc    %rax
    jmp    .ax_i3
.ax_done3:

    # Restore nx
    mov    8(%rbp), %r11

    # r = b - Ax
    mov    64(%rbp), %rax       # r_base
    xor    %rcx, %rcx
.r_loop3:
    cmp    %rbx, %rcx
    jge    .r_done3
    lea    (%r8,%rcx,8), %rdx   # &b[rcx]
    movsd  (%rdx), %xmm0
    lea    (%r10,%rcx,8), %rdx  # &work[rcx] (Ax)
    movsd  (%rdx), %xmm1
    subsd  %xmm1, %xmm0
    lea    (%rax,%rcx,8), %rdx  # &r[rcx]
    movsd  %xmm0, (%rdx)
    inc    %rcx
    jmp    .r_loop3
.r_done3:

    # p = r
    mov    64(%rbp), %rax       # r_base
    mov    72(%rbp), %rdx       # p_base
    xor    %rcx, %rcx
.p_copy3:
    cmp    %rbx, %rcx
    jge    .p_done3
    lea    (%rax,%rcx,8), %rsi
    movsd  (%rsi), %xmm0
    lea    (%rdx,%rcx,8), %rsi
    movsd  %xmm0, (%rsi)
    inc    %rcx
    jmp    .p_copy3
.p_done3:

    # Check if iters == 0
    mov    32(%rbp), %rcx
    test   %rcx, %rcx
    jz     .final_r2

    # prev_r2 = dot(r, r)
    mov    64(%rbp), %rax       # r_base
    xorpd  %xmm0, %xmm0
    xor    %rcx, %rcx
.r2_loop:
    cmp    %rbx, %rcx
    jge    .r2_done
    lea    (%rax,%rcx,8), %rdx
    movsd  (%rdx), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    inc    %rcx
    jmp    .r2_loop
.r2_done:
    movsd  %xmm0, 80(%rbp)     # save prev_r2

    # CG iteration loop
    mov    32(%rbp), %r14       # r14 = iters

.cg_iter:
    test   %r14, %r14
    jz     .cg_done

    # Ap = A*p, where p is at work[2n..3n-1]
    mov    72(%rbp), %r12       # r12 = p_base (temp, will restore ny)
    xor    %rax, %rax           # i = 0
.ap_i:
    cmp    %r11, %rax
    jge    .ap_done
    xor    %rcx, %rcx           # j = 0
.ap_j:
    cmp    16(%rbp), %rcx       # j < ny
    jge    .ap_next_i
    # base_idx = (i*ny + j)*nz
    mov    %rax, %rdx
    imul   16(%rbp), %rdx
    add    %rcx, %rdx
    imul   24(%rbp), %rdx       # rdx = base_idx
    xor    %rsi, %rsi           # k = 0
.ap_k:
    cmp    24(%rbp), %rsi       # k < nz
    jge    .ap_next_j
    # idx = base_idx + k
    mov    %rdx, %r8
    add    %rsi, %r8            # r8 = idx

    # Load p[idx] from p_base
    lea    (%r12,%r8,8), %rax
    movsd  (%rax), %xmm0

    # result = 6 * p[idx]
    movsd  %xmm0, %xmm1
    addsd  %xmm0, %xmm1
    addsd  %xmm1, %xmm1
    addsd  %xmm0, %xmm1
    addsd  %xmm0, %xmm1

    # i-1: idx >= row_stride
    mov    %r8, %rax
    cmp    %r15, %rax
    jb     .ap_skip_im1
    mov    %r8, %rax
    sub    %r15, %rax
    lea    (%r12,%rax,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
.ap_skip_im1:

    # i+1: idx < n - row_stride
    mov    %rbx, %rax
    sub    %r15, %rax
    mov    %r8, %rdx
    cmp    %rax, %rdx
    jae    .ap_skip_ip1
    mov    %r8, %rax
    add    %r15, %rax
    lea    (%r12,%rax,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
.ap_skip_ip1:

    # j-1: j > 0
    test   %rcx, %rcx
    jz     .ap_skip_jm1
    mov    %r8, %rax
    sub    24(%rbp), %rax
    lea    (%r12,%rax,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
.ap_skip_jm1:

    # j+1: j < ny-1
    mov    %rcx, %rax
    inc    %rax
    cmp    16(%rbp), %rax
    jae    .ap_skip_jp1
    mov    %r8, %rax
    add    24(%rbp), %rax
    lea    (%r12,%rax,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
.ap_skip_jp1:

    # k-1: k > 0
    test   %rsi, %rsi
    jz     .ap_skip_km1
    mov    %r8, %rax
    dec    %rax
    lea    (%r12,%rax,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
.ap_skip_km1:

    # k+1: k < nz-1
    mov    %rsi, %rax
    inc    %rax
    cmp    24(%rbp), %rax
    jae    .ap_skip_kp1
    mov    %r8, %rax
    inc    %rax
    lea    (%r12,%rax,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
.ap_skip_kp1:

    # Store in work[idx]
    lea    (%r10,%r8,8), %rax
    movsd  %xmm1, (%rax)

    inc    %rsi
    jmp    .ap_k
.ap_next_j:
    inc    %rcx
    jmp    .ap_j
.ap_next_i:
    inc    %rax
    jmp    .ap_i
.ap_done:

    # alpha = prev_r2 / dot(p, Ap)
    # dot(p, Ap)
    mov    72(%rbp), %rax       # p_base
    xorpd  %xmm0, %xmm0
    xor    %rcx, %rcx
.pap_loop:
    cmp    %rbx, %rcx
    jge    .pap_done
    lea    (%rax,%rcx,8), %rdx
    movsd  (%rdx), %xmm1
    lea    (%r10,%rcx,8), %rdx
    movsd  (%rdx), %xmm2
    mulsd  %xmm2, %xmm1
    addsd  %xmm1, %xmm0
    inc    %rcx
    jmp    .pap_loop
.pap_done:
    movsd  80(%rbp), %xmm1     # prev_r2
    divsd  %xmm0, %xmm1        # alpha = prev_r2 / dot(p,Ap)

    # x += alpha * p
    mov    72(%rbp), %rax       # p_base
    xor    %rcx, %rcx
.x_update:
    cmp    %rbx, %rcx
    jge    .x_done
    lea    (%rax,%rcx,8), %rdx
    movsd  (%rdx), %xmm2
    mulsd  %xmm1, %xmm2
    lea    (%r9,%rcx,8), %rdx
    movsd  (%rdx), %xmm0
    addsd  %xmm2, %xmm0
    movsd  %xmm0, (%rdx)
    inc    %rcx
    jmp    .x_update
.x_done:

    # r -= alpha * Ap
    mov    64(%rbp), %rax       # r_base
    xor    %rcx, %rcx
.r_update:
    cmp    %rbx, %rcx
    jge    .r_update_done
    lea    (%r10,%rcx,8), %rdx  # Ap[rcx]
    movsd  (%rdx), %xmm2
    mulsd  %xmm1, %xmm2
    lea    (%rax,%rcx,8), %rdx  # r[rcx]
    movsd  (%rdx), %xmm0
    subsd  %xmm2, %xmm0
    movsd  %xmm0, (%rdx)
    inc    %rcx
    jmp    .r_update
.r_update_done:

    # new_r2 = dot(r, r)
    mov    64(%rbp), %rax       # r_base
    xorpd  %xmm0, %xmm0
    xor    %rcx, %rcx
.new_r2_loop:
    cmp    %rbx, %rcx
    jge    .new_r2_done
    lea    (%rax,%rcx,8), %rdx
    movsd  (%rdx), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    inc    %rcx
    jmp    .new_r2_loop
.new_r2_done:

    # beta = new_r2 / prev_r2
    movsd  80(%rbp), %xmm1
    divsd  %xmm1, %xmm0        # beta = new_r2 / prev_r2
    movsd  %xmm0, 80(%rbp)     # store new_r2 as prev_r2 (wait, we need to store new_r2, not beta)
    # Actually: store new_r2 (which was in xmm0 before the div) ... 
    # Let me redo: 
    # new_r2 is in xmm0 after the dot product
    # beta = new_r2 / prev_r2
    # We need to save new_r2 for next iteration's prev_r2
    # So: save new_r2 first, then compute beta

    # Let me redo this part:
    # xmm0 = new_r2 (from dot product)
    # Save new_r2
    movsd  %xmm0, 80(%rbp)     # prev_r2 = new_r2
    # beta = new_r2 / old_prev_r2
    # But we already overwrote 80(%rbp). We need old prev_r2.
    # Let me save old_prev_r2 before overwriting.

    # I'll fix this by saving old prev_r2 first.
    jmp    .fix_beta

.fix_beta:
    # This is a placeholder; let me restructure the CG loop body.
    # I'll reload prev_r2 from 80(%rbp) before computing beta, then update it.

    # Actually, let me just restructure: after computing new_r2 in xmm0,
    # load old prev_r2, compute beta, store new_r2 as prev_r2.
    # Let me redo the new_r2 section:

    # The issue: I need old_prev_r2 to compute beta, then store new_r2.
    # Let me save old_prev_r2 in xmm3 before loading new_r2.

    # Restart CG loop body from "alpha" computation with this fix.
    jmp    .cg_restart

.cg_restart:
    # Reload state
    mov    64(%rbp), %rax       # r_base
    mov    72(%rbp), %rdx       # p_base
    mov    80(%rbp), %xmm3      # old_prev_r2

    # Ap = A*p
    mov    72(%rbp), %r12
    xor    %rax, %rax
.ap_i2:
    cmp    %r11, %rax
    jge    .ap_done2
    xor    %rcx, %rcx
.ap_j2:
    cmp    16(%rbp), %rcx
    jge    .ap_next_i2
    mov    %rax, %r8
    imul   16(%rbp), %r8
    add    %rcx, %r8
    imul   24(%rbp), %r8        # base_idx
    xor    %rsi, %rsi
.ap_k2:
    cmp    24(%rbp), %rsi
    jge    .ap_next_j2
    mov    %r8, %r11
    add    %rsi, %r11           # idx

    lea    (%rdx,%r11,8), %rax  # p[idx]
    movsd  (%rax), %xmm0

    movsd  %xmm0, %xmm1
    addsd  %xmm0, %xmm1
    addsd  %xmm1, %xmm1
    addsd  %xmm0, %xmm1
    addsd  %xmm0, %xmm1

    mov    %r11, %rax
    cmp    %r15, %rax
    jb     .ap2_skip_im1
    mov    %r11, %rax
    sub    %r15, %rax
    lea    (%rdx,%rax,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
.ap2_skip_im1:

    mov    %rbx, %rax
    sub    %r15, %rax
    mov    %r11, %rcx
    cmp    %rax, %rcx
    jae    .ap2_skip_ip1
    mov    %r11, %rax
    add    %r15, %rax
    lea    (%rdx,%rax,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
.ap2_skip_ip1:

    test   %rcx, %rcx
    jz     .ap2_skip_jm1
    mov    %r11, %rax
    sub    24(%rbp), %rax
    lea    (%rdx,%rax,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
.ap2_skip_jm1:

    mov    %rcx, %rax
    inc    %rax
    cmp    16(%rbp), %rax
    jae    .ap2_skip_jp1
    mov    %r11, %rax
    add    24(%rbp), %rax
    lea    (%rdx,%rax,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
.ap2_skip_jp1:

    test   %rsi, %rsi
    jz     .ap2_skip_km1
    mov    %r11, %rax
    dec    %rax
    lea    (%rdx,%rax,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
.ap2_skip_km1:

    mov    %rsi, %rax
    inc    %rax
    cmp    24(%rbp), %rax
    jae    .ap2_skip_kp1
    mov    %r11, %rax
    inc    %rax
    lea    (%rdx,%rax,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
.ap2_skip_kp1:

    lea    (%r10,%r11,8), %rax
    movsd  %xmm1, (%rax)

    inc    %rsi
    jmp    .ap_k2
.ap_next_j2:
    inc    %rcx
    jmp    .ap_j2
.ap_next_i2:
    inc    %rax
    jmp    .ap_i2
.ap_done2:

    # alpha = old_prev_r2 / dot(p, Ap)
    xorpd  %xmm0, %xmm0
    xor    %rcx, %rcx
.pap_loop2:
    cmp    %rbx, %rcx
    jge    .pap_done2
    lea    (%rdx,%rcx,8), %r8
    movsd  (%r8), %xmm1
    lea    (%r10,%rcx,8), %r8
    movsd  (%r8), %xmm2
    mulsd  %xmm2, %xmm1
    addsd  %xmm1, %xmm0
    inc    %rcx
    jmp    .pap_loop2
.pap_done2:
    movsd  %xmm3, %xmm1
    divsd  %xmm0, %xmm1        # alpha

    # x += alpha * p
    xor    %rcx, %rcx
.x_upd2:
    cmp    %rbx, %rcx
    jge    .x_done2
    lea    (%rdx,%rcx,8), %r8
    movsd  (%r8), %xmm2
    mulsd  %xmm1, %xmm2
    lea    (%r9,%rcx,8), %r8
    movsd  (%r8), %xmm0
    addsd  %xmm2, %xmm0
    movsd  %xmm0, (%r8)
    inc    %rcx
    jmp    .x_upd2
.x_done2:

    # r -= alpha * Ap
    mov    64(%rbp), %rax
    xor    %rcx, %rcx
.r_upd2:
    cmp    %rbx, %rcx
    jge    .r_done2
    lea    (%r10,%rcx,8), %r8
    movsd  (%r8), %xmm2
    mulsd  %xmm1, %xmm2
    lea    (%rax,%rcx,8), %r8
    movsd  (%r8), %xmm0
    subsd  %xmm2, %xmm0
    movsd  %xmm0, (%r8)
    inc    %rcx
    jmp    .r_upd2
.r_done2:

    # new_r2 = dot(r, r)
    xorpd  %xmm0, %xmm0
    xor    %rcx, %rcx
.new_r2_loop2:
    cmp    %rbx, %rcx
    jge    .new_r2_done2
    lea    (%rax,%rcx,8), %r8
    movsd  (%r8), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    inc    %rcx
    jmp    .new_r2_loop2
.new_r2_done2:

    # beta = new_r2 / old_prev_r2
    divsd  %xmm3, %xmm0        # beta

    # p = r + beta * p
    mov    64(%rbp), %rax      # r_base
    mov    72(%rbp), %rdx      # p_base
    xor    %rcx, %rcx
.p_upd2:
    cmp    %rbx, %rcx
    jge    .p_done2
    lea    (%rax,%rcx,8), %r8
    movsd  (%r8), %xmm2
    lea    (%rdx,%rcx,8), %r8
    movsd  (%r8), %xmm1
    mulsd  %xmm0, %xmm1
    addsd  %xmm2, %xmm1
    movsd  %xmm1, (%r8)
    inc    %rcx
    jmp    .p_upd2
.p_done2:

    # Store new_r2 as prev_r2
    # Reload new_r2 (it's been clobbered). Recompute? No, save it before.
    # Let me save new_r2 in xmm3 before computing beta.
    jmp    .fix2

.fix2:
    # I'll save new_r2 in a local before the beta computation.
    # This approach is getting too complex. Let me just write a clean version from scratch.

    jmp    .final_version

.final_version:
    # Clean implementation
    mov    8(%rbp), %r11       # nx
    mov    16(%rbp), %r12      # ny
    mov    24(%rbp), %r13      # nz
    mov    32(%rbp), %r14      # iters

    mov    %r11, %rax
    imul   %r12, %rax
    imul   %r13, %rax
    mov    %rax, %rbx          # n

    mov    %r12, %rax
    imul   %r13, %rax
    mov    %rax, %r15          # row_stride

    mov    40(%rbp), %r8       # b
    mov    48(%rbp), %r9       # x
    mov    56(%rbp), %r10      # work

    lea    (%r10,%rbx,8), %rax
    mov    %rax, 64(%rbp)      # r_base
    lea    (%r10,%rbx,8), %rax
    lea    (%rax,%rbx,8), %rax
    mov    %rax, 72(%rbp)      # p_base

    # Ax = A*x
    xor    %rax, %rax
.axf_i:
    cmp    %r11, %rax
    jge    .axf_done
    xor    %rcx, %rcx
.axf_j:
    cmp    %r12, %rcx
    jge    .axf_ni
    mov    %rax, %rdx
    imul   %r12, %rdx
    add    %rcx, %rdx
    imul   %r13, %rdx
    xor    %rsi, %rsi
.axf_k:
    cmp    %r13, %rsi
    jge    .axf_nj
    mov    %rdx, %r8
    add    %rsi, %r8

    lea    (%r9,%r8,8), %rdx
    movsd  (%rdx), %xmm0
    movsd  %xmm0, %xmm1
    addsd  %xmm0, %xmm1
    addsd  %xmm1, %xmm1
    addsd  %xmm0, %xmm1
    addsd  %xmm0, %xmm1

    mov    %r8, %rax
    cmp    %r15, %rax
    jb     .axf_s1
    mov    %r8, %rax
    sub    %r15, %rax
    lea    (%r9,%rax,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
.axf_s1:

    mov    %rbx, %rax
    sub    %r15, %rax
    mov    %r8, %rcx
    cmp    %rax, %rcx
    jae    .axf_s2
    mov    %r8, %rax
    add    %r15, %rax
    lea    (%r9,%rax,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
.axf_s2:

    test   %rcx, %rcx
    jz     .axf_s3
    mov    %r8, %rax
    sub    %r13, %rax
    lea    (%r9,%rax,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
.axf_s3:

    mov    %rcx, %rax
    inc    %rax
    cmp    %r12, %rax
    jae    .axf_s4
    mov    %r8, %rax
    add    %r13, %rax
    lea    (%r9,%rax,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
.axf_s4:

    test   %rsi, %rsi
    jz     .axf_s5
    mov    %r8, %rax
    dec    %rax
    lea    (%r9,%rax,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
.axf_s5:

    mov    %rsi, %rax
    inc    %rax
    cmp    %r13, %rax
    jae    .axf_s6
    mov    %r8, %rax
    inc    %rax
    lea    (%r9,%rax,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
.axf_s6:

    lea    (%r10,%r8,8), %rax
    movsd  %xmm1, (%rax)

    inc    %rsi
    jmp    .axf_k
.axf_nj:
    inc    %rcx
    jmp    .axf_j
.axf_ni:
    inc    %rax
    jmp    .axf_i
.axf_done:

    # r = b - Ax
    mov    64(%rbp), %rax
    xor    %rcx, %rcx
.rf_loop:
    cmp    %rbx, %rcx
    jge    .rf_done
    lea    (%r8,%rcx,8), %rdx
    movsd  (%rdx), %xmm0
    lea    (%r10,%rcx,8), %rdx
    movsd  (%rdx), %xmm1
    subsd  %xmm1, %xmm0
    lea    (%rax,%rcx,8), %rdx
    movsd  %xmm0, (%rdx)
    inc    %rcx
    jmp    .rf_loop
.rf_done:

    # p = r
    mov    64(%rbp), %rax
    mov    72(%rbp), %rdx
    xor    %rcx, %rcx
.pf_loop:
    cmp    %rbx, %rcx
    jge    .pf_done
    lea    (%rax,%rcx,8), %rsi
    movsd  (%rsi), %xmm0
    lea    (%rdx,%rcx,8), %rsi
    movsd  %xmm0, (%rsi)
    inc    %rcx
    jmp    .pf_loop
.pf_done:

    mov    %r14, %rcx
    test   %rcx, %rcx
    jz     .ret_final

    # prev_r2
    mov    64(%rbp), %rax
    xorpd  %xmm0, %xmm0
    xor    %rcx, %rcx
.pr2_loop:
    cmp    %rbx, %rcx
    jge    .pr2_done
    lea    (%rax,%rcx,8), %rdx
    movsd  (%rdx), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    inc    %rcx
    jmp    .pr2_loop
.pr2_done:
    movsd  %xmm0, 80(%rbp)

.cg_loop:
    mov    72(%rbp), %r12
    xor    %rax, %rax
.apf_i:
    cmp    %r11, %rax
    jge    .apf_done
    xor    %rcx, %rcx
.apf_j:
    cmp    %r12, %rcx
    jge    .apf_ni
    mov    %rax, %r8
    imul   %r12, %r8
    add    %rcx, %r8
    imul   %r13, %r8
    xor    %rsi, %rsi
.apf_k:
    cmp    %r13, %rsi
    jge    .apf_nj
    mov    %r8, %r11
    add    %rsi, %r11

    lea    (%r12,%r11,8), %rax
    movsd  (%rax), %xmm0
    movsd  %xmm0, %xmm1
    addsd  %xmm0, %xmm1
    addsd  %xmm1, %xmm1
    addsd  %xmm0, %xmm1
    addsd  %xmm0, %xmm1

    mov    %r11, %rax
    cmp    %r15, %rax
    jb     .apf_s1
    mov    %r11, %rax
    sub    %r15, %rax
    lea    (%r12,%rax,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
.apf_s1:

    mov    %rbx, %rax
    sub    %r15, %rax
    mov    %r11, %rcx
    cmp    %rax, %rcx
    jae    .apf_s2
    mov    %r11, %rax
    add    %r15, %rax
    lea    (%r12,%rax,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
.apf_s2:

    test   %rcx, %rcx
    jz     .apf_s3
    mov    %r11, %rax
    sub    %r13, %rax
    lea    (%r12,%rax,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
.apf_s3:

    mov    %rcx, %rax
    inc    %rax
    cmp    %r12, %rax
    jae    .apf_s4
    mov    %r11, %rax
    add    %r13, %rax
    lea    (%r12,%rax,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
.apf_s4:

    test   %rsi, %rsi
    jz     .apf_s5
    mov    %r11, %rax
    dec    %rax
    lea    (%r12,%rax,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
.apf_s5:

    mov    %rsi, %rax
    inc    %rax
    cmp    %r13, %rax
    jae    .apf_s6
    mov    %r11, %rax
    inc    %rax
    lea    (%r12,%rax,8), %rax
    movsd  (%rax), %xmm2
    subsd  %xmm2, %xmm1
.apf_s6:

    lea    (%r10,%r11,8), %rax
    movsd  %xmm1, (%rax)

    inc    %rsi
    jmp    .apf_k
.apf_nj:
    inc    %rcx
    jmp    .apf_j
.apf_ni:
    inc    %rax
    jmp    .apf_i
.apf_done:

    # alpha
    xorpd  %xmm0, %xmm0
    xor    %rcx, %rcx
.paf_loop:
    cmp    %rbx, %rcx
    jge    .paf_done
    lea    (%r12,%rcx,8), %r8
    movsd  (%r8), %xmm1
    lea    (%r10,%rcx,8), %r8
    movsd  (%r8), %xmm2
    mulsd  %xmm2, %xmm1
    addsd  %xmm1, %xmm0
    inc    %rcx
    jmp    .paf_loop
.paf_done:
    movsd  80(%rbp), %xmm1
    divsd  %xmm0, %xmm1

    # x += alpha*p
    xor    %rcx, %rcx
.xu_loop:
    cmp    %rbx, %rcx
    jge    .xu_done
    lea    (%r12,%rcx,8), %r8
    movsd  (%r8), %xmm2
    mulsd  %xmm1, %xmm2
    lea    (%r9,%rcx,8), %r8
    movsd  (%r8), %xmm0
    addsd  %xmm2, %xmm0
    movsd  %xmm0, (%r8)
    inc    %rcx
    jmp    .xu_loop
.xu_done:

    # r -= alpha*Ap
    mov    64(%rbp), %rax
    xor    %rcx, %rcx
.ru_loop:
    cmp    %rbx, %rcx
    jge    .ru_done
    lea    (%r10,%rcx,8), %r8
    movsd  (%r8), %xmm2
    mulsd  %xmm1, %xmm2
    lea    (%rax,%rcx,8), %r8
    movsd  (%r8), %xmm0
    subsd  %xmm2, %xmm0
    movsd  %xmm0, (%r8)
    inc    %rcx
    jmp    .ru_loop
.ru_done:

    # new_r2
    xorpd  %xmm0, %xmm0
    xor    %rcx, %rcx
.nr2_loop:
    cmp    %rbx, %rcx
    jge    .nr2_done
    lea    (%rax,%rcx,8), %r8
    movsd  (%r8), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    inc    %rcx
    jmp    .nr2_loop
.nr2_done:
    movsd  %xmm0, 88(%rbp)     # save new_r2
    movsd  80(%rbp), %xmm1
    divsd  %xmm1, %xmm0        # beta = new_r2 / prev_r2
    movsd  88(%rbp), 80(%rbp)  # prev_r2 = new_r2

    # p = r + beta*p
    mov    64(%rbp), %rax
    mov    72(%rbp), %rdx
    xor    %rcx, %rcx
.pu_loop:
    cmp    %rbx, %rcx
    jge    .pu_done
    lea    (%rax,%rcx,8), %r8
    movsd  (%r8), %xmm2
    lea    (%rdx,%rcx,8), %r8
    movsd  (%r8), %xmm1
    mulsd  %xmm0, %xmm1
    addsd  %xmm2, %xmm1
    movsd  %xmm1, (%r8)
    inc    %rcx
    jmp    .pu_loop
.pu_done:

    dec    %r14
    test   %r14, %r14
    jnz    .cg_loop

.cg_end:
    movsd  80(%rbp), %xmm0

    add    $8, %rsp
    pop    %r11
    pop    %r10
    pop    %r9
    pop    %r8
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

.ret_final:
    mov    64(%rbp), %rax
    xorpd  %xmm0, %xmm0
    xor    %rcx, %rcx
.fr2_loop:
    cmp    %rbx, %rcx
    jge    .fr2_done
    lea    (%rax,%rcx,8), %r8
    movsd  (%r8), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    inc    %rcx
    jmp    .fr2_loop
.fr2_done:
    add    $8, %rsp
    pop    %r11
    pop    %r10
    pop    %r9
    pop    %r8
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret
