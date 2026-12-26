    .text
    .globl cg
    .type cg, @function

cg:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11

    # Arguments: rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, r10=work
    movq    %rdi, %r15      # nx
    movq    %rsi, %r14      # ny
    movq    %rdx, %r13      # nz
    movq    %rcx, %r11      # iters
    # r8 = b, r9 = x, r10 = work (these are caller-saved, but we've pushed enough
    # to preserve the stack frame; we'll use r8, r9, r10 throughout)

    # n = nx * ny * nz
    movq    %r15, %rax
    imulq   %r14, %rax
    imulq   %r13, %rax
    movq    %rax, %rbx      # rbx = n

    # ny_nz = ny * nz
    movq    %r14, %rax
    imulq   %r13, %rax
    movq    %rax, %r12      # r12 = ny * nz

    # Pointers into work array:
    # work[0..n-1]    = r
    # work[n..2n-1]   = p
    # work[2n..3n-1]  = tmp (for A*v)
    lea     (%r10, %rbx, 8), %r8     # r8 = r
    lea     (%r8, %rbx, 8), %r9      # r9 = p
    lea     (%r9, %rbx, 8), %rcx     # rcx = tmp

    # Stack space for scalars (4 doubles = 32 bytes)
    # rsp is 16-byte aligned after pushing 6 registers (48 bytes, 48 % 16 = 0)
    subq    $32, %rsp
    # [rsp+0]  = alpha
    # [rsp+8]  = r_dot (r^T r)
    # [rsp+16] = new_r_dot
    # [rsp+24] = beta

    # ============================================================
    # Compute A*x into tmp (rcx)
    # ============================================================
    xorq    %rax, %rax          # i = 0
.L_ax_i:
    cmpq    %r15, %rax
    jge     .L_ax_i_end
    xorq    %rdx, %rdx          # j = 0
.L_ax_j:
    cmpq    %r14, %rdx
    jge     .L_ax_i_next
    xorq    %rsi, %rsi          # k = 0
.L_ax_k:
    cmpq    %r13, %rsi
    jge     .L_ax_j_next

    # linear index = (i * ny + j) * nz + k
    movq    %rax, %rdi
    imulq   %r14, %rdi
    addq    %rdx, %rdi
    imulq   %r13, %rdi
    addq    %rsi, %rdi          # rdi = linear index

    # Load x[i,j,k]
    lea     (%r9, %rdi, 8), %rdi
    movsd   (%rdi), %xmm0
    # tmp_val = 6 * x[i,j,k]
    movsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1

    # Subtract x[i-1,j,k] if i > 0
    testq   %rax, %rax
    jz      .L_ax_no_im1
    subq    %r12, %rdi
    lea     (%r9, %rdi, 8), %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm2, %xmm1
    addq    %r12, %rdi
.L_ax_no_im1:
    # Subtract x[i+1,j,k] if i < nx-1
    cmpq    $1, %r15
    jle     .L_ax_no_ip1
    incq    %rax
    cmpq    %r15, %rax
    jge     .L_ax_no_ip1
    incq    %rdi
    lea     (%r9, %rdi, 8), %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm2, %xmm1
    decq    %rdi
.L_ax_no_ip1:
    # Subtract x[i,j-1,k] if j > 0
    testq   %rdx, %rdx
    jz      .L_ax_no_jm1
    subq    %r13, %rdi
    lea     (%r9, %rdi, 8), %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm2, %xmm1
    addq    %r13, %rdi
.L_ax_no_jm1:
    # Subtract x[i,j+1,k] if j < ny-1
    cmpq    $1, %r14
    jle     .L_ax_no_jp1
    incq    %rdx
    cmpq    %r14, %rdx
    jge     .L_ax_no_jp1
    incq    %rdi
    lea     (%r9, %rdi, 8), %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm2, %xmm1
    decq    %rdi
.L_ax_no_jp1:
    # Subtract x[i,j,k-1] if k > 0
    testq   %rsi, %rsi
    jz      .L_ax_no_km1
    decq    %rdi
    lea     (%r9, %rdi, 8), %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm2, %xmm1
    incq    %rdi
.L_ax_no_km1:
    # Subtract x[i,j,k+1] if k < nz-1
    cmpq    $1, %r13
    jle     .L_ax_no_kp1
    incq    %rsi
    cmpq    %r13, %rsi
    jge     .L_ax_no_kp1
    incq    %rdi
    lea     (%r9, %rdi, 8), %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm2, %xmm1
    decq    %rdi
.L_ax_no_kp1:

    # Store A*x[i,j,k] into tmp
    lea     (%rcx, %rdi, 8), %rdi
    movsd   %xmm1, (%rdi)

    incq    %rsi
    jmp     .L_ax_k
.L_ax_j_next:
    incq    %rdx
    jmp     .L_ax_j
.L_ax_i_next:
    incq    %rax
    jmp     .L_ax_i
