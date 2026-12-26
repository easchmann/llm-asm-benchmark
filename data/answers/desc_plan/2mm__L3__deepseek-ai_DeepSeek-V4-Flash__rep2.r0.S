.globl mm2
.text

mm2:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments:
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl
    # xmm0=alpha, xmm1=beta
    # r8=tmp, r9=A
    # B at 8(%rsp), C at 16(%rsp), D at 24(%rsp)   (after pushes: original stack offsets shifted by 48)

    # Move sizes to callee-saved
    movq %rdi, %r12     # ni
    movq %rsi, %r13     # nj
    movq %rdx, %r14     # nk
    movq %rcx, %r15     # nl

    # Load B, C, D pointers from stack (after 6 pushes)
    movq 48+8(%rsp), %rdx   # B
    movq 48+16(%rsp), %rcx  # C
    movq 48+24(%rsp), %r8   # D

    # Save alpha/beta in xmm12, xmm13 (caller-saved so safe)
    vmovapd %xmm0, %xmm12
    vmovapd %xmm1, %xmm13

    # Broadcast alpha and beta to ymm for scaling
    vbroadcastsd %xmm12, %ymm14   # alpha broadcast
    vbroadcastsd %xmm13, %ymm15   # beta broadcast

    # ---------- Phase 1: tmp = alpha * (A * B) ----------
    # Loop over i
    xorq %r10, %r10    # i = 0
.L_phase1_i_loop:
    cmpq %r12, %r10
    jge .L_phase1_done

    # tmp_row = tmp + i*nj
    movq %r10, %rax
    imulq %r13, %rax       # i*nj
    shlq $3, %rax          # *8
    leaq (%r8,%rax), %rdi   # tmp_row_ptr = tmp + i*nj*8

    # Zero the tmp row (nj elements)
    xorl %esi, %esi        # j = 0
    vxorps %ymm0, %ymm0, %ymm0
.L_zero_loop:
    cmpq %r13, %rsi
    jge .L_zero_done
    vmovapd %ymm0, (%rdi,%rsi,8)
    addq $4, %rsi
    jmp .L_zero_loop
.L_zero_done:

    # For j < nj, but we only handle full vector part we'll add scalar for remainder.
    # Main k-loop: for each k accumulate into tmp row

    movq %r10, %rbx        # i
    imulq %r14, %rbx       # i*nk
    shlq $3, %rbx          # *8
    leaq (%r9,%rbx), %rsi  # A_row_ptr = A + i*nk*8

    xorq %rcx, %rcx        # k = 0
.L_k_loop:
    cmpq %r14, %rcx
    jge .L_k_done

    # a_val = A[i*nk + k]
    movq %rcx, %rax
    shlq $3, %rax
    vmovsd (%rsi,%rax), %xmm0
    # scale = alpha * a_val
    vmulsd %xmm12, %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm1

    # B_row = B + k*nj
    movq %rcx, %rax
    imulq %r13, %rax
    shlq $3, %rax
    leaq (%rdx,%rax), %r9   # B_row ptr (we temporarily reuse r9 but A was already saved)

    # vector loop over j in steps of 4
    xorl %edi, %edi        # j = 0
    movq %r13, %rax
    andq $-4, %rax         # j_max_vec = nj & ~3
.L_vec_j_loop:
    cmpq %rax, %rdi
    jge .L_vec_j_done
    vmovapd (%r9,%rdi,8), %ymm2
    vmovapd (%r8,%rdi,8), %ymm3
    vfmadd231pd %ymm1, %ymm2, %ymm3
    vmovapd %ymm3, (%r8,%rdi,8)
    addq $4, %rdi
    jmp .L_vec_j_loop
.L_vec_j_done:

    # scalar tail for j
.L_scal_j_loop:
    cmpq %r13, %rdi
    jge .L_scal_j_done
    vmovsd (%r9,%rdi,8), %xmm2
    vmovsd (%r8,%rdi,8), %xmm3
    vfmadd231sd %xmm1, %xmm2, %xmm3
    vmovsd %xmm3, (%r8,%rdi,8)
    incq %rdi
    jmp .L_scal_j_loop
.L_scal_j_done:

    incq %rcx
    jmp .L_k_loop
.L_k_done:

    incq %r10
    jmp .L_phase1_i_loop
.L_phase1_done:

    # ---------- Phase 2: D = beta*D + tmp*C ----------
    # We'll use separate registers for D/pointers
    # Restore D pointer to r8 (still there), but need rdx for B which we no longer need.
    # Use original D pointer saved: movq 48+24(%rsp), %r8

    movq 48+24(%rsp), %r8    # D

    # Loop over i
    xorq %r10, %r10    # i = 0
