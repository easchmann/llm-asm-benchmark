        .text
        .globl  mm2
        .type   mm2, @function
mm2:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        # Save arguments that are in volatile registers
        movq    %rdi, %rbx              # ni (will restore later)
        movq    %rsi, %rbp              # nj
        movq    %rdx, %r12              # nk
        movq    %rcx, %r13              # nl
        movq    %r8, %r14               # tmp
        movq    %r9, %r15               # A

        # Load stack arguments: B, C, D
        # After 6 pushes (48 bytes), B at 56(%rsp), C at 64(%rsp), D at 72(%rsp)
        movq    56(%rsp), %r10          # B
        movq    64(%rsp), %r11          # C
        movq    72(%rsp), %r12          # D (actually now we need D, but r12 is used; load into another)
        # Let's use r9 for D, but r9 was A; A is already saved in r15
        movq    72(%rsp), %r9           # D

        # Save alpha and beta in callee-saved registers (they are in xmm0, xmm1)
        vmovaps %xmm0, %xmm8            # alpha
        vmovaps %xmm1, %xmm9            # beta

        # ---------- Phase 1: tmp = alpha*A*B ----------
        # rbx = i (will restore ni later, but we already stored ni in rbx; actually callee-saved, so we can use it)
        # But note we saved ni in rbx, then we are going to use rbx as i, but that's fine because we saved it.
        # Actually better: we need ni later, but we can restore it from rbx after phase1.
        # Let's keep ni in r12 and use r13 for nj etc. Let's reorganize.

        # We will use:
        #   r12 = nk
        #   r13 = nl
        #   r14 = tmp
        #   r15 = A
        #   r10 = B
        #   r11 = C
        #   r9  = D
        #   rbx = i
        #   rbp = nj
        #   rdi = ni (we'll reload from r12? No, r12 is nk. Let's use another.)

        # After pushes, saved registers we control:
        #   rbx, rbp, r12, r13, r14, r15
        # We need: ni, nj, nk, nl, tmp, A, B, C, D
        # We have:
        #   ni -> can keep in rdi (volatile but we can use it until phase2)
        #   nj -> need rbp or r13? rbp is callee-saved, fine.
        #   nk -> need r12
        #   nl -> need r13
        #   tmp -> r14
        #   A -> r15
        #   B -> r10
        #   C -> r11
        #   D -> r9

        # So now:
        movq    %rsi, %rbp              # nj
        movq    %rdx, %r12              # nk
        movq    %rcx, %r13              # nl
        movq    %r8, %r14               # tmp
        movq    %r9, %r15               # A (we already loaded A into r15)
        # r10 = B, r11 = C, r9 = D already set
        # ni remains in rdi

        xorl    %ebx, %ebx               # i = 0
.Lp1_i:
        cmpq    %rdi, %rbx
        jge     .Lp1_done

        leaq    (%r14,%rbx,8), %r8       # r8 = &tmp[i][0] (use r8 as temp)
        leaq    (%r15,%rbx,8), %r9       # r9 = &A[i][0]

        # zero tmp row
        movq    %rbp, %rax
        andq    $-4, %rax
        xorl    %ecx, %ecx
.Lp1_zero_v:
        cmpq    %rax, %rcx
        jge     .Lp1_zero_t
        vxorps  %ymm0, %ymm0, %ymm0
        vmovups %ymm0, (%r8,%rcx,8)
        addq    $4, %rcx
        jmp     .Lp1_zero_v
.Lp1_zero_t:
        cmpq    %rbp, %rcx
        jge     .Lp1_zero_done
        vxorps  %xmm0, %xmm0, %xmm0
        vmovsd  %xmm0, (%r8,%rcx,8)
        incq    %rcx
        jmp     .Lp1_zero_t
.Lp1_zero_done:

        xorl    %edx, %edx               # k = 0
.Lp1_k:
        cmpq    %r12, %rdx
        jge     .Lp1_next_i

        vmovsd  (%r9,%rdx,8), %xmm0
        vmulsd  %xmm8, %xmm0, %xmm0
        vbroadcastsd %xmm0, %ymm2

        leaq    (%r10,%rdx,8), %rsi      # rsi = &B[k][0]

        movq    %rbp, %rax
        andq    $-4, %rax
        xorl    %ecx, %ecx               # j
