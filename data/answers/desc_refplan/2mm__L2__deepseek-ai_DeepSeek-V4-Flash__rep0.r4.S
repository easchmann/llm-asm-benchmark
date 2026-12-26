.globl mm2
.text

mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Original stack after 6 pushes: rsp points at saved r15
    # Original args: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=tmp, r9=A
    # Stack: at 8(%rsp) = saved r14, ..., at 48(%rsp) = saved rbx (top)
    # B is at 56(%rsp), C at 64(%rsp), D at 72(%rsp) relative to original rsp
    # After 6 pushes, new rsp = old_rsp - 48, so:
    # B at 56+48=104? Wait: no.
    # Old rsp after push: new_rsp. The arguments are at old_rsp+8 (return addr) 
    # Actually, on entry rsp points to return address. Then we push 6 items, so new rsp = rsp - 48.
    # The stack args are at: return address was at old rsp, first stack arg at old rsp+8, etc.
    # New rsp + 48 = old rsp. So first stack arg B is at new_rsp+48+8 = new_rsp+56. So B at 56(%rsp), C at 64(%rsp), D at 72(%rsp). That matches.
    
    movq 56(%rsp), %r10   # B
    movq 64(%rsp), %r11   # C (will clobber later, reload)
    movq 72(%rsp), %r12   # D

    # Save nl (rcx) into a callee-saved register? We'll need it later; use r15? 
    # We need r15 for inner loops but can manage.
    # Actually, rcx is nl, used in phase 2. Save it in rbx? We'll use rbx for i loops; can't. 
    # We can keep nl in rcx across phases if we don't use rcx as a counter. 
    # We'll use other registers for counters.

    # --------- Phase 1: tmp = alpha * A * B ---------
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl (not used in phase 1)
    # r8 = tmp, r9 = A, r10 = B
    # Use rbx = i, rbp = k, r13 = row tmp, r14 = row A, r15 = row B, rax = j, r11 = loop bound

    xorl %ebx, %ebx        # i = 0
.L1_i_loop:
    cmpq %rdi, %rbx
    jge .L1_done

    # r13 = &tmp[i][0]
    movq %rsi, %rax
    imulq %rbx, %rax
    shlq $3, %rax
    addq %r8, %rax
    movq %rax, %r13

    # r14 = &A[i][0]
    movq %rdx, %rax
    imulq %rbx, %rax
    shlq $3, %rax
    addq %r9, %rax
    movq %rax, %r14

    # Zero tmp row
    vxorps %ymm6, %ymm6, %ymm6
    xorl %eax, %eax        # j = 0
    movq %rsi, %r11
    andq $-4, %r11         # r11 = nj & -4
.L1_zero_vec:
    cmpq %r11, %rax
    jge .L1_zero_scalar
    vmovupd %ymm6, (%r13,%rax,8)
    addq $4, %rax
    jmp .L1_zero_vec
.L1_zero_scalar:
    cmpq %rsi, %rax
    jge .L1_zero_done
    movq $0, (%r13,%rax,8)
    incq %rax
    jmp .L1_zero_scalar
.L1_zero_done:

    xorl %ebp, %ebp        # k = 0
.L1_k_loop:
    cmpq %rdx, %rbp
    jge .L1_next_i

    # s = alpha * A[i][k]
    movsd (%r14,%rbp,8), %xmm4
    vmulsd %xmm0, %xmm4, %xmm4
    vbroadcastsd %xmm4, %ymm3

    # r15 = &B[k][0]
    movq %rsi, %rax
    imulq %rbp, %rax
    shlq $3, %rax
    addq %r10, %rax
    movq %rax, %r15

    xorl %eax, %eax        # j = 0
    movq %rsi, %r11
    andq $-4, %r11
.L1_j_vec:
    cmpq %r11, %rax
    jge .L1_j_scalar
    vmovupd (%r15,%rax,8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd (%r13,%rax,8), %ymm5
    vaddpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r13,%rax,8)
    addq $4, %rax
    jmp .L1_j_vec
.L1_j_scalar:
    cmpq %rsi, %rax
    jge .L1_j_done
    movsd (%r15,%rax,8), %xmm4
    vmulsd %xmm4, %xmm3, %xmm4
    movsd (%r13,%rax,8), %xmm5
    vaddsd %xmm4, %xmm5, %xmm5
    movsd %xmm5, (%r13,%rax,8)
    incq %rax
    jmp .L1_j_scalar
.L1_j_done:

    incq %rbp
    jmp .L1_k_loop

.L1_next_i:
    incq %rbx
    jmp .L1_i_loop
.L1_done:

    # --------- Phase 2: D = beta * D + tmp * C ---------
    # Reload C from stack (since r11 got clobbered)
    movq 64(%rsp), %r11   # C

    # rcx still holds nl (we never changed it)
    vbroadcastsd %xmm1, %ymm3

    xorl %ebx, %ebx        # i = 0
.L2_i_loop:
    cmpq %rdi, %rbx
    jge .L2_done

    # r14 = &D[i][0]
    movq %rcx, %rax
    imulq %rbx, %rax
    shlq $3, %rax
    addq %r12, %rax
    movq %rax, %r14

    # r13 = &tmp[i][0]
    movq %rsi, %rax
    imulq %rbx, %rax
    shlq $3, %rax
    addq %r8, %rax
    movq %rax, %r13

    # Scale D row by beta
    xorl %eax, %eax        # l = 0
    movq %rcx, %r15
    andq $-4, %r15         # r15 = nl & -4
.L2_scale_vec:
    cmpq %r15, %rax
    jge .L2_scale_scalar
    vmovupd (%r14,%rax,8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq $4, %rax
    jmp .L2_scale_vec
.L2_scale_scalar:
    cmpq %rcx, %rax
    jge .L2_scale_done
    movsd (%r14,%rax,8), %xmm4
    vmulsd %xmm4, %xmm3, %xmm4
    movsd %xmm4, (%r14,%rax,8)
    incq %rax
    jmp .L2_scale_scalar
.L2_scale_done:

    xorl %ebp, %ebp        # j = 0
.L2_j_loop:
    cmpq %rsi, %rbp
    jge .L2_next_i

    # broadcast tmp[i][j]
    movsd (%r13,%rbp,8), %xmm4
    vbroadcastsd %xmm4, %ymm4

    # r15 = &C[j][0]
    movq %rcx, %rax
    imulq %rbp, %rax
    shlq $3, %rax
    addq %r11, %rax
    movq %rax, %r15

    xorl %eax, %eax        # l = 0
    movq %rcx, %r10        # use r10 as loop bound (B no longer needed)
    andq $-4, %r10
.L2_l_vec:
    cmpq %r10, %rax
    jge .L2_l_scalar
    vmovupd (%r15,%rax,8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vmovupd (%r14,%rax,8), %ymm6
    vaddpd %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%r14,%rax,8)
    addq $4, %rax
    jmp .L2_l_vec
.L2_l_scalar:
    cmpq %rcx, %rax
    jge .L2_l_done
    movsd (%r15,%rax,8), %xmm5
    vmulsd %xmm5, %xmm4, %xmm5
    movsd (%r14,%rax,8), %xmm6
    vaddsd %xmm5, %xmm6, %xmm6
    movsd %xmm6, (%r14,%rax,8)
    incq %rax
    jmp .L2_l_scalar
.L2_l_done:

    incq %rbp
    jmp .L2_j_loop

.L2_next_i:
    incq %rbx
    jmp .L2_i_loop
.L2_done:

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