.L_phase2_i_loop:
    cmpq %r12, %r10
    jge .L_done

    # For this i, we will compute accumulator for nl columns.
    # We'll use vector accumulator for first nl & ~3 columns, plus scalar tail.

    # First zero a buffer in stack? We'll use registers only.
    # We'll keep a running vector sum in ymm2 for main, and scalar for tail.

    # Prepare pointers:
    # tmp_row = tmp + i*nj
    movq %r10, %rax
    imulq %r13, %rax
    shlq $3, %rax
    leaq (%r8,%rax), %r11   # actually need r8 is D; use separate for tmp: save in stack?

    # we can't easily hold both pointers. Let's allocate stack for tmp pointer temporarily.
    # We'll restore after loop.
    # Safer: compute pointer separately each time.

    # We'll use stack local for tmp_row pointer to avoid conflicts:
    # Save tmp base in a register other than r8 (D)
    # We still have tmp in r8? no r8 is D now; tmp was original r8 but we overwrote.
    # We need both. Let's reload tmp from original stack? It was first argument after r9:
    # r8 was tmp. After phase1, we lost. But we can reload from original stack (8(%rsp) was tmp)
    # Actually we saved: original r8 = tmp. We overwrote r8. Let's reload tmp from original stack:
    # At entry, tmp was in r8; after pushes, it's still in the same register but we overwrote.
    # Original value was pushed? No, r8 is not callee-saved but we used it.
    # We need to preserve tmp pointer across phase2. Let's store it in callee-saved rbp or similar.
    # For clarity, we'll use %rbp as tmp pointer.

    movq %r8, %rbp   # save D pointer? No, overwrite with tmp.

    # Actually let's restructure: use r8 for tmp in phase2 and r9 for D? but r9 originally A which we no longer need.
    # We'll use r9 as D, r8 as tmp for phase2.

    movq 48+24(%rsp), %r9   # D
    movq 8(%rsp), %r8       # tmp (original tmp pointer remains accessible)

    # Loop over i, and for each i:
    #   d_row = D + i*nl
    #   tmp_row = tmp + i*nj
    #   for k in 0..nj-1:
    #       t = tmp[i*nj + k]
    #       c_row = C + k*nl
    #       d_accum += t * c_row[0..nl-1]

    # Vector accumulator for nl columns (first & ~3)
    vxorps %ymm8, %ymm8, %ymm8    # accumulator for main vector portion
    vxorps %ymm9, %ymm9, %ymm9    # accumulator for scalar tail (to be mapped)

    # Determine nl vector boundary
    movq %r15, %rcx
    andq $-4, %rcx     # nl_vec

    # For k-loop
    xorq %rdx, %rdx    # k = 0
.L_phase2_k_loop:
    cmpq %r13, %rdx
    jge .L_phase2_k_done

    # t = tmp[i*nj + k]
    movq %r10, %rax
    imulq %r13, %rax
    addq %rdx, %rax
    shlq $3, %rax
    vmovsd (%r8,%rax), %xmm0
    vbroadcastsd %xmm0, %ymm1

    # c_row = C + k*nl
    movq %rdx, %rax
    imulq %r15, %rax
    shlq $3, %rax
    leaq (%rcx,%rax), %rbx   # NOT correct - C pointer is in rcx? rcx = nl_vec boundary. So we need a different register.

    # Actually C pointer is in rcx (original) but we overwrote rcx as nl_vec. Let's use r11 for C.
    # We'll reload C from stack: movq 48+16(%rsp), %r11
    movq 48+16(%rsp), %r11

    # c_row = r11 + k*nl*8
    movq %rdx, %rax
    imulq %r15, %rax
    shlq $3, %rax
    leaq (%r11,%rax), %r11   # c_row ptr

    # vector accumulation over j main
    xorl %esi, %esi    # j = 0
    movq %r15, %rdi
    andq $-4, %rdi     # j_vec_max
.L_phase2_vec_j:
    cmpq %rdi, %rsi
    jge .L_phase2_vec_j_done
    vmovapd (%r11,%rsi,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm8
    addq $4, %rsi
    jmp .L_phase2_vec_j
.L_phase2_vec_j_done:

    # scalar tail
.L_phase2_scal_j:
    cmpq %r15, %rsi
    jge .L_phase2_scal_done
    vmovsd (%r11,%rsi,8), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm9  # use scalar accumulator (ymm9/low)
    incq %rsi
    jmp .L_phase2_scal_j
.L_phase2_scal_done:

    incq %rdx
    jmp .L_phase2_k_loop
.L_phase2_k_done:

    # Now scale D by beta and add accums
    # D_row = D + i*nl
    movq %r10, %rax
    imulq %r15, %rax
    shlq $3, %rax
    leaq (%r9,%rax), %r11   # d_row

    # Scale and store vector part
    movl $0, %esi
    movq %r15, %rdi
    andq $-4, %rdi
.L_store_vec:
    cmpq %rdi, %rsi
    jge .L_store_vec_done
    vmovapd (%r11,%rsi,8), %ymm3
    vmulpd %ymm15, %ymm3, %ymm3   # beta * D
    vaddpd %ymm8, %ymm3, %ymm3    # + acc
    vmovapd %ymm3, (%r11,%rsi,8)
    addq $4, %rsi
    jmp .L_store_vec
.L_store_vec_done:

    # scalar tail
.L_store_scal:
    cmpq %r15, %rsi
    jge .L_store_scal_done
    vmovsd (%r11,%rsi,8), %xmm3
    vmulsd %xmm13, %xmm3, %xmm3
    vaddsd %xmm9, %xmm3, %xmm3
    vmovsd %xmm3, (%r11,%rsi,8)
    incq %rsi
    jmp .L_store_scal
.L_store_scal_done:

    incq %r10
    jmp .L_phase2_i_loop
.L_done:

    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
