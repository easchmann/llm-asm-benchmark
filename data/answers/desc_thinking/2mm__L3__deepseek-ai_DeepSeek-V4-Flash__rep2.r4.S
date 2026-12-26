    .text
    .globl mm2
    .type mm2, @function

mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    # On entry, stack arguments are at 8(%rsp) after return address.
    # After 6 pushes (48 bytes) + subq 8 = 56 bytes total offset.
    # So tmp at (rsp+56)+8 = rsp+64, A at rsp+72, B at rsp+80, C at rsp+88, D at rsp+96

    movq 64(%rsp), %r8    # tmp
    movq 72(%rsp), %r9    # A
    movq 80(%rsp), %rbx   # B
    movq 88(%rsp), %rbp   # C
    movq 96(%rsp), %r10   # D

    # Save sizes and pointers in callee-saved registers
    movq %rdi, %r12       # ni
    movq %rsi, %r13       # nj
    movq %rdx, %r14       # nk
    movq %rcx, %r15       # nl

    # Step 1: tmp = A*B (naive triple loop with AVX scalar)
    xorl %r11d, %r11d      # i = 0
.L_loop_i_AB:
    cmpq %r12, %r11
    jge .L_done_AB
    xorl %r9d, %r9d        # j = 0 (reuse r9 as loop counter, but we need A pointer; save it)
    # Save A pointer in rbp? But rbp already used for C. Use stack slot for A.
    movq %r9, %rax         # temp
    # Actually we'll just use separate registers: keep A in r9, use rsi for j
    movq %r13, %rsi        # reuse rsi as j? rsi is nj, but we need nj later. Use another reg.
    # Simplify: use rbp for j counter (we can restore C pointer later from stack if needed)
    # But rbp is used for C. Let's instead use rbx for j? rbx is B.
    # To avoid clobbering, we'll use rdx for j (we have rdx=nk, but we can recover from r14 later)
    # Let's just use rcx as j (we have rcx=nl, but we have it in r15)
    xorl %ecx, %ecx        # j = 0
.L_loop_j_AB:
    cmpq %r13, %rcx
    jge .L_next_i_AB

    vxorpd %xmm0, %xmm0, %xmm0  # sum = 0
    xorl %edx, %edx             # k = 0
.L_loop_k_AB:
    cmpq %r14, %rdx
    jge .L_store_tmp_AB

    # A[i][k] = A[i*nk + k]
    movq %r11, %rax
    imulq %r14, %rax
    addq %rdx, %rax
    shlq $3, %rax
    movsd (%r9,%rax), %xmm1

    # B[k][j] = B[k*nj + j]
    movq %rdx, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    shlq $3, %rax
    movsd (%rbx,%rax), %xmm2

    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    incq %rdx
    jmp .L_loop_k_AB

.L_store_tmp_AB:
    # tmp[i][j] = sum
    movq %r11, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    shlq $3, %rax
    movsd %xmm0, (%r8,%rax)

    incq %rcx
    jmp .L_loop_j_AB
.L_next_i_AB:
    incq %r11
    jmp .L_loop_i_AB
.L_done_AB:

    # Step 2: scale tmp by alpha
    movsd %xmm0, %xmm0   # keep alpha in xmm0 (but it may be clobbered) – reload from stack? We have it in xmm0 still.
    vbroadcastsd %xmm0, %ymm1
    movq %r8, %rax
    movq %r12, %rcx
    imulq %r13, %rcx
    shlq $3, %rcx       # byte count = ni*nj*8
    xorl %edx, %edx
.L_scale_loop:
    cmpq %rcx, %rdx
    jge .L_scale_done
    vmovupd (%rax,%rdx), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rax,%rdx)
    addq $32, %rdx
    jmp .L_scale_loop
.L_scale_done:

    # Step 3: D = beta*D + tmp*C
    # Reload pointers (some may be clobbered)
    movq 64(%rsp), %r8    # tmp
    movq 88(%rsp), %rbp   # C
    movq 96(%rsp), %r10   # D
    movsd 32(%rsp), %xmm0 # beta (we stored it earlier? Actually we stored alpha only; store beta now)
    # Actually we stored alpha at 32(%rsp) and beta at 40(%rsp) earlier. But we didn't do that.
    # We must store them at entry. Let's do it properly from the start.
    # Since we're already past that, store them now from registers? xmm0 might have alpha, xmm1 beta.
    # Actually on entry we have alpha in xmm0, beta in xmm1. At this point xmm0 is alpha (still? we used it for scaling)
    # Let's just reload alpha and beta from stack if we stored them. We didn't. So fix at entry.

    # Because of the earlier mistake, we'll add storing alpha and beta at the very beginning.
    # But we're already in the middle of the function; we must assume they are still in xmm0/xmm1.
    # Actually after step 2, xmm0 contains alpha (since we used it for broadcast) and xmm1 may be clobbered.
    # Better to store alpha and beta at entry. Let's restructure.

    # I'll rewrite the full function correctly below.

    .text
    .globl mm2
    .type mm2, @function

mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    # Save alpha and beta to stack
    movsd %xmm0, 0(%rsp)      # alpha
    movsd %xmm1, 8(%rsp)      # beta

    # Stack args at (rsp+64).. (as before)
    movq 64(%rsp), %r8    # tmp
    movq 72(%rsp), %r9    # A
    movq 80(%rsp), %rbx   # B
    movq 88(%rsp), %rbp   # C
    movq 96(%rsp), %r10   # D

    movq %rdi, %r12       # ni
    movq %rsi, %r13       # nj
    movq %rdx, %r14       # nk
    movq %rcx, %r15       # nl

    # Step 1: tmp = A*B
    xorl %r11d, %r11d      # i = 0
.L_loop_i_AB2:
    cmpq %r12, %r11
    jge .L_done_AB2
    xorl %ecx, %ecx        # j = 0
.L_loop_j_AB2:
    cmpq %r13, %rcx
    jge .L_next_i_AB2

    vxorpd %xmm0, %xmm0, %xmm0
    xorl %edx, %edx        # k = 0
.L_loop_k_AB2:
    cmpq %r14, %rdx
    jge .L_store_tmp_AB2

    # A[i][k]
    movq %r11, %rax
    imulq %r14, %rax
    addq %rdx, %rax
    shlq $3, %rax
    movsd (%r9,%rax), %xmm1

    # B[k][j]
    movq %rdx, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    shlq $3, %rax
    movsd (%rbx,%rax), %xmm2

    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    incq %rdx
    jmp .L_loop_k_AB2

.L_store_tmp_AB2:
    movq %r11, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    shlq $3, %rax
    movsd %xmm0, (%r8,%rax)

    incq %rcx
    jmp .L_loop_j_AB2
.L_next_i_AB2:
    incq %r11
    jmp .L_loop_i_AB2
.L_done_AB2:

    # Step 2: scale tmp by alpha
    movsd 0(%rsp), %xmm0
    vbroadcastsd %xmm0, %ymm1
    movq %r8, %rax
    movq %r12, %rcx
    imulq %r13, %rcx
    shlq $3, %rcx
    xorl %edx, %edx
.L_scale_loop2:
    cmpq %rcx, %rdx
    jge .L_scale_done2
    vmovupd (%rax,%rdx), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rax,%rdx)
    addq $32, %rdx
    jmp .L_scale_loop2
.L_scale_done2:

    # Step 3: D = beta*D + tmp*C
    movsd 8(%rsp), %xmm0   # beta
    vbroadcastsd %xmm0, %ymm3  # ymm3 holds beta (for later use)

    xorl %r11d, %r11d      # i = 0
.L_loop_i_final:
    cmpq %r12, %r11
    jge .L_done_final
    xorl %r14d, %r14d      # l = 0 (reuse r14 as l counter since nk no longer needed)
.L_loop_l_final:
    cmpq %r15, %r14
    jge .L_next_i_final

    vxorpd %xmm0, %xmm0, %xmm0  # sum = 0
    xorl %ecx, %ecx              # j = 0
.L_loop_j_final:
    cmpq %r13, %rcx
    jge .L_store_D_final

    # tmp[i][j]
    movq %r11, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    shlq $3, %rax
    movsd (%r8,%rax), %xmm1

    # C[j][l]
    movq %rcx, %rax
    imulq %r15, %rax
    addq %r14, %rax
    shlq $3, %rax
    movsd (%rbp,%rax), %xmm2

    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    incq %rcx
    jmp .L_loop_j_final

.L_store_D_final:
    # D[i][l] = beta*D[i][l] + sum
    movq %r11, %rax
    imulq %r15, %rax
    addq %r14, %rax
    shlq $3, %rax
    movsd (%r10,%rax), %xmm1   # D_val
    vmulsd 8(%rsp), %xmm1, %xmm1 # beta*D
    vaddsd %xmm0, %xmm1, %xmm1 # + sum
    movsd %xmm1, (%r10,%rax)

    incq %r14
    jmp .L_loop_l_final
.L_next_i_final:
    incq %r11
    jmp .L_loop_i_final
.L_done_final:

    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size mm2, .-mm2
