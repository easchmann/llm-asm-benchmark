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
    # After 6 pushes, stack is 48 bytes deeper.
    # B at 48+8(%rsp), C at 48+16(%rsp), D at 48+24(%rsp)

    # Move sizes to callee-saved
    movq %rdi, %r12     # ni
    movq %rsi, %r13     # nj
    movq %rdx, %r14     # nk
    movq %rcx, %r15     # nl

    # Load B, C, D pointers from stack
    movq 56(%rsp), %rbx   # B
    movq 64(%rsp), %r10   # C
    movq 72(%rsp), %r11   # D

    # Save A pointer in rbp
    movq %r9, %rbp

    # Save alpha/beta in xmm12, xmm13 (caller-saved)
    vmovapd %xmm0, %xmm12
    vmovapd %xmm1, %xmm13

    # Broadcast alpha and beta to ymm
    vbroadcastsd %xmm12, %ymm14   # alpha broadcast
    vbroadcastsd %xmm13, %ymm15   # beta broadcast

    # ---------- Phase 1: tmp = alpha * (A * B) ----------
    xorq %r9, %r9       # i = 0
.L_phase1_i_loop:
    cmpq %r12, %r9
    jge .L_phase1_done

    # tmp_row = tmp + i*nj
    movq %r9, %rax
    imulq %r13, %rax
    shlq $3, %rax
    leaq (%r8,%rax), %rdi   # tmp_row_ptr

    # Zero the tmp row (vector part)
    xorl %esi, %esi
    vxorps %ymm0, %ymm0, %ymm0
    movq %r13, %rax
    andq $-4, %rax
.L_zero_vec:
    cmpq %rax, %rsi
    jge .L_zero_vec_done
    vmovapd %ymm0, (%rdi,%rsi,8)
    addq $4, %rsi
    jmp .L_zero_vec
.L_zero_vec_done:
    # Zero scalar remainder
.L_zero_scal:
    cmpq %r13, %rsi
    jge .L_zero_done
    vmovsd %xmm0, (%rdi,%rsi,8)
    incq %rsi
    jmp .L_zero_scal
.L_zero_done:

    # A_row_ptr = A + i*nk
    movq %r9, %rax
    imulq %r14, %rax
    shlq $3, %rax
    leaq (%rbp,%rax), %rsi   # A_row_ptr

    # k loop
    xorq %rcx, %rcx          # k = 0
.L_k_loop:
    cmpq %r14, %rcx
    jge .L_k_done

    # a_val = A[i*nk + k] * alpha
    movq %rcx, %rax
    shlq $3, %rax
    vmovsd (%rsi,%rax), %xmm0
    vmulsd %xmm12, %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm1

    # B_row = B + k*nj
    movq %rcx, %rax
    imulq %r13, %rax
    shlq $3, %rax
    leaq (%rbx,%rax), %r10   # B_row pointer (r10 is free here)

    # Vector loop over j (chunks of 4)
    xorl %edi, %edi
    movq %r13, %rax
    andq $-4, %rax
.L_vec_j_loop:
    cmpq %rax, %rdi
    jge .L_vec_j_done
    vmovapd (%r10,%rdi,8), %ymm2
    vmovapd (%r8,%rdi,8), %ymm3    # tmp position (but we're at tmp_row start)
    vfmadd231pd %ymm1, %ymm2, %ymm3
    vmovapd %ymm3, (%r8,%rdi,8)
    addq $4, %rdi
    jmp .L_vec_j_loop
.L_vec_j_done:

    # Scalar tail for j
.L_scal_j_loop:
    cmpq %r13, %rdi
    jge .L_scal_j_done
    vmovsd (%r10,%rdi,8), %xmm2
    vmovsd (%r8,%rdi,8), %xmm3
    vfmadd231sd %xmm1, %xmm2, %xmm3
    vmovsd %xmm3, (%r8,%rdi,8)
    incq %rdi
    jmp .L_scal_j_loop
.L_scal_j_done:

    incq %rcx
    jmp .L_k_loop
.L_k_done:

    incq %r9
    jmp .L_phase1_i_loop