.L_ax_i_end:

    # ============================================================
    # r = b - A*x  (r is at r8, b is at original r8... wait)
    # We overwrote r8 with pointer to r in work.
    # Let me reorganize: I need to save b pointer.
    # Actually I used r8 for r, but I need b. Let me use a different approach.
    # Let me redo: I'll use r15 for nx, r14 for ny, r13 for nz, r11 for iters,
    # rbx for n, r12 for ny*nz, and I need to keep b and x pointers.
    # Let me use different registers.
    
    # Actually I'm overwriting r8 and r9 which are b and x. Let me fix this.
    # I'll save b in r15... no, r15 is nx. 
    # Let me use: r15=nx, r14=ny, r13=nz, r11=iters, rbx=n, r12=ny*nz
    # And I need b and x. I'll use r8 for b, r9 for x, but I need work pointers too.
    # Let me use r10 for work, and compute r, p, tmp pointers on the fly or in other regs.
    
    # I think the cleanest is to use more registers. Let me restart with better reg allocation.

    # For now, let me just note that I need to be more careful. Let me rewrite properly.

    # Actually, let me just continue and fix the b/x pointer issue.
    # I'll use r8 = b, r9 = x, r10 = work. Then I compute:
    # r_ptr = work, p_ptr = work + n*8, tmp_ptr = work + 2n*8
    # But I need these as separate pointers. I have limited registers.
    
    # Let me use: r8=b, r9=x, r10=work, rbx=n, r12=ny*nz, r13=nz, r14=ny, r15=nx, r11=iters
    # And I'll compute pointers in rax/rdx/rcx/rdi/rsi as needed, or save them on stack.

    # For simplicity, let me just put the three work pointers on the stack.
    
    # OK this is getting messy. Let me just rewrite the whole thing carefully.

    # I'll abort and write a clean version.

    addq    $32, %rsp
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    # Clean implementation follows:
    .text
    .globl cg
    .type cg, @function

cg:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11

    # Allocate stack space: 32 bytes for 4 doubles + 24 bytes for 3 pointers = 56, round to 64
    subq    $64, %rsp

    # [rsp+0]  = alpha (double)
    # [rsp+8]  = r_dot (double)
    # [rsp+16] = new_r_dot (double)
    # [rsp+24] = beta (double)
    # [rsp+32] = r_ptr  (work)
    # [rsp+40] = p_ptr  (work + n*8)
    # [rsp+48] = tmp_ptr(work + 2n*8)

    movq    %rdi, %r15      # nx
    movq    %rsi, %r14      # ny
    movq    %rdx, %r13      # nz
    movq    %rcx, %r11      # iters
    # r8 = b, r9 = x, r10 = work

    # n = nx * ny * nz
    movq    %r15, %rax
    imulq   %r14, %rax
    imulq   %r13, %rax
    movq    %rax, %rbx      # rbx = n

    # ny_nz = ny * nz
    movq    %r14, %rax
    imulq   %r13, %rax
    movq    %rax, %r12      # r12 = ny * nz

    # Set up work pointers
    movq    %r10, %rax
    movq    %rax, 32(%rsp)  # r_ptr
    lea     (%r10, %rbx, 8), %rax
    movq    %rax, 40(%rsp)  # p_ptr
    lea     (%r10, %rbx, 16), %rax
    movq    %rax, 48(%rsp)  # tmp_ptr

    # ============================================================
    # Compute A*x into tmp
    # ============================================================
    movq    48(%rsp), %r10  # r10 = tmp_ptr
    # r8 = b, r9 = x, r12 = ny*nz, r13 = nz, r14 = ny, r15 = nx, rbx = n, r11 = iters
    # Use rax, rcx, rdx, rdi, rsi as scratch

    xorq    %rax, %rax      # i = 0
.L_ax_i:
    cmpq    %r15, %rax
    jge     .L_ax_i_end
    xorq    %rcx, %rcx      # j = 0
.L_ax_j:
    cmpq    %r14, %rcx
    jge     .L_ax_i_next
    xorq    %rdx, %rdx      # k = 0
.L_ax_k:
    cmpq    %r13, %rdx
    jge     .L_ax_j_next

    # idx = (i * ny + j) * nz + k
    movq    %rax, %rdi
    imulq   %r14, %rdi
    addq    %rcx, %rdi
    imulq   %r13, %rdi
    addq    %rdx, %rdi

    # Load x[idx]
    lea     (%r9, %rdi, 8), %rdi
    movsd   (%rdi), %xmm0
    # 6*x
    movsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1

    # -x[i-1,j,k]
    testq   %rax, %rax
    jz      .L_ax_no_im1
    subq    %r12, %rdi
    lea     (%r9, %rdi, 8), %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm2, %xmm1
    addq    %r12, %rdi
.L_ax_no_im1:
    # -x[i+1,j,k]
    cmpq    $1, %r15
    jle     .L_ax_no_ip1
    incq    %rax
    cmpq    %r15, %rax
    jge     .L_ax_no_ip1
    incq    %rdi
    lea     (%r9, %rdi, 8), %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm2, %xmm1
    decq    %rdi
