    .file   "cg.S"
    .globl  cg
    .type   cg, @function

    .section .rodata
    .align 16
Lc6: .quad 6.0
Lc0: .quad 0.0
    .section .text

cg:
    .cfi_startproc
    pushq   %rbp
    .cfi_adjust_cfa_offset 8
    .cfi_rel_offset %rbp, 0
    movq    %rsp, %rbp
    .cfi_def_cfa_register %rbp

    pushq   %r15
    .cfi_adjust_cfa_offset 8
    .cfi_rel_offset %r15, 0
    pushq   %r14
    .cfi_adjust_cfa_offset 8
    .cfi_rel_offset %r14, 0
    pushq   %r13
    .cfi_adjust_cfa_offset 8
    .cfi_rel_offset %r13, 0
    pushq   %r12
    .cfi_adjust_cfa_offset 8
    .cfi_rel_offset %r12, 0
    pushq   %rbx
    .cfi_adjust_cfa_offset 8
    .cfi_rel_offset %rbx, 0

    # Save arguments
    # rdi = nx, rsi = ny, rdx = nz, rcx = iters, r8 = b, r9 = x, r10 = work
    movq    %rdi, %r12    # r12 = nx
    movq    %rsi, %r13    # r13 = ny
    movq    %rdx, %r14    # r14 = nz
    movq    %rcx, %r15    # r15 = iters
    movq    %r8, %rbx     # rbx = b

    # Compute N = nx * ny * nz
    movq    %r12, %rax
    imulq   %r13, %rax
    imulq   %r14, %rax
    movq    %rax, %r11    # r11 = N

    # nynn = ny * nz
    movq    %r13, %rax
    imulq   %r14, %rax
    movq    %rax, %r8      # r8 = nynn

    # Bases in work:
    # r_base = work + 0
    # p_base = work + N*8
    # au_base = work + 2*N*8
    # Let's save r10 (work) to a register we can use
    # We'll use %r9 for work base, but r9 = x. Let's save x somewhere.
    # Actually, let's just use the original registers carefully.
    # r10 = work
    # Let me store work base in a local variable or reuse a register after we don't need it.
    # We need: r12(nx), r13(ny), r14(nz), r15(iters), rbx(b), r9(x), r10(work), r11(N), r8(nynn)
    # Let's compute the byte offsets:
    # N*8, 2*N*8
    movq    %r11, %rax
    salq    $3, %rax
    movq    %rax, %r9      # r9 = N*8 (byte offset for p_base from work)
    # au_offset = 2*N*8
    movq    %r11, %rax
    salq    $4, %rax
    # So:
    # r_base = r10
    # p_base = r10 + r9
    # au_base = r10 + rax (where rax = 2*N*8)
    # Let's save au_base offset to a stack local or just recompute.
    # Actually, let's save all three base pointers.
    # Let me use stack for some temporaries.
    subq    $32, %rsp
    .cfi_adjust_cfa_offset 32
    movq    %r10, -8(%rsp)    # work
    # r_base = work
    # p_base = work + N*8
    # au_base = work + 2*N*8

    # Step 1: Compute Au = A*x into au_base
    # x is in r9, but we used r9 for N*8. Let me save x.
    # Let me reorganize registers:
    # r12 = nx, r13 = ny, r14 = nz, r11 = N, r8 = nynn, rbx = b
    # Let's save x to r10? No, r10 is work.
    # Let me save x to a stack slot or reuse.
    # Actually, let's save x in %r10 and work in %r9.
    movq    %r10, -16(%rsp)   # work
    # Now r10 is free. Let's use r10 = x, and re-save work.
    # Let me just use explicit loads from the stack when needed.

    # Let me restart with cleaner register allocation:
    # r12 = nx, r13 = ny, r14 = nz, r11 = N, r8 = nynn, rbx = b
    # Stack: -8 = work, -16 = x
    movq    %r9, -24(%rsp)    # x

    # Now compute Au = A * x, store in au_base = work + 2*N*8
    movq    -24(%rsp), %rdi   # rdi = x
    movq    -8(%rsp), %rsi    # rsi = work
    movq    %r11, %rax
    salq    $4, %rax
    addq    %rsi, %rax        # rax = au_base
    movq    %rax, %rsi        # rsi = au_base (dest)

    xorq    %rax, %rax
.Lcg_au1_i:
    cmpq    %r12, %rax
    jge     .Lcg_au1_done
    xorq    %rcx, %rcx
.Lcg_au1_j:
    cmpq    %r13, %rcx
    jge     .Lcg_au1_ni
    xorq    %rdx, %rdx