.Lp1_inner_v:
        cmpq    %rax, %rcx
        jge     .Lp1_inner_t
        vmovupd (%r8,%rcx,8), %ymm4
        vmovupd (%rsi,%rcx,8), %ymm5
        vmulpd  %ymm2, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4
        vmovupd %ymm4, (%r8,%rcx,8)
        addq    $4, %rcx
        jmp     .Lp1_inner_v
.Lp1_inner_t:
        cmpq    %rbp, %rcx
        jge     .Lp1_inner_done
        vmovsd  (%r8,%rcx,8), %xmm0
        vmovsd  (%rsi,%rcx,8), %xmm1
        vmulsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%r8,%rcx,8)
        incq    %rcx
        jmp     .Lp1_inner_t
.Lp1_inner_done:
        incq    %rdx
        jmp     .Lp1_k

.Lp1_next_i:
        incq    %rbx
        jmp     .Lp1_i
.Lp1_done:

        # ---------- Phase 2: D = beta*D + tmp*C ----------
        # We now need: ni (still in rdi), nl in r13, nj in rbp, tmp in r14, D in r9, C in r11.
        xorl    %ebx, %ebx               # i = 0
.Lp2_i:
        cmpq    %rdi, %rbx
        jge     .Lp2_done

        leaq    (%r9,%rbx,8), %r8        # r8 = &D[i][0]
        leaq    (%r14,%rbx,8), %rsi      # rsi = &tmp[i][0]

        # Scale D row by beta
        movq    %r13, %rax               # nl
        andq    $-4, %rax
        xorl    %edx, %edx
.Lp2_scale_v:
        cmpq    %rax, %rdx
        jge     .Lp2_scale_t
        vmovupd (%r8,%rdx,8), %ymm4
        vmulpd  %ymm9, %ymm4, %ymm4
        vmovupd %ymm4, (%r8,%rdx,8)
        addq    $4, %rdx
        jmp     .Lp2_scale_v
.Lp2_scale_t:
        cmpq    %r13, %rdx
        jge     .Lp2_scale_done
        vmovsd  (%r8,%rdx,8), %xmm0
        vmulsd  %xmm9, %xmm0, %xmm0
        vmovsd  %xmm0, (%r8,%rdx,8)
        incq    %rdx
        jmp     .Lp2_scale_t
.Lp2_scale_done:

        xorl    %ebp, %ebp               # j = 0
.Lp2_j:
        cmpq    %rbp, %rbp               # dummy, just to keep placeholder replaced by actual
        jmp     .Lp2_j_real
.Lp2_j_real:
        # nj is still in rbp from phase1, but we used rbp as nj and also as j loop? 
        # Actually we used rbp as nj, we cannot use it as j loop counter. Use r13 for j.
        # Let's use r13 for nl, so we can't use it. We'll use r12 as j (since nk no longer needed).
        # But r12 currently holds nk. That's fine, we can reuse it.
        # Let's set up loop: use r12 as j, but then we need nk? nk no longer needed.
        # So:
        movq    %r13, %rax               # nl for later
        xorl    %r12d, %r12d             # j = 0
.Lp2_j_new:
        cmpq    %rbp, %r12
        jge     .Lp2_next_i

        vmovsd  (%rsi,%r12,8), %xmm0
        vbroadcastsd %xmm0, %ymm2        # tmp[i][j]

        leaq    (%r11,%r12,8), %rcx      # rcx = &C[j][0]

        movq    %r13, %rdx               # nl
        andq    $-4, %rdx
        xorl    %eax, %eax               # l
.Lp2_inner_v:
        cmpq    %rdx, %rax
        jge     .Lp2_inner_t
        vmovupd (%r8,%rax,8), %ymm4
        vmovupd (%rcx,%rax,8), %ymm5
        vmulpd  %ymm2, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4
        vmovupd %ymm4, (%r8,%rax,8)
        addq    $4, %rax
        jmp     .Lp2_inner_v
.Lp2_inner_t:
        cmpq    %r13, %rax
        jge     .Lp2_inner_done
        vmovsd  (%r8,%rax,8), %xmm0
        vmovsd  (%rcx,%rax,8), %xmm1
        vmulsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%r8,%rax,8)
        incq    %rax
        jmp     .Lp2_inner_t
.Lp2_inner_done:
        incq    %r12
        jmp     .Lp2_j_new

.Lp2_next_i:
        incq    %rbx
        jmp     .Lp2_i
.Lp2_done:

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   mm2, .-mm2