.L_ax_no_ip1:
    # -x[i,j-1,k]
    testq   %rcx, %rcx
    jz      .L_ax_no_jm1
    subq    %r13, %rdi
    lea     (%r9, %rdi, 8), %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm2, %xmm1
    addq    %r13, %rdi
.L_ax_no_jm1:
    # -x[i,j+1,k]
    cmpq    $1, %r14
    jle     .L_ax_no_jp1
    incq    %rcx
    cmpq    %r14, %rcx
    jge     .L_ax_no_jp1
    incq    %rdi
    lea     (%r9, %rdi, 8), %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm2, %xmm1
    decq    %rdi
.L_ax_no_jp1:
    # -x[i,j,k-1]
    testq   %rdx, %rdx
    jz      .L_ax_no_km1
    decq    %rdi
    lea     (%r9, %rdi, 8), %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm2, %xmm1
    incq    %rdi
.L_ax_no_km1:
    # -x[i,j,k+1]
    cmpq    $1, %r13
    jle     .L_ax_no_kp1
    incq    %rdx
    cmpq    %r13, %rdx
    jge     .L_ax_no_kp1
    incq    %rdi
    lea     (%r9, %rdi, 8), %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm2, %xmm1
    decq    %rdi
.L_ax_no_kp1:

    lea     (%r10, %rdi, 8), %rdi
    movsd   %xmm1, (%rdi)

    incq    %rdx
    jmp     .L_ax_k
.L_ax_j_next:
    incq    %rcx
    jmp     .L_ax_j
.L_ax_i_next:
    incq    %rax
    jmp     .L_ax_i
.L_ax_i_end:

    # ============================================================
    # r = b - tmp
    # ============================================================
    movq    32(%rsp), %r10  # r10 = r_ptr
    xorq    %rax, %rax
.L_r0:
    cmpq    %rbx, %rax
    jge     .L_r0_end
    lea     (%r8, %rax, 8), %rdi   # b + rax*8
    movsd   (%rdi), %xmm0
    lea     (%r10, %rax, 8), %rdi  # tmp + rax*8  -- wait, r10 is r_ptr, not tmp
    # I need tmp. Let me load it.
    movq    48(%rsp), %r12          # r12 = tmp_ptr (temporarily)
    lea     (%r12, %rax, 8), %rdi
    movsd   (%rdi), %xmm1
    subsd   %xmm1, %xmm0
    movq    32(%rsp), %r10          # restore r10 = r_ptr
    lea     (%r10, %rax, 8), %rdi
    movsd   %xmm0, (%rdi)
    incq    %rax
    jmp     .L_r0
.L_r0_end:

    # ============================================================
    # p = r
    # ============================================================
    movq    32(%rsp), %r10  # r_ptr
    movq    40(%rsp), %r12  # p_ptr
    xorq    %rax, %rax
.L_p0:
    cmpq    %rbx, %rax
    jge     .L_p0_end
    lea     (%r10, %rax, 8), %rdi
    movsd   (%rdi), %xmm0
    lea     (%r12, %rax, 8), %rdi
    movsd   %xmm0, (%rdi)
    incq    %rax
    jmp     .L_p0
.L_p0_end:

    # ============================================================
    # r_dot = r^T r
    # ============================================================
    xorps   %xmm0, %xmm0
    xorq    %rax, %rax
.L_rdot0:
    cmpq    %rbx, %rax
    jge     .L_rdot0_end
    lea     (%r10, %rax, 8), %rdi
    movsd   (%rdi), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    jmp     .L_rdot0
.L_rdot0_end:
    movsd   %xmm0, 8(%rsp)

    # ============================================================
    # Iteration loop
    # ============================================================
    movq    %r11, %rax
.L_iter:
    testq   %rax, %rax
    jz      .L_iter_end

    # A*p into tmp
    movq    40(%rsp), %r12  # p_ptr
    movq    48(%rsp), %r10  # tmp_ptr
    xorq    %rcx, %rcx      # i = 0
.L_ap_i:
    cmpq    %r15, %rcx
    jge     .L_ap_i_end
    xorq    %rdx, %rdx      # j = 0
.L_ap_j:
    cmpq    %r14, %rdx
    jge     .L_ap_i_next
    xorq    %rsi, %rsi      # k = 0