.L_phase1_done:

    # ---------- Phase 2: D = beta*D + tmp*C ----------
    # At this point:
    # r8 = tmp, rbp = A (no longer needed), rbx = B (no longer needed)
    # r10 = C pointer, r11 = D pointer

    # Loop over i
    xorq %r9, %r9    # i = 0
.L_phase2_i_loop:
    cmpq %r12, %r9
    jge .L_done

    # tmp_row_ptr = tmp + i*nj
    movq %r9, %rax
    imulq %r13, %rax
    shlq $3, %rax
    leaq (%r8,%rax), %rcx   # tmp_row_ptr

    # D_row_ptr = D + i*nl
    movq %r9, %rax
    imulq %r15, %rax
    shlq $3, %rax
    leaq (%r11,%rax), %rdi  # D_row_ptr

    # Initialize accumulators
    vxorps %ymm8, %ymm8, %ymm8   # main vector accumulator
    vxorps %xmm9, %xmm9, %xmm9   # scalar accumulator

    # k loop (over nj)
    xorq %rdx, %rdx    # k = 0
.L_phase2_k_loop:
    cmpq %r13, %rdx
    jge .L_phase2_k_done

    # t = tmp[i*nj + k]
    movq %rdx, %rax
    shlq $3, %rax
    vmovsd (%rcx,%rax), %xmm0
    vbroadcastsd %xmm0, %ymm1

    # C_row_ptr = C + k*nl
    movq %rdx, %rax
    imulq %r15, %rax
    shlq $3, %rax
    leaq (%r10,%rax), %rsi   # C_row_ptr

    # Vector loop over nl (chunks of 4)
    xorl %edi, %edi
    movq %r15, %rax
    andq $-4, %rax
.L_phase2_vec_j:
    cmpq %rax, %rdi
    jge .L_phase2_vec_j_done
    vmovapd (%rsi,%rdi,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm8
    addq $4, %rdi
    jmp .L_phase2_vec_j
.L_phase2_vec_j_done:

    # Scalar tail for nl
.L_phase2_scal_j:
    cmpq %r15, %rdi
    jge .L_phase2_scal_done
    vmovsd (%rsi,%rdi,8), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm9
    incq %rdi
    jmp .L_phase2_scal_j
.L_phase2_scal_done:

    incq %rdx
    jmp .L_phase2_k_loop
.L_phase2_k_done:

    # Now scale D by beta and add accumulators
    # Vector part for D row
    movl $0, %edi
    movq %r15, %rax
    andq $-4, %rax
.L_store_vec_phase2:
    cmpq %rax, %rdi
    jge .L_store_vec_done2
    vmovapd (%rdi,%rdi,8), %ymm3   # wait, we need D row pointer, not tmp row
    # Fix: use D row pointer (rdi is D_row_ptr) - but rdi also holds the loop counter here
    # Let's use a different approach: we stored D_row_ptr in a stack slot or use it directly
    # Actually, easiest: reload D_row_ptr
    movq %r9, %rax
    imulq %r15, %rax
    shlq $3, %rax
    leaq (%r11,%rax), %rcx   # D_row_ptr in rcx
    xorl %edi, %edi
    movq %r15, %rax
    andq $-4, %rax
.L_store_vec_phase2_retry:
    cmpq %rax, %rdi
    jge .L_store_vec_done2
    vmovapd (%rcx,%rdi,8), %ymm3
    vmulpd %ymm15, %ymm3, %ymm3
    vaddpd %ymm8, %ymm3, %ymm3
    vmovapd %ymm3, (%rcx,%rdi,8)
    addq $4, %rdi
    jmp .L_store_vec_phase2_retry
.L_store_vec_done2:

    # Scalar tail for D
.L_store_scal_phase2:
    cmpq %r15, %rdi
    jge .L_store_scal_done2
    vmovsd (%rcx,%rdi,8), %xmm3
    vmulsd %xmm13, %xmm3, %xmm3
    vaddsd %xmm9, %xmm3, %xmm3
    vmovsd %xmm3, (%rcx,%rdi,8)
    incq %rdi
    jmp .L_store_scal_phase2
.L_store_scal_done2:

    incq %r9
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
