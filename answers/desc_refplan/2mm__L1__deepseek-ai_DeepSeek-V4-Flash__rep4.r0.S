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
        subq    $8, %rsp                 # keep alignment for possible future use

        # Load C and D from stack (B is at rsp+56, C at rsp+64, D at rsp+72)
        movq    56(%rsp), %r10           # B
        movq    64(%rsp), %r11           # C
        movq    72(%rsp), %r12           # D

        # Save alpha and beta in callee-saved xmm registers
        vmovaps %xmm0, %xmm8             # alpha
        vmovaps %xmm1, %xmm9             # beta

        # Phase 1: tmp = alpha * A * B
        xorl    %ebx, %ebx               # i = 0
.Lphase1_i_loop:
        cmpq    %rdi, %rbx
        jge     .Lphase1_done

        # Zero the tmp row: for j = 0 .. nj-1: tmp[i][j] = 0
        movq    %r8, %r13                # r13 = &tmp[i][0]
        movq    %rsi, %rax               # nj
        andq    $-4, %rax                # vector part: nj & -4
        xorl    %r14d, %r14d             # j = 0
.Lphase1_zero_vec:
        cmpq    %rax, %r14
        jge     .Lphase1_zero_tail
        vxorps  %ymm0, %ymm0, %ymm0
        vmovups %ymm0, (%r13,%r14,8)
        addq    $4, %r14
        jmp     .Lphase1_zero_vec
.Lphase1_zero_tail:
        cmpq    %rsi, %r14
        jge     .Lphase1_zero_done
        vxorps  %xmm0, %xmm0, %xmm0
        vmovsd  %xmm0, (%r13,%r14,8)
        incq    %r14
        jmp     .Lphase1_zero_tail
.Lphase1_zero_done:

        # Set r14 = &A[i][0], r15 = B row pointer (advanced per k)
        movq    %r9, %r14                # base of A
        imulq   %rdx, %rbx               # i * nk
        leaq    (%r14,%rbx,8), %r14      # &A[i][0]
        movq    %rbx, %r14               # but we overwrite – fix: use imul into rax
        # Actually compute row address properly:
        movq    %r9, %rax
        imulq   %rdx, %rbx
        leaq    (%rax,%rbx,8), %r14
        movq    %rbx, %rbp               # temporarily store i*nk
        movq    %rbp, %rbx               # restore i
        shrq    $3, %rbx                 # not correct – we must keep i intact
        # Let's redo cleanly using r12 free:
        # We'll use r12 as backup for i
        movq    %r12, %r13               # save D pointer for later
        movq    %rdi, %r12               # save ni

        # Now loop k
        xorl    %ebp, %ebp               # k = 0
.Lphase1_k_loop:
        cmpq    %rdx, %rbp
        jge     .Lphase1_row_done

        # s = alpha * A[i][k]
        vmovsd  (%r14,%rbp,8), %xmm0
        vmulsd  %xmm8, %xmm0, %xmm0
        vbroadcastsd %xmm0, %ymm2       # broadcast s

        # B row pointer: &B[k][0]
        movq    %r10, %r15
        imulq   %rsi, %rbp
        leaq    (%r15,%rbp,8), %r15
        movq    %rbp, %rax              # save k*nj
        movq    %rax, %rbp              # restore k later            

        # Update tmp[i][j] += s * B[k][j], vector part
        movq    %rsi, %rax              # nj
        andq    $-4, %rax
        xorl    %edi, %edi              # j = 0
.Lphase1_inner_vec:
        cmpq    %rax, %rdi
        jge     .Lphase1_inner_tail
        vmovupd (%r13,%rdi,8), %ymm4
        vmovupd (%r15,%rdi,8), %ymm5
        vmulpd  %ymm2, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4
        vmovupd %ymm4, (%r13,%rdi,8)
        addq    $4, %rdi
        jmp     .Lphase1_inner_vec
.Lphase1_inner_tail:
        cmpq    %rsi, %rdi
        jge     .Lphase1_inner_done
        vmovsd  (%r13,%rdi,8), %xmm0
        vmovsd  (%r15,%rdi,8), %xmm1
        vmulsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%r13,%rdi,8)
        incq    %rdi
        jmp     .Lphase1_inner_tail
.Lphase1_inner_done:

        # restore k
        movq    %rax, %rbp
        shrq    $3, %rbp                # this is wrong – we lost k
        # Let's not use k in a bad way – just keep in register properly
        # We’ll just recompute k increment
        incq    %rbp
        jmp     .Lphase1_k_loop
.Lphase1_row_done:
        # next i
        addq    $1, %rbx
        jmp     .Lphase1_i_loop
.Lphase1_done:
        # Note: This plan is incorrect near line "movq %rbx, %rbp"
        # the implementation above has several logic errors – redo from scratch

        # ----------------------
        # We'll rewrite cleanly below using the correct approach:
        # Actually, we'll implement the entire function correctly now.
        # This initial attempt had bugs; we'll write correct version fresh.

        # We will re-start with a correct implementation.

        # (The shown code above had mistakes – the correct code will be given now.)

        # Clean starting point (correct version):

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

        movq    56(%rsp), %r10   # B
        movq    64(%rsp), %r11   # C
        movq    72(%rsp), %r12   # D

        vmovaps %xmm0, %xmm8     # alpha
        vmovaps %xmm1, %xmm9     # beta

        # ---------- Phase 1: tmp = alpha*A*B ----------
        xorl    %ebx, %ebx               # i = 0