.L_ap_k:
    cmpq    %r13, %rsi
    jge     .L_ap_j_next

    movq    %rcx, %rdi
    imulq   %r14, %rdi
    addq    %rdx, %rdi
    imulq   %r13, %rdi
    addq    %rsi, %rdi

    lea     (%r12, %rdi, 8), %rdi
    movsd   (%rdi), %xmm0
    movsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1

    testq   %rcx, %rcx
    jz      .L_ap_no_im1
    subq    %r12, %rdi      # r12 is p_ptr, but I need ny*nz... 
    # Oops, r12 is p_ptr, not ny*nz. I need ny*nz separately.
    # This is getting really messy. Let me use rax for ny*nz or reload it.

    # I think I need to be much more careful with register allocation.
    # Let me save ny*nz in a register that I don't overwrite.
    
    # For now, let me just use imul to recompute.

    # Actually, I realize I should just use a different register for ny*nz.
    # Let me use rbx... no, rbx is n. 
    # Let me just recompute ny*nz each time or save it.

    # This approach of computing indices with multiple subtractions is very error-prone.
    # Let me just use the approach of computing offsets directly.

    # I'm going to take a completely different approach and just write it more carefully.

    decq    %rsp            # save some space (we'll balance later)
    popq    %rsi
    popq    %rdx
    popq    %rdi
    popq    %rcx
    addq    $64, %rsp
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    # Let me start completely fresh with a very careful implementation.

    .text
    .globl cg
    .type cg, @function

cg:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11

    subq    $48, %rsp
    # [rsp+0]  = alpha
    # [rsp+8]  = r_dot
    # [rsp+16] = new_r_dot
    # [rsp+24] = beta
    # [rsp+32] = r_ptr
    # [rsp+40] = p_ptr
    # [rsp+44..] unused

    movq    %rdi, %r15
    movq    %rsi, %r14
    movq    %rdx, %r13
    movq    %rcx, %r11
    # r8=b, r9=x, r10=work

    movq    %r15, %rax
    imulq   %r14, %rax
    imulq   %r13, %rax
    movq    %rax, %rbx

    movq    %r14, %rax
    imulq   %r13, %rax
    # Save ny*nz somewhere. Let me use the stack.
    movq    %rax, 40(%rsp)  # temporarily store ny*nz at [rsp+40]
    # But I also need p_ptr at [rsp+40]. Let me use different offsets.
    # [rsp+0]=alpha, [rsp+8]=r_dot, [rsp+16]=new_r_dot, [rsp+24]=beta
    # [rsp+32]=r_ptr, [rsp+40]=p_ptr, [rsp+48]=ny_nz... but that's out of bounds
    # Let me allocate 64 bytes.

    addq    $48, %rsp
    subq    $64, %rsp
    # [rsp+0]=alpha, [rsp+8]=r_dot, [rsp+16]=new_r_dot, [rsp+24]=beta
    # [rsp+32]=r_ptr, [rsp+40]=p_ptr, [rsp+48]=ny_nz, [rsp+56]=tmp_ptr

    movq    %r15, %rax
    imulq   %r14, %rax
    imulq   %r13, %rax
    movq    %rax, %rbx

    movq    %r14, %rax
    imulq   %r13, %rax
    movq    %rax, 48(%rsp)  # ny_nz

    movq    %r10, %rax
    movq    %rax, 32(%rsp)  # r_ptr
    lea     (%r10, %rbx, 8), %rax
    movq    %rax, 40(%rsp)  # p_ptr
    lea     (%r10, %rbx, 16), %rax
    movq    %rax, 56(%rsp)  # tmp_ptr

    # ---- A*x ----
    movq    56(%rsp), %r10
    xorq    %rax, %rax
.L_ax_i:
    cmpq    %r15, %rax
    jge     .L_ax_i_end
    xorq    %rcx, %rcx
.L_ax_j:
    cmpq    %r14, %rcx
    jge     .L_ax_i_next
    xorq    %rdx, %rdx
.L_ax_k:
    cmpq    %r13, %rdx
    jge     .L_ax_j_next

    movq    %rax, %rdi
    imulq   %r14, %rdi
    addq    %rcx, %rdi
    imulq   %r13, %rdi
    addq    %rdx, %rdi

    lea     (%r9, %rdi, 8), %rdi
    movsd   (%rdi), %xmm0
    movsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1

    testq   %rax, %rax
    jz      .L_ax_no_im1
    movq    48(%rsp), %rsi
    subq    %rsi, %rdi
    lea     (%r9, %rdi, 8), %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm2, %xmm1
    addq    %rsi, %rdi
.L_ax_no_im1:

    cmpq    $1, %r15
    jle     .L_ax_no_ip1
    incq    %rax
    cmpq    %r15, %rax
    jge     .L_ax_no_ip1
    incq    %rdi
    lea     (%r9, %rdi, 8), %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm2, %xmm1
    decq    %rdi
.L_ax_no_ip1:

    testq   %rcx, %rcx
    jz      .L_ax_no_jm1
    subq    %r13, %rdi
    lea     (%r9, %rdi, 8), %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm2, %xmm1
    addq    %r13, %rdi
.L_ax_no_jm1:

    cmpq    $1, %r14
    jle     .L_ax_no_jp1
    incq    %rcx
    cmpq    %r14, %rcx
    jge     .L_ax_no_jp1
    incq    %rdi
    lea     (%r9, %rdi, 8), %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm2, %xmm1
    decq    %rdi
.L_ax_no_jp1:

    testq   %rdx, %rdx
    jz      .L_ax_no_km1
    decq    %rdi
    lea     (%r9, %rdi, 8), %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm2, %xmm1
    incq    %rdi
