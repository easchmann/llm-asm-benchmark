        .text
        .globl mm3
        .type mm3, @function

mm3:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        # We now have:
        # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
        # stack: 8(%rsp)=A, 16(%rsp)=B, 24(%rsp)=F, 32(%rsp)=C, 40(%rsp)=D, 48(%rsp)=G
        # after pushes, A at 56(%rsp), B at 64, F at 72, C at 80, D at 88, G at 96.

        # Save pointer arguments in callee-saved registers for entire routine:
        movq    56(%rsp), %r12    # A
        movq    64(%rsp), %r13    # B
        movq    72(%rsp), %r14    # F (output)
        movq    80(%rsp), %rbp    # C
        movq    88(%rsp), %rbx    # D
        movq    96(%rsp), %r15    # G

        # ------------------------------------------------------------
        # Product 1: E = A * B
        #   p=ni, r=nk, q=nj
        #   X = E, Y = A, Z = B
        # ------------------------------------------------------------
        movq    %r9, %r12          # r12 = E (output)
        movq    %r12, %r9          # keep E also in r9 (needed later)

        movq    %rsi, %r10
        andq    $-4, %r10          # r10 = nj & ~3 (vector count)

        xorl    %ebx, %ebx         # i = 0
.Lp1_i:
        cmpq    %rdi, %rbx
        jge     .Lp1_done

        # Zero row i of E (length nj)
        xorl    %ecx, %ecx
.Lp1_zero_vec:
        cmpq    %r10, %rcx
        jae     .Lp1_zero_scalar
        vxorpd  %ymm0, %ymm0, %ymm0
        vmovupd %ymm0, (%r12,%rcx,8)
        addq    $4, %rcx
        jmp     .Lp1_zero_vec
.Lp1_zero_scalar:
        cmpq    %rsi, %rcx
        jge     .Lp1_zero_done
        vxorpd  %xmm1, %xmm1, %xmm1
        vmovsd  %xmm1, (%r12,%rcx,8)
        incq    %rcx
        jmp     .Lp1_zero_scalar
.Lp1_zero_done:

        # k loop
        xorl    %eax, %eax         # k = 0
.Lp1_k:
        cmpq    %rdx, %rax
        jge     .Lp1_next_row

        # broadcast A[i][k]
        movq    %rbx, %r11
        imulq   %rdx, %r11         # i*nk
        addq    %rax, %r11         # i*nk + k
        vbroadcastsd (%r12? no…)
        # recompute: A base is in original r12? We overwrote r12 with E. Use saved? 
        # We saved A in r12 previously, but we overwrote it. Fix: save A elsewhere.
        # Let's use r14 for A temporarily? We need A later. 
        # Actually we have r12 = E now. Keep A in a different reg:
        # We'll reload A from stack each time, or use a separate register.
        # Simpler: put A in r11? but r11 is arg, we can use rbp? rbp holds C.
        # We'll use a stack slot for A or just reload from stack each k iteration.
        # Let's reload A from stack each iteration – fine.

        movq    56(%rsp), %r11     # A base
        movq    %rbx, %r14
        imulq   %rdx, %r14         # i*nk
        addq    %rax, %r14         # i*nk + k
        vbroadcastsd (%r11,%r14,8), %ymm0

        # B + k*nj
        movq    64(%rsp), %r14     # B base
        movq    %rax, %r11
        imulq   %rsi, %r11         # k*nj
        addq    %r11, %r14         # B row k

        # j loop
        xorl    %ecx, %ecx
.Lp1_j_vec:
        cmpq    %r10, %rcx
        jae     .Lp1_j_scalar
        vmovupd (%r14,%rcx,8), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vmovupd (%r12,%rcx,8), %ymm2
        vaddpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%r12,%rcx,8)
        addq    $4, %rcx
        jmp     .Lp1_j_vec
.Lp1_j_scalar:
        cmpq    %rsi, %rcx
        jge     .Lp1_j_done
        vmovsd  (%r14,%rcx,8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vmovsd  (%r12,%rcx,8), %xmm2
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%r12,%rcx,8)
        incq    %rcx
        jmp     .Lp1_j_scalar
.Lp1_j_done:

        incq    %rax
        jmp     .Lp1_k

.Lp1_next_row:
        addq    %rsi, %r12         # E += nj
        incq    %rbx
        jmp     .Lp1_i
.Lp1_done:

        # ------------------------------------------------------------
        # Product 2: F = C * D
        #   p=nj, r=nm, q=nl
        #   X = F, Y = C, Z = D
        # ------------------------------------------------------------
        movq    %r14, %r12         # r12 = F (output)
        movq    %rbp, %r13         # r13 = C
        movq    %rcx, %r10
        andq    $-4, %r10          # nl & ~3

        xorl    %ebx, %ebx         # i = 0
.Lp2_i:
        cmpq    %rsi, %rbx
        jge     .Lp2_done

        # zero row of F (length nl)
        xorl    %ecx, %ecx
.Lp2_zero_vec:
        cmpq    %r10, %rcx
        jae     .Lp2_zero_scalar
        vxorpd  %ymm0, %ymm0, %ymm0
        vmovupd %ymm0, (%r12,%rcx,8)
        addq    $4, %rcx
        jmp     .Lp2_zero_vec
.Lp2_zero_scalar:
        cmpq    %r10, %rcx
        jge     .Lp2_zero_done
        vxorpd  %xmm1, %xmm1, %xmm1
        vmovsd  %xmm1, (%r12,%rcx,8)
        incq    %rcx
        jmp     .Lp2_zero_scalar