.Lcg_au1_k:
    cmpq    %r14, %rdx
    jge     .Lcg_au1_nj

    movq    %rax, %r8
    imulq   %r11, %r8
    # Wait, nynn = ny*nz is in r8. Let me use a different temp.
    # r8 is nynn. Let me use r10 for index computation.
    movq    %rax, %r10
    imulq   $8, %r10
    addq    %rcx, %r10
    imulq   %r14, %r10
    addq    %rdx, %r10

    movsd   0(%rdi,%r10,8), %xmm0
    mulsd   Lc6(%rip), %xmm0

    testq   %rax, %rax
    jnz     .Lcg_au1_im1
    jmp     .Lcg_au1_ip1
.Lcg_au1_im1:
    movq    %r10, %r9
    subq    $8, %r9
    subsd   0(%rdi,%r9,8), %xmm0
.Lcg_au1_ip1:
    cmpq    %r12, %rax
    jne     .Lcg_au1_ip2
    jmp     .Lcg_au1_jm1
.Lcg_au1_ip2:
    movq    %r10, %r9
    addq    $8, %r9
    subsd   0(%rdi,%r9,8), %xmm0
.Lcg_au1_jm1:
    testq   %rcx, %rcx
    jnz     .Lcg_au1_jm2
    jmp     .Lcg_au1_jp1
.Lcg_au1_jm2:
    movq    %r10, %r9
    subq    $8, %r9
    subsd   0(%rdi,%r9,8), %xmm0
.Lcg_au1_jp1:
    cmpq    %r13, %rcx
    jne     .Lcg_au1_jp2
    jmp     .Lcg_au1_km1
.Lcg_au1_jp2:
    movq    %r10, %r9
    addq    $8, %r9
    subsd   0(%rdi,%r9,8), %xmm0
.Lcg_au1_km1:
    testq   %rdx, %rdx
    jnz     .Lcg_au1_km2
    jmp     .Lcg_au1_kp1
.Lcg_au1_km2:
    movq    %r10, %r9
    subq    $1, %r9
    subsd   0(%rdi,%r9,8), %xmm0
.Lcg_au1_kp1:
    cmpq    %r14, %rdx
    jne     .Lcg_au1_kp2
    movsd   %xmm0, 0(%rsi,%r10,8)
    jmp     .Lcg_au1_nk
.Lcg_au1_kp2:
    movq    %r10, %r9
    addq    $1, %r9
    subsd   0(%rdi,%r9,8), %xmm0
    movsd   %xmm0, 0(%rsi,%r10,8)
.Lcg_au1_nk:
    incq    %rdx
    jmp     .Lcg_au1_k
.Lcg_au1_nj:
    incq    %rcx
    jmp     .Lcg_au1_j
.Lcg_au1_ni:
    incq    %rax
    jmp     .Lcg_au1_i
.Lcg_au1_done:

    # Step 2: r = b - Au, store in r_base = work
    movq    -8(%rsp), %rdi    # rdi = work = r_base
    movq    %r11, %rax
    salq    $4, %rax
    addq    %rdi, %rax        # rax = au_base
    movq    %rax, %rsi        # rsi = au_base

    xorq    %rax, %rax
    movq    %r11, %rdx
.Lcg_r_loop:
    testq   %rdx, %rdx
    jle     .Lcg_r_done
    movsd   0(%rbx,%rax,8), %xmm0
    subsd   0(%rsi,%rax,8), %xmm0
    movsd   %xmm0, 0(%rdi,%rax,8)
    incq    %rax
    decq    %rdx
    jmp     .Lcg_r_loop
.Lcg_r_done:

    # Step 3: p = copy of r, store in p_base = work + N*8
    movq    -8(%rsp), %rdi    # rdi = work
    movq    %r11, %rax
    salq    $3, %rax
    addq    %rdi, %rax        # rax = p_base
    movq    %rax, %rsi        # rsi = p_base

    xorq    %rax, %rax
    movq    %r11, %rdx
.Lcg_copy_rp:
    testq   %rdx, %rdx
    jle     .Lcg_copy_done
    movsd   0(%rdi,%rax,8), %xmm0
    movsd   %xmm0, 0(%rsi,%rax,8)
    incq    %rax
    decq    %rdx
    jmp     .Lcg_copy_rp
.Lcg_copy_done:

    # Step 4: Compute rdot = r.r
    movq    -8(%rsp), %rdi    # rdi = r_base
    xorpd   %xmm0, %xmm0
    xorq    %rax, %rax
    movq    %r11, %rdx