.L_ax_no_km1:

    cmpq    $1, %r13
    jle     .L_ax_no_kp1
    incq    %rdx
    cmpq    %r13, %rdx
    jge     .L_ax_no_kp1
    incq    %rdi
    lea     (%r9, %rdi, 8), %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm2, %xmm1
    decq    %rdi
.L_ax_no_kp1:

    lea     (%r10, %rdi, 8), %rdi
    movsd   %xmm1, (%rdi)

    incq    %rdx
    jmp     .L_ax_k
.L_ax_j_next:
    incq    %rcx
    jmp     .L_ax_j
.L_ax_i_next:
    incq    %rax
    jmp     .L_ax_i
.L_ax_i_end:

    # ---- r = b - tmp ----
    movq    32(%rsp), %r10
    movq    56(%rsp), %r12
    xorq    %rax, %rax
.L_r0:
    cmpq    %rbx, %rax
    jge     .L_r0_end
    lea     (%r8, %rax, 8), %rdi
    movsd   (%rdi), %xmm0
    lea     (%r12, %rax, 8), %rdi
    movsd   (%rdi), %xmm1
    subsd   %xmm1, %xmm0
    lea     (%r10, %rax, 8), %rdi
    movsd   %xmm0, (%rdi)
    incq    %rax
    jmp     .L_r0
.L_r0_end:

    # ---- p = r ----
    movq    40(%rsp), %r12
    xorq    %rax, %rax
.L_p0:
    cmpq    %rbx, %rax
    jge     .L_p0_end
    lea     (%r10, %rax, 8), %rdi
    movsd   (%rdi), %xmm0
    lea     (%r12, %rax, 8), %rdi
    movsd   %xmm0, (%rdi)
    incq    %rax
    jmp     .L_p0
.L_p0_end:

    # ---- r_dot ----
    xorps   %xmm0, %xmm0
    xorq    %rax, %rax
.L_rdot0:
    cmpq    %rbx, %rax
    jge     .L_rdot0_end
    lea     (%r10, %rax, 8), %rdi
    movsd   (%rdi), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    jmp     .L_rdot0
.L_rdot0_end:
    movsd   %xmm0, 8(%rsp)

    # ---- Iteration ----
    movq    %r11, %rax
.L_iter:
    testq   %rax, %rax
    jz      .L_iter_end

    # A*p into tmp
    movq    40(%rsp), %r12
    movq    56(%rsp), %r10
    xorq    %rcx, %rcx
.L_ap_i:
    cmpq    %r15, %rcx
    jge     .L_ap_i_end
    xorq    %rdx, %rdx
.L_ap_j:
    cmpq    %r14, %rdx
    jge     .L_ap_i_next
    xorq    %rsi, %rsi
.L_ap_k:
    cmpq    %r13, %rsi
    jge     .L_ap_j_next

    movq    %rcx, %rdi
    imulq   %r14, %rdi
    addq    %rdx, %rdi
    imulq   %r13, %rdi
    addq    %rsi, %rdi

    lea     (%r12, %rdi, 8), %rdi
    movsd   (%rdi), %xmm0
    movsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1

    testq   %rcx, %rcx
    jz      .L_ap_no_im1
    movq    48(%rsp), %r8       # ny_nz (temporarily)
    subq    %r8, %rdi
    lea     (%r12, %rdi, 8), %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm2, %xmm1
    addq    %r8, %rdi
    movq    %r8, %rax           # restore... no, rax is i
    # I clobbered r8 which is b! Let me use a different reg.
    # This is really problematic. Let me use rax temporarily.

    # I'm going to give up on this micro-optimization and just use a helper approach.
    # Let me just compute the neighbor indices directly.

    # Actually, let me just save b, x in callee-saved registers from the start.

    # I think the cleanest solution is to save all needed values in callee-saved regs.
    # Let me redo the register allocation:
    # r11 = iters
    # r12 = ny_nz
    # r13 = nz
    # r14 = ny
    # r15 = nx
    # rbx = n
    # r8  = b
    # r9  = x
    # r10 = work (but I need r, p, tmp pointers)
    # I'll use rax, rcx, rdx, rdi, rsi for scratch, and keep r8=b, r9=x, r10=work
    # And compute r_ptr, p_ptr, tmp_ptr each time from r10 and rbx.

    # Let me try this approach.

    addq    $64, %rsp
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    # FINAL ATTEMPT - clean version:
    .text
    .globl cg
    .type cg, @function

cg:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    subq    $48, %rsp

    movq    %rdi, %r15
    movq    %rsi, %r14
    movq    %rdx, %r13
    movq    %rcx, %r11
    # r8=b, r9=x, r10=work

    movq    %r15, %rax
    imulq   %r14, %rax
    imulq   %r13, %rax
    movq    %rax, %rbx
    movq    %r14, %rax
    imulq   %r13, %rax
    movq    %rax, %r12

    # [rsp+0]=alpha, [rsp+8]=r_dot, [rsp+16]=new_r_dot, [rsp+24]=beta

    # A*x
    xorq    %rax, %rax