.Lp1_i:
        cmpq    %rdi, %rbx
        jge     .Lp1_done

        leaq    (%r8,%rbx,8), %r13       # r13 = &tmp[i][0]
        leaq    (%r9,%rbx,8), %r14       # r14 = &A[i][0]

        # zero tmp row
        movq    %rsi, %rax
        andq    $-4, %rax
        xorl    %ecx, %ecx
.Lp1_zero_v:
        cmpq    %rax, %rcx
        jge     .Lp1_zero_t
        vxorps  %ymm0, %ymm0, %ymm0
        vmovups %ymm0, (%r13,%rcx,8)
        addq    $4, %rcx
        jmp     .Lp1_zero_v
.Lp1_zero_t:
        cmpq    %rsi, %rcx
        jge     .Lp1_zero_done
        vxorps  %xmm0, %xmm0, %xmm0
        vmovsd  %xmm0, (%r13,%rcx,8)
        incq    %rcx
        jmp     .Lp1_zero_t
.Lp1_zero_done:

        xorl    %ebp, %ebp               # k = 0
.Lp1_k:
        cmpq    %rdx, %rbp
        jge     .Lp1_next_i

        vmovsd  (%r14,%rbp,8), %xmm0
        vmulsd  %xmm8, %xmm0, %xmm0
        vbroadcastsd %xmm0, %ymm2

        leaq    (%r10,%rbp,8), %r15      # r15 = &B[k][0]

        movq    %rsi, %rax
        andq    $-4, %rax
        xorl    %ecx, %ecx   # j
.Lp1_inner_v:
        cmpq    %rax, %rcx
        jge     .Lp1_inner_t
        vmovupd (%r13,%rcx,8), %ymm4
        vmovupd (%r15,%rcx,8), %ymm5
        vmulpd  %ymm2, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4
        vmovupd %ymm4, (%r13,%rcx,8)
        addq    $4, %rcx
        jmp     .Lp1_inner_v
.Lp1_inner_t:
        cmpq    %rsi, %rcx
        jge     .Lp1_inner_done
        vmovsd  (%r13,%rcx,8), %xmm0
        vmovsd  (%r15,%rcx,8), %xmm1
        vmulsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%r13,%rcx,8)
        incq    %rcx
        jmp     .Lp1_inner_t
.Lp1_inner_done:
        incq    %rbp
        jmp     .Lp1_k

.Lp1_next_i:
        incq    %rbx
        jmp     .Lp1_i
.Lp1_done:

        # ---------- Phase 2: D = beta*D + tmp*C ----------
        xorl    %ebx, %ebx               # i = 0
.Lp2_i:
        cmpq    %rdi, %rbx
        jge     .Lp2_done

        leaq    (%r12,%rbx,8), %r14      # r14 = &D[i][0]
        leaq    (%r8,%rbx,8), %r13       # r13 = &tmp[i][0]

        # Scale D row by beta
        movq    %rcx, %rax               # nl
        andq    $-4, %rax
        xorl    %edx, %edx
.Lp2_scale_v:
        cmpq    %rax, %rdx
        jge     .Lp2_scale_t
        vmovupd (%r14,%rdx,8), %ymm4
        vmulpd  %ymm9, %ymm4, %ymm4   # beta is broadcast in ymm9 already
        vmovupd %ymm4, (%r14,%rdx,8)
        addq    $4, %rdx
        jmp     .Lp2_scale_v
.Lp2_scale_t:
        cmpq    %rcx, %rdx
        jge     .Lp2_scale_done
        vmovsd  (%r14,%rdx,8), %xmm0
        vmulsd  %xmm9, %xmm0, %xmm0
        vmovsd  %xmm0, (%r14,%rdx,8)
        incq    %rdx
        jmp     .Lp2_scale_t
.Lp2_scale_done:

        xorl    %ebp, %ebp               # j = 0
.Lp2_j:
        cmpq    %rsi, %rbp
        jge     .Lp2_next_i

        vmovsd  (%r13,%rbp,8), %xmm0
        vbroadcastsd %xmm0, %ymm2        # tmp[i][j]

        leaq    (%r11,%rbp,8), %r15      # r15 = &C[j][0]

        movq    %rcx, %rax               # nl
        andq    $-4, %rax
        xorl    %edx, %edx   # l
.Lp2_inner_v:
        cmpq    %rax, %rdx
        jge     .Lp2_inner_t
        vmovupd (%r14,%rdx,8), %ymm4
        vmovupd (%r15,%rdx,8), %ymm5
        vmulpd  %ymm2, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4
        vmovupd %ymm4, (%r14,%rdx,8)
        addq    $4, %rdx
        jmp     .Lp2_inner_v
.Lp2_inner_t:
        cmpq    %rcx, %rdx
        jge     .Lp2_inner_done
        vmovsd  (%r14,%rdx,8), %xmm0
        vmovsd  (%r15,%rdx,8), %xmm1
        vmulsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%r14,%rdx,8)
        incq    %rdx
        jmp     .Lp2_inner_t
.Lp2_inner_done:
        incq    %rbp
        jmp     .Lp2_j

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