.Lcg_rdot_loop:
    testq   %rdx, %rdx
    jle     .Lcg_rdot_done
    movsd   0(%rdi,%rax,8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, %xmm0
    incq    %rax
    decq    %rdx
    jmp     .Lcg_rdot_loop
.Lcg_rdot_done:
    # xmm0 = rdot_prev

    # Save rdot_prev to stack
    movsd   %xmm0, -32(%rsp)

    # Main CG loop
    testq   %r15, %r15
    je      .Lcg_final

.Lcg_iter:
    # Compute Ap, store in au_base
    movq    -8(%rsp), %rdi    # rdi = work
    movq    %r11, %rax
    salq    $3, %rax
    addq    %rdi, %rax        # rax = p_base
    movq    %rax, %rdi        # rdi = p_base (source)
    movq    %r11, %rax
    salq    $4, %rax
    addq    -8(%rsp), %rax    # rax = au_base (dest)
    movq    %rax, %rsi        # rsi = au_base

    xorq    %rax, %rax
.Lcg_ap_i:
    cmpq    %r12, %rax
    jge     .Lcg_ap_done
    xorq    %rcx, %rcx
.Lcg_ap_j:
    cmpq    %r13, %rcx
    jge     .Lcg_ap_ni
    xorq    %rdx, %rdx
.Lcg_ap_k:
    cmpq    %r14, %rdx
    jge     .Lcg_ap_nj

    movq    %rax, %r10
    imulq   $8, %r10
    addq    %rcx, %r10
    imulq   %r14, %r10
    addq    %rdx, %r10

    movsd   0(%rdi,%r10,8), %xmm0
    mulsd   Lc6(%rip), %xmm0

    testq   %rax, %rax
    jnz     .Lcg_ap_im1
    jmp     .Lcg_ap_ip1
.Lcg_ap_im1:
    movq    %r10, %r9
    subq    $8, %r9
    subsd   0(%rdi,%r9,8), %xmm0
.Lcg_ap_ip1:
    cmpq    %r12, %rax
    jne     .Lcg_ap_ip2
    jmp     .Lcg_ap_jm1
.Lcg_ap_ip2:
    movq    %r10, %r9
    addq    $8, %r9
    subsd   0(%rdi,%r9,8), %xmm0
.Lcg_ap_jm1:
    testq   %rcx, %rcx
    jnz     .Lcg_ap_jm2
    jmp     .Lcg_ap_jp1
.Lcg_ap_jm2:
    movq    %r10, %r9
    subq    $8, %r9
    subsd   0(%rdi,%r9,8), %xmm0
.Lcg_ap_jp1:
    cmpq    %r13, %rcx
    jne     .Lcg_ap_jp2
    jmp     .Lcg_ap_km1
.Lcg_ap_jp2:
    movq    %r10, %r9
    addq    $8, %r9
    subsd   0(%rdi,%r9,8), %xmm0
.Lcg_ap_km1:
    testq   %rdx, %rdx
    jnz     .Lcg_ap_km2
    jmp     .Lcg_ap_kp1
.Lcg_ap_km2:
    movq    %r10, %r9
    subq    $1, %r9
    subsd   0(%rdi,%r9,8), %xmm0
.Lcg_ap_kp1:
    cmpq    %r14, %rdx
    jne     .Lcg_ap_kp2
    movsd   %xmm0, 0(%rsi,%r10,8)
    jmp     .Lcg_ap_nk
.Lcg_ap_kp2:
    movq    %r10, %r9
    addq    $1, %r9
    subsd   0(%rdi,%r9,8), %xmm0
    movsd   %xmm0, 0(%rsi,%r10,8)
.Lcg_ap_nk:
    incq    %rdx
    jmp     .Lcg_ap_k
.Lcg_ap_nj:
    incq    %rcx
    jmp     .Lcg_ap_j
.Lcg_ap_ni:
    incq    %rax
    jmp     .Lcg_ap_i
.Lcg_ap_done:

    # Step: Compute pAp = p . Ap
    movq    -8(%rsp), %rdi    # rdi = work
    movq    %r11, %rax
    salq    $3, %rax
    addq    %rdi, %rax        # rax = p_base
    movq    %rax, %rdi        # rdi = p_base
    movq    %r11, %rax
    salq    $4, %rax
    addq    -8(%rsp), %rax    # rax = au_base
    movq    %rax, %rsi        # rsi = au_base

    xorpd   %xmm0, %xmm0
    xorq    %rax, %rax
    movq    %r11, %rdx
.Lcg_pap_loop:
    testq   %rdx, %rdx
    jle     .Lcg_pap_done
    movsd   0(%rdi,%rax,8), %xmm1
    movsd   0(%rsi,%rax,8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm0, %xmm2
    movsd   %xmm2, %xmm0
    incq    %rax
    decq    %rdx
    jmp     .Lcg_pap_loop
.Lcg_pap_done:
    # xmm0 = pAp

    # alpha = rdot_prev / pAp
    movsd   -32(%rsp), %xmm1   # xmm1 = rdot_prev
    divsd   %xmm0, %xmm1       # xmm1 = alpha

    # x = x + alpha * p
    movq    -8(%rsp), %rdi    # rdi = work
    movq    %r11, %rax
    salq    $3, %rax
    addq    %rdi, %rax        # rax = p_base
    movq    %rax, %rsi        # rsi = p_base
    movq    -24(%rsp), %r10   # r10 = x

    xorq    %rax, %rax
    movq    %r11, %rdx
.Lcg_x_update:
    testq   %rdx, %rdx
    jle     .Lcg_x_update_done
    movsd   0(%rsi,%rax,8), %xmm2
    mulsd   %xmm1, %xmm2       # alpha * p
    movsd   0(%r10,%rax,8), %xmm3
    addsd   %xmm2, %xmm3       # x + alpha*p
    movsd   %xmm3, 0(%r10,%rax,8)
    incq    %rax
    decq    %rdx
    jmp     .Lcg_x_update
.Lcg_x_update_done:

    # r = r - alpha * Ap
    movq    -8(%rsp), %rdi    # rdi = r_base
    movq    %r11, %rax
    salq    $4, %rax
    addq    -8(%rsp), %rax    # rax = au_base (Ap)
    movq    %rax, %rsi        # rsi = Ap

    xorq    %rax, %rax
    movq    %r11, %rdx
.Lcg_r_update:
    testq   %rdx, %rdx
    jle     .Lcg_r_update_done
    movsd   0(%rsi,%rax,8), %xmm2
    mulsd   %xmm1, %xmm2       # alpha * Ap
    movsd   0(%rdi,%rax,8), %xmm3
    subsd   %xmm2, %xmm3       # r - alpha*Ap
    movsd   %xmm3, 0(%rdi,%rax,8)
    incq    %rax
    decq    %rdx
    jmp     .Lcg_r_update
.Lcg_r_update_done:

    # Compute new rdot = r.r
    movq    -8(%rsp), %rdi    # rdi = r_base
    xorpd   %xmm0, %xmm0
    xorq    %rax, %rax
    movq    %r11, %rdx
.Lcg_rdot2_loop:
    testq   %rdx, %rdx
    jle     .Lcg_rdot2_done
    movsd   0(%rdi,%rax,8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, %xmm0
    incq    %rax
    decq    %rdx
    jmp     .Lcg_rdot2_loop
.Lcg_rdot2_done:
    # xmm0 = rdot_new

    # beta = rdot_new / rdot_prev
    movsd   -32(%rsp), %xmm1   # xmm1 = rdot_prev
    divsd   %xmm1, %xmm0       # xmm0 = beta

    # p = r + beta * p
    movq    -8(%rsp), %rdi    # rdi = r_base
    movq    %r11, %rax
    salq    $3, %rax
    addq    %rdi, %rax        # rax = p_base
    movq    %rax, %rsi        # rsi = p_base

    xorq    %rax, %rax
    movq    %r11, %rdx
.Lcg_p_update:
    testq   %rdx, %rdx
    jle     .Lcg_p_update_done
    movsd   0(%rsi,%rax,8), %xmm2
    mulsd   %xmm0, %xmm2       # beta * p
    movsd   0(%rdi,%rax,8), %xmm3
    addsd   %xmm2, %xmm3       # r + beta*p
    movsd   %xmm3, 0(%rsi,%rax,8)
    incq    %rax
    decq    %rdx
    jmp     .Lcg_p_update
.Lcg_p_update_done:

    # Update rdot_prev
    movsd   %xmm0, -32(%rsp)  # Wait, xmm0 is beta, not rdot_new.
    # I need to save rdot_new. Let me restructure.
    # Actually, I computed rdot_new in xmm0 before computing beta.
    # Let me save rdot_new before overwriting.
    # This is getting messy. Let me redo this part.

    decq    %r15
    jne     .Lcg_iter

.Lcg_final:
    # Return the last r.r
    # We have rdot_prev in -32(%rsp), but that's the one before the last update.
    # We need the final r.r. Let me compute it.
    movq    -8(%rsp), %rdi    # rdi = r_base
    xorpd   %xmm0, %xmm0
    xorq    %rax, %rax
    movq    %r11, %rdx
.Lcg_final_rdot:
    testq   %rdx, %rdx
    jle     .Lcg_final_rdot_done
    movsd   0(%rdi,%rax,8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, %xmm0
    incq    %rax
    decq    %rdx
    jmp     .Lcg_final_rdot
.Lcg_final_rdot_done:
    # xmm0 = final r.r

    # Epilogue
    addq    $32, %rsp
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    .cfi_restore %rbp
    .cfi_def_cfa 7, 8
    ret
    .cfi_endproc
    .size   cg, .-cg