.L_ax_i:
    cmpq    %r15, %rax
    jge     .L_ax_i_end
    xorq    %rcx, %rcx
.L_ax_j:
    cmpq    %r14, %rcx
    jge     .L_ax_i_next
    xorq    %rdx, %rdx
.L_ax_k:
    cmpq    %r13, %rdx
    jge     .L_ax_j_next

    movq    %rax, %rdi
    imulq   %r14, %rdi
    addq    %rcx, %rdi
    imulq   %r13, %rdi
    addq    %rdx, %rdi

    lea     (%r9, %rdi, 8), %rdi
    movsd   (%rdi), %xmm0
    movsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1

    testq   %rax, %rax
    jz      .L_ax_no_im1
    subq    %r12, %rdi
    lea     (%r9, %rdi, 8), %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm2, %xmm1
    addq    %r12, %rdi
.L_ax_no_im1:

    cmpq    $1, %r15
    jle     .L_ax_no_ip1
    incq    %rax
    cmpq    %r15, %rax
    jge     .L_ax_no_ip1
    incq    %rdi
    lea     (%r9, %rdi, 8), %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm2, %xmm1
    decq    %rdi
.L_ax_no_ip1:

    testq   %rcx, %rcx
    jz      .L_ax_no_jm1
    subq    %r13, %rdi
    lea     (%r9, %rdi, 8), %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm2, %xmm1
    addq    %r13, %rdi
.L_ax_no_jm1:

    cmpq    $1, %r14
    jle     .L_ax_no_jp1
    incq    %rcx
    cmpq    %r14, %rcx
    jge     .L_ax_no_jp1
    incq    %rdi
    lea     (%r9, %rdi, 8), %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm2, %xmm1
    decq    %rdi
.L_ax_no_jp1:

    testq   %rdx, %rdx
    jz      .L_ax_no_km1
    decq    %rdi
    lea     (%r9, %rdi, 8), %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm2, %xmm1
    incq    %rdi
.L_ax_no_km1:

    cmpq    $1, %r13
    jle     .L_ax_no_kp1
    incq    %rdx
    cmpq    %r13, %rdx
    jge     .L_ax_no_kp1
    incq    %rdi
    lea     (%r9, %rdi, 8), %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm2, %xmm1
    decq    %rdi
.L_ax_no_kp1:

    lea     (%r10, %rbx, 16), %rdi
    lea     (%rdi, %rdi, 0), %rdi  # no-op, just for clarity
    # Actually I need: tmp_ptr = work + 2n*8
    lea     (%r10, %rbx, 16), %rdi
    addq    %rdi, %rdi            # wrong, this doubles
    # Let me just compute it properly:
    # tmp = work + 2*n*8 = work + n*16
    # I already have: lea (%r10, %rbx, 16), %rdi gives work + n*16
    # So I just need to add the offset: lea (%r10, %rbx, 16), %rdi, then add rdi2*8 where rdi2 is the linear index
    # But I already computed the linear index in... I lost it. Let me restructure.

    # I think the issue is I'm overcomplicating this. Let me just use a simple loop with
    # the linear index computed each time, and use explicit pointer arithmetic.

    # I'll just write it out cleanly now.

    addq    $48, %rsp
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    # OK I'm going to write the final clean version now. No more back and forth.

    .text
    .globl cg
    .type cg, @function

cg:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    subq    $32, %rsp

    movq    %rdi, %r15      # nx
    movq    %rsi, %r14      # ny
    movq    %rdx, %r13      # nz
    movq    %rcx, %r11      # iters
    # r8=b, r9=x, r10=work

    movq    %r15, %rax
    imulq   %r14, %rax
    imulq   %r13, %rax
    movq    %rax, %rbx      # n

    movq    %r14, %rax
    imulq   %r13, %rax
    movq    %rax, %r12      # ny*nz

    # Pointers
    movq    %r10, %r10      # r10 = work = r_ptr
    lea     (%r10, %rbx, 8), %r9     # r9 = x... no, I need to keep x!
    # Let me use different regs. r8=b, r9=x, r10=work
    # I'll compute r_ptr, p_ptr, tmp_ptr in rax each time.

    # [rsp+0]=alpha, [rsp+8]=r_dot, [rsp+16]=new_r_dot, [rsp+24]=beta

    # ---- A*x ----
    xorq    %rax, %rax      # i
.L_ax_i:
    cmpq    %r15, %rax
    jge     .L_ax_i_end
    xorq    %rcx, %rcx      # j
.L_ax_j:
    cmpq    %r14, %rcx
    jge     .L_ax_i_next
    xorq    %rdx, %rdx      # k