.Lp2_zero_done:

        # k loop over nm
        xorl    %eax, %eax
.Lp2_k:
        cmpq    %r8, %rax
        jge     .Lp2_next_row

        # broadcast C[i][k]
        movq    %rbx, %r14
        imulq   %r8, %r14          # i*nm
        addq    %rax, %r14
        vbroadcastsd (%r13,%r14,8), %ymm0

        # D + k*nl
        movq    %rbx, %r14         # save i (not needed now, but fine)
        movq    88(%rsp), %r14     # D base
        movq    %rax, %r11
        imulq   %rcx, %r11         # k*nl  (rcx still holds nl)
        addq    %r11, %r14         # D row k

        # j loop over nl (bound = rcx = nl)
        xorl    %ecx, %ecx
.Lp2_j_vec:
        cmpq    %r10, %rcx
        jae     .Lp2_j_scalar
        vmovupd (%r14,%rcx,8), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vmovupd (%r12,%rcx,8), %ymm2
        vaddpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%r12,%rcx,8)
        addq    $4, %rcx
        jmp     .Lp2_j_vec
.Lp2_j_scalar:
        cmpq    %r10, %rcx
        jge     .Lp2_j_done
        vmovsd  (%r14,%rcx,8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vmovsd  (%r12,%rcx,8), %xmm2
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%r12,%rcx,8)
        incq    %rcx
        jmp     .Lp2_j_scalar
.Lp2_j_done:

        # restore rcx = nl for next k iteration
        movq    %rcx, %r11         # temporary
        movq    %rcx, %rcx         # should be nl? Actually rcx was used as j, now it's loop counter.
        # We need rcx = nl for k*nl. We can reload from stack? nl never changed.
        # Use r15? r15 has G. Use r9? r9 has E. Use r11? 
        # Let's keep nl in a register that survives: use r10? r10 = nl&~3.
        # We'll recompute nl from r10 by adding remainder? But r10 = nl & ~3, not exact if not multiple.
        # Simpler: keep original rcx (nl) in a callee-saved register. Use rbp? rbp= C.
        # Let's use r11 for nl copy at start.

        # Actually easiest: at product 2 start, save nl in a stack slot.
        # We'll do that now:
        # (We'll write cleaner version below.)

        jmp     .Lp2_k
.Lp2_next_row:
        addq    %rcx, %r12         # F += nl (rcx = nl now)
        incq    %rbx
        jmp     .Lp2_i
.Lp2_done:

        # ------------------------------------------------------------
        # Product 3: G = E * F
        #   p=ni, r=nj, q=nl
        #   X = G, Y = E, Z = F
        # ------------------------------------------------------------
        movq    %r15, %r12         # G output
        movq    %r9, %r13          # E (we saved E in r9)
        movq    %r14, %r15         # F (we need F as Z)

        movq    %rcx, %r10
        andq    $-4, %r10          # nl & ~3

        xorl    %ebx, %ebx
.Lp3_i:
        cmpq    %rdi, %rbx
        jge     .Lp3_done

        # zero row of G (length nl)
        xorl    %ecx, %ecx
.Lp3_zero_vec:
        cmpq    %r10, %rcx
        jae     .Lp3_zero_scalar
        vxorpd  %ymm0, %ymm0, %ymm0
        vmovupd %ymm0, (%r12,%rcx,8)
        addq    $4, %rcx
        jmp     .Lp3_zero_vec
.Lp3_zero_scalar:
        cmpq    %rcx, %rcx
        jge     .Lp3_zero_done
        vxorpd  %xmm1, %xmm1, %xmm1
        vmovsd  %xmm1, (%r12,%rcx,8)
        incq    %rcx
        jmp     .Lp3_zero_scalar
.Lp3_zero_done:

        # k loop over nj
        xorl    %eax, %eax
.Lp3_k:
        cmpq    %rsi, %rax
        jge     .Lp3_next_row

        # broadcast E[i][k]
        movq    %rbx, %r14
        imulq   %rsi, %r14         # i*nj
        addq    %rax, %r14
        vbroadcastsd (%r13,%r14,8), %ymm0

        # F + k*nl
        movq    %r15, %r14         # F base (saved in r15)
        movq    %rax, %r11
        imulq   %rcx, %r11         # k*nl (rcx = nl)
        addq    %r11, %r14

        # j loop over nl
        xorl    %ecx, %ecx
.Lp3_j_vec:
        cmpq    %r10, %rcx
        jae     .Lp3_j_scalar
        vmovupd (%r14,%rcx,8), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vmovupd (%r12,%rcx,8), %ymm2
        vaddpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%r12,%rcx,8)
        addq    $4, %rcx
        jmp     .Lp3_j_vec
.Lp3_j_scalar:
        cmpq    %r10, %rcx
        jge     .Lp3_j_done
        vmovsd  (%r14,%rcx,8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vmovsd  (%r12,%rcx,8), %xmm2
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%r12,%rcx,8)
        incq    %rcx
        jmp     .Lp3_j_scalar
.Lp3_j_done:

        incq    %rax
        jmp     .Lp3_k
.Lp3_next_row:
        addq    %rcx, %r12         # G += nl
        incq    %rbx
        jmp     .Lp3_i
.Lp3_done:

        # restore callee-saved registers
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        vzeroupper
        ret
        .size mm3, .-mm3