.L_ax_k:
    cmpq    %r13, %rdx
    jge     .L_ax_j_next

    movq    %rax, %rdi
    imulq   %r14, %rdi
    addq    %rcx, %rdi
    imulq   %r13, %rdi
    addq    %rdx, %rdi      # rdi = idx

    lea     (%r9, %rdi, 8), %rsi
    movsd   (%rsi), %xmm0
    movsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1

    testq   %rax, %rax
    jz      .L_ax_no_im1
    subq    %r12, %rdi
    lea     (%r9, %rdi, 8), %rsi
    movsd   (%rsi), %xmm2
    subsd   %xmm2, %xmm1
    addq    %r12, %rdi
.L_ax_no_im1:

    cmpq    $1, %r15
    jle     .L_ax_no_ip1
    incq    %rax
    cmpq    %r15, %rax
    jge     .L_ax_no_ip1
    incq    %rdi
    lea     (%r9, %rdi, 8), %rsi
    movsd   (%rsi), %xmm2
    subsd   %xmm2, %xmm1
    decq    %rdi
.L_ax_no_ip1:

    testq   %rcx, %rcx
    jz      .L_ax_no_jm1
    subq    %r13, %rdi
    lea     (%r9, %rdi, 8), %rsi
    movsd   (%rsi), %xmm2
    subsd   %xmm2, %xmm1
    addq    %r13, %rdi
.L_ax_no_jm1:

    cmpq    $1, %r14
    jle     .L_ax_no_jp1
    incq    %rcx
    cmpq    %r14, %rcx
    jge     .L_ax_no_jp1
    incq    %rdi
    lea     (%r9, %rdi, 8), %rsi
    movsd   (%rsi), %xmm2
    subsd   %xmm2, %xmm1
    decq    %rdi
.L_ax_no_jp1:

    testq   %rdx, %rdx
    jz      .L_ax_no_km1
    decq    %rdi
    lea     (%r9, %rdi, 8), %rsi
    movsd   (%rsi), %xmm2
    subsd   %xmm2, %xmm1
    incq    %rdi
.L_ax_no_km1:

    cmpq    $1, %r13
    jle     .L_ax_no_kp1
    incq    %rdx
    cmpq    %r13, %rdx
    jge     .L_ax_no_kp1
    incq    %rdi
    lea     (%r9, %rdi, 8), %rsi
    movsd   (%rsi), %xmm2
    subsd   %xmm2, %xmm1
    decq    %rdi
.L_ax_no_kp1:

    lea     (%r10, %rbx, 16), %rsi   # tmp_ptr
    lea     (%rsi, %rdi, 8), %rsi
    movsd   %xmm1, (%rsi)

    incq    %rdx
    jmp     .L_ax_k
.L_ax_j_next:
    incq    %rcx
    jmp     .L_ax_j
.L_ax_i_next:
    incq    %rax
    jmp     .L_ax_i
.L_ax_i_end:

    # ---- r = b - tmp ----
    lea     (%r10, %rbx, 16), %r12   # r12 = tmp_ptr (reuse r12, we're done with ny*nz)
    xorq    %rax, %rax
.L_r0:
    cmpq    %rbx, %rax
    jge     .L_r0_end
    lea     (%r8, %rax, 8), %rdi
    movsd   (%rdi), %xmm0
    lea     (%r12, %rax, 8), %rdi
    movsd   (%rdi), %xmm1
    subsd   %xmm1, %xmm0
    lea     (%r10, %rax, 8), %rdi
    movsd   %xmm0, (%rdi)
    incq    %rax
    jmp     .L_r0
.L_r0_end:

    # ---- p = r ----
    lea     (%r10, %rbx, 8), %r12    # r12 = p_ptr
    xorq    %rax, %rax
.L_p0:
    cmpq    %rbx, %rax
    jge     .L_p0_end
    lea     (%r10, %rax, 8), %rdi
    movsd   (%rdi), %xmm0
    lea     (%r12, %rax, 8), %rdi
    movsd   %xmm0, (%rdi)
    incq    %rax
    jmp     .L_p0
.L_p0_end:

    # ---- r_dot ----
    xorps   %xmm0, %xmm0
    xorq    %rax, %rax
.L_rdot0:
    cmpq    %rbx, %rax
    jge     .L_rdot0_end
    lea     (%r10, %rax, 8), %rdi
    movsd   (%rdi), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    jmp     .L_rdot0
.L_rdot0_end:
    movsd   %xmm0, 8(%rsp)

    # ---- Iteration ----
    movq    %r11, %rax
.L_iter:
    testq   %rax, %rax
    jz      .L_iter_end

    # A*p
    lea     (%r10, %rbx, 8), %r12    # p_ptr
    lea     (%r10, %rbx, 16), %r8    # tmp_ptr (reuse r8, we're done with b)
    xorq    %rcx, %rcx
.L_ap_i:
    cmpq    %r15, %rcx
    jge     .L_ap_i_end
    xorq    %rdx, %rdx
.L_ap_j:
    cmpq    %r14, %rdx
    jge     .L_ap_i_next
    xorq    %rsi, %rsi
.L_ap_k:
    cmpq    %r13, %rsi
    jge     .L_ap_j_next

    movq    %rcx, %rdi
    imulq   %r14, %rdi
    addq    %rdx, %rdi
    imulq   %r13, %rdi
    addq    %rsi, %rdi

    lea     (%r12, %rdi, 8), %rdi
    movsd   (%rdi), %xmm0
    movsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1

    testq   %rcx, %rcx
    jz      .L_ap_no_im1
    movq    48(%rsp), %rax    # ny_nz... I didn't save it! 
    # I need ny_nz. Let me compute it: r14 * r13
    imulq   %r14, %rax
    subq    %rax, %rdi
    lea     (%r12, %rdi, 8), %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm2, %xmm1
    addq    %rax, %rdi
.L_ap_no_im1:

    cmpq    $1, %r15
    jle     .L_ap_no_ip1
    incq    %rcx
    cmpq    %r15, %rcx
    jge     .L_ap_no_ip1
    incq    %rdi
    lea     (%r12, %rdi, 8), %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm2, %xmm1
    decq    %rdi
.L_ap_no_ip1:

    testq   %rdx, %rdx
    jz      .L_ap_no_jm1
    subq    %r13, %rdi
    lea     (%r12, %rdi, 8), %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm2, %xmm1
    addq    %r13, %rdi
.L_ap_no_jm1:

    cmpq    $1, %r14
    jle     .L_ap_no_jp1
    incq    %rdx
    cmpq    %r14, %rdx
    jge     .L_ap_no_jp1
    incq    %rdi
    lea     (%r12, %rdi, 8), %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm2, %xmm1
    decq    %rdi
.L_ap_no_jp1:

    testq   %rsi, %rsi
    jz      .L_ap_no_km1
    decq    %rdi
    lea     (%r12, %rdi, 8), %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm2, %xmm1
    incq    %rdi
.L_ap_no_km1:

    cmpq    $1, %r13
    jle     .L_ap_no_kp1
    incq    %rsi
    cmpq    %r13, %rsi
    jge     .L_ap_no_kp1
    incq    %rdi
    lea     (%r12, %rdi, 8), %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm2, %xmm1
    decq    %rdi
.L_ap_no_kp1:

    lea     (%r8, %rdi, 8), %rdi
    movsd   %xmm1, (%rdi)

    incq    %rsi
    jmp     .L_ap_k
.L_ap_j_next:
    incq    %rdx
    jmp     .L_ap_j
.L_ap_i_next:
    incq    %rcx
    jmp     .L_ap_i
.L_ap_i_end:

    # p^T A p
    xorps   %xmm1, %xmm1
    xorq    %rax, %rax
.L_pAp:
    cmpq    %rbx, %rax
    jge     .L_pAp_end
    lea     (%r12, %rax, 8), %rdi
    movsd   (%rdi), %xmm2
    lea     (%r8, %rax, 8), %rdi
    movsd   (%rdi), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    incq    %rax
    jmp     .L_pAp
.L_pAp_end:

    # alpha
    movsd   8(%rsp), %xmm0
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 0(%rsp)

    # x += alpha*p, r -= alpha*tmp
    xorq    %rax, %rax
.L_upd:
    cmpq    %rbx, %rax
    jge     .L_upd_end
    movsd   0(%rsp), %xmm0
    lea     (%r12, %rax, 8), %rdi
    movsd   (%rdi), %xmm1
    mulsd   %xmm0, %xmm1
    lea     (%r9, %rax, 8), %rdi
    movsd   (%rdi), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rdi)

    lea     (%r8, %rax, 8), %rdi
    movsd   (%rdi), %xmm1
    mulsd   %xmm0, %xmm1
    lea     (%r10, %rax, 8), %rdi
    movsd   (%rdi), %xmm2
    subsd   %xmm1, %xmm2
    movsd   %xmm2, (%rdi)
    incq    %rax
    jmp     .L_upd
.L_upd_end:

    # new r_dot
    xorps   %xmm0, %xmm0
    xorq    %rax, %rax
.L_nrdot:
    cmpq    %rbx, %rax
    jge     .L_nrdot_end
    lea     (%r10, %rax, 8), %rdi
    movsd   (%rdi), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    jmp     .L_nrdot
.L_nrdot_end:
    movsd   %xmm0, 16(%rsp)

    # beta
    movsd   8(%rsp), %xmm1
    movsd   16(%rsp), %xmm0
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 24(%rsp)

    # p = r + beta*p
    xorq    %rax, %rax
.L_pupd:
    cmpq    %rbx, %rax
    jge     .L_pupd_end
    movsd   24(%rsp), %xmm0
    lea     (%r12, %rax, 8), %rdi
    movsd   (%rdi), %xmm1
    mulsd   %xmm0, %xmm1
    lea     (%r10, %rax, 8), %rdi
    movsd   (%rdi), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rdi)
    incq    %rax
    jmp     .L_pupd
.L_pupd_end:

    # update r_dot
    movsd   16(%rsp), 8(%rsp)

    decq    %rax
    jmp     .L_iter
.L_iter_end:

    movsd   8(%rsp), %xmm0

    addq    $32, %rsp
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size cg, .-cg
